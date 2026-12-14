using Offscreen.Application.Scanning;
using Offscreen.Application.Sources;
using Offscreen.Domain;

namespace Offscreen.Infrastructure.Sources;

public sealed class LocalSourceProvider : ISourceProvider
{
    public string Kind => "local";

    public string Normalize(string uri) => uri;

    public void Probe(string uri, SourceCredentials? credentials) => EnsureExists(uri);

    public IEnumerable<FileSnapshot> Enumerate(Source source)
    {
        EnsureExists(source.Uri);

        foreach (var file in Directory.EnumerateFiles(source.Uri, "*", SearchOption.AllDirectories))
        {
            if (!FilenameRecognizer.IsMedia(file)) continue;

            FileInfo info;
            try { info = new FileInfo(file); }
            catch (IOException) { continue; }
            catch (UnauthorizedAccessException) { continue; }

            yield return new FileSnapshot(file, info.Length, info.LastWriteTimeUtc);
        }
    }

    public Stream Open(Source source, string path)
    {
        try
        {
            return File.OpenRead(path);
        }
        catch (Exception exception) when (exception is FileNotFoundException or DirectoryNotFoundException)
        {
            throw new SourceException(SourceError.NotFound, "The file does not exist.", exception);
        }
        catch (UnauthorizedAccessException exception)
        {
            throw new SourceException(SourceError.AccessDenied, "The file cannot be read.", exception);
        }
    }

    private static void EnsureExists(string directory)
    {
        if (!Directory.Exists(directory))
        {
            throw new SourceException(SourceError.NotFound, $"Folder '{directory}' does not exist.");
        }
    }
}
