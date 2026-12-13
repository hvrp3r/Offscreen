using System.Net.Sockets;
using Offscreen.Application.Scanning;
using Offscreen.Application.Secrets;
using Offscreen.Application.Sources;
using Offscreen.Domain;
using SMBLibrary;
using SMBLibrary.Client;
using FileAttributes = SMBLibrary.FileAttributes;

namespace Offscreen.Infrastructure.Sources;

public sealed class SmbSourceProvider : ISourceProvider, IShareBrowser
{
    private const int MaxDepth = 32;
    private const int ReadAheadSize = 1024 * 1024;

    private readonly ISecretStore _secrets;

    public SmbSourceProvider(ISecretStore secrets) => _secrets = secrets;

    public string Kind => "smb";

    public string Normalize(string uri) => SmbLocation.Parse(uri).ToString();

    public void Probe(string uri, SourceCredentials? credentials)
    {
        var location = SmbLocation.Parse(uri);
        using var session = SmbSession.Open(location, credentials);
        var handle = OpenDirectory(session.Store, ToSmbPath(location.Root), out var status);
        if (status != NTStatus.STATUS_SUCCESS)
        {
            throw SmbSession.Failure(status, $"Cannot open folder '{location.Root}'");
        }
        session.Store.CloseFile(handle);
    }

    public ShareList ListShares(string host, SourceCredentials? credentials)
    {
        var (name, port) = SmbLocation.ParseHost(host);
        // Shares ending in '$' are administrative and hidden by convention.
        var shares = SmbSession.ListShares(name, port, credentials)
            .Where(share => !share.EndsWith('$'))
            .Order(StringComparer.OrdinalIgnoreCase)
            .ToList();
        return new ShareList(SmbLocation.HostAddress(name, port), shares);
    }

    public IEnumerable<FileSnapshot> Enumerate(Source source)
    {
        var location = SmbLocation.Parse(source.Uri);
        var prefix = location.ToString();
        using var session = SmbSession.Open(location, SourceCredentials.Load(_secrets, source.Id));

        var pending = new Stack<(string Relative, int Depth)>();
        pending.Push(("", 0));

        while (pending.TryPop(out var directory))
        {
            var (relative, depth) = directory;
            foreach (var entry in List(session.Store, Join(location.Root, relative), relative.Length == 0))
            {
                if (entry.FileName is "." or "..") continue;

                var child = Join(relative, entry.FileName);
                if (entry.FileAttributes.HasFlag(FileAttributes.Directory))
                {
                    if (depth < MaxDepth) pending.Push((child, depth + 1));
                }
                else if (FilenameRecognizer.IsMedia(entry.FileName))
                {
                    yield return new FileSnapshot(
                        $"{prefix}/{child}", entry.EndOfFile, entry.LastWriteTime.ToUniversalTime());
                }
            }
        }
    }

    public Stream Open(Source source, string path)
    {
        var location = SmbLocation.Parse(source.Uri);
        var file = FilePath(location, path);
        var session = SmbSession.Open(location, SourceCredentials.Load(_secrets, source.Id));
        try
        {
            // Callers read in small blocks, and each SMB read is a network round trip.
            return new BufferedStream(OpenFile(session, file, ownsSession: true), ReadAheadSize);
        }
        catch
        {
            session.Dispose();
            throw;
        }
    }

    public ISourceReader OpenReader(Source source) =>
        new Reader(SmbLocation.Parse(source.Uri), SourceCredentials.Load(_secrets, source.Id));

    private static string FilePath(SmbLocation location, string path)
    {
        var prefix = location + "/";
        if (!path.StartsWith(prefix, StringComparison.Ordinal) || path[prefix.Length..].Split('/').Contains(".."))
        {
            throw new SourceException(SourceError.NotFound, "The file does not belong to this source.");
        }
        return ToSmbPath(Join(location.Root, path[prefix.Length..]));
    }

    private static SmbReadStream OpenFile(SmbSession session, string file, bool ownsSession)
    {
        try
        {
            var status = session.Store.CreateFile(
                out var handle,
                out _,
                file,
                AccessMask.GENERIC_READ | AccessMask.SYNCHRONIZE,
                FileAttributes.Normal,
                ShareAccess.Read,
                CreateDisposition.FILE_OPEN,
                CreateOptions.FILE_NON_DIRECTORY_FILE | CreateOptions.FILE_SYNCHRONOUS_IO_ALERT,
                null);
            if (status != NTStatus.STATUS_SUCCESS) throw SmbSession.Failure(status, "Cannot open the file");

            status = session.Store.GetFileInformation(out var information, handle, FileInformationClass.FileStandardInformation);
            if (status != NTStatus.STATUS_SUCCESS)
            {
                session.Store.CloseFile(handle);
                throw SmbSession.Failure(status, "Cannot read the file size");
            }

            return new SmbReadStream(session, handle, ((FileStandardInformation)information).EndOfFile, ownsSession);
        }
        catch (Exception exception) when (exception is SocketException or IOException or InvalidOperationException)
        {
            throw new SourceException(SourceError.Unreachable, "The connection to the share was lost.", exception);
        }
    }

    private static IEnumerable<FileDirectoryInformation> List(ISMBFileStore store, string path, bool isRoot)
    {
        var handle = OpenDirectory(store, ToSmbPath(path), out var status);
        // A subfolder we may not read, or deleted during the scan, is skipped.
        if (!isRoot && status is NTStatus.STATUS_ACCESS_DENIED or NTStatus.STATUS_OBJECT_NAME_NOT_FOUND) return [];
        if (status != NTStatus.STATUS_SUCCESS) throw SmbSession.Failure(status, $"Cannot open folder '{path}'");

        status = store.QueryDirectory(out var entries, handle, "*", FileInformationClass.FileDirectoryInformation);
        store.CloseFile(handle);
        if (status != NTStatus.STATUS_NO_MORE_FILES) throw SmbSession.Failure(status, $"Cannot list folder '{path}'");

        return entries.Cast<FileDirectoryInformation>();
    }

    private static object OpenDirectory(ISMBFileStore store, string path, out NTStatus status)
    {
        status = store.CreateFile(
            out var handle,
            out _,
            path,
            AccessMask.GENERIC_READ | AccessMask.SYNCHRONIZE,
            FileAttributes.Directory,
            ShareAccess.Read | ShareAccess.Write,
            CreateDisposition.FILE_OPEN,
            CreateOptions.FILE_DIRECTORY_FILE | CreateOptions.FILE_SYNCHRONOUS_IO_ALERT,
            null);
        return handle;
    }

    private static string Join(string parent, string child) =>
        parent.Length == 0 ? child : child.Length == 0 ? parent : $"{parent}/{child}";

    private static string ToSmbPath(string path) => path.Replace('/', '\\');

    private sealed class Reader(SmbLocation location, SourceCredentials? credentials) : ISourceReader
    {
        private SmbSession? _session;
        private SourceException? _refused;

        public Stream Open(string path)
        {
            var file = FilePath(location, path);
            var session = Connect();
            try
            {
                return OpenFile(session, file, ownsSession: false);
            }
            catch (SourceException exception) when (exception.Error == SourceError.Unreachable)
            {
                // The connection may be lost: the next file gets a new one.
                Dispose();
                throw;
            }
        }

        public void Dispose()
        {
            _session?.Dispose();
            _session = null;
        }

        private SmbSession Connect()
        {
            // Retrying a failed sign-in for every file is slow and can lock the account.
            if (_refused is not null) throw _refused;
            try
            {
                return _session ??= SmbSession.Open(location, credentials);
            }
            catch (SourceException exception)
            {
                _refused = exception;
                throw;
            }
        }
    }
}
