using System.Buffers.Binary;
using System.Security.Cryptography;
using Microsoft.Extensions.Logging;
using Offscreen.Application.Sources;
using Offscreen.Domain;

namespace Offscreen.Application.Scanning;

public sealed partial class Scanner
{
    private const int QuickHashBlockSize = 64 * 1024;

    private readonly SourceProviders _providers;
    private readonly ILibraryStore _store;
    private readonly ILogger<Scanner> _logger;

    public Scanner(SourceProviders providers, ILibraryStore store, ILogger<Scanner> logger)
    {
        _providers = providers;
        _store = store;
        _logger = logger;
    }

    public ScanResult Scan(long sourceId)
    {
        var source = _store.GetSource(sourceId)
            ?? throw new InvalidOperationException($"Source {sourceId} not found.");

        var provider = _providers.Get(source.Kind);

        var onDisk = provider.Enumerate(source)
            .ToDictionary(f => f.Path, StringComparer.OrdinalIgnoreCase);

        var stored = _store.GetFiles(sourceId)
            .ToDictionary(f => f.Path, StringComparer.OrdinalIgnoreCase);

        var added = new List<FileSnapshot>();
        var modified = new List<(StoredFile Stored, FileSnapshot Disk)>();
        var removed = new List<StoredFile>();
        var unhashed = new List<StoredFile>();

        foreach (var (path, snapshot) in onDisk)
        {
            if (stored.TryGetValue(path, out var existing))
            {
                if (existing.Size != snapshot.Size || existing.ModifiedAt != snapshot.ModifiedAt)
                {
                    modified.Add((existing, snapshot));
                }
                else if (existing.QuickHash is null)
                {
                    unhashed.Add(existing);
                }
            }
            else
            {
                added.Add(snapshot);
            }
        }

        foreach (var (path, file) in stored)
        {
            if (!onDisk.ContainsKey(path))
            {
                removed.Add(file);
            }
        }

        using var reader = provider.OpenReader(source);
        var addedHashes = added.ToDictionary(f => f.Path, f => QuickHash(reader, f.Path));
        var moves = DetectMoves(removed, added, addedHashes);

        foreach (var (from, to) in moves)
        {
            _store.MoveFile(from.Id, to.Path);
            _store.UpdateFile(from.Id, to);
            removed.Remove(from);
            added.Remove(to);
            LogMoved(_logger, from.Path, to.Path);
        }

        foreach (var snapshot in added)
        {
            var fileId = _store.InsertFile(sourceId, snapshot);
            _store.SetFileHash(fileId, addedHashes[snapshot.Path]);
            Recognize(fileId, snapshot.Path, source.Uri);
            LogAdded(_logger, snapshot.Path);
        }

        foreach (var (existing, snapshot) in modified)
        {
            _store.UpdateFile(existing.Id, snapshot);
            _store.SetFileHash(existing.Id, QuickHash(reader, snapshot.Path));
            LogModified(_logger, snapshot.Path);
        }

        foreach (var file in unhashed)
        {
            _store.SetFileHash(file.Id, QuickHash(reader, file.Path));
        }

        foreach (var file in removed)
        {
            _store.RemoveFile(file.Id);
            LogRemoved(_logger, file.Path);
        }

        LogScanComplete(_logger, source.Name, added.Count, removed.Count, moves.Count, modified.Count);

        return new ScanResult(added.Count, removed.Count, moves.Count, modified.Count);
    }

    // Removed files can no longer be read, so they are matched on the hash stored while they could.
    private static List<(StoredFile From, FileSnapshot To)> DetectMoves(
        List<StoredFile> removed, List<FileSnapshot> added, Dictionary<string, byte[]?> addedHashes)
    {
        var hashToRemoved = new Dictionary<string, StoredFile>();
        foreach (var file in removed)
        {
            if (file.QuickHash is { } hash)
            {
                hashToRemoved[Convert.ToHexString(hash)] = file;
            }
        }

        var moves = new List<(StoredFile, FileSnapshot)>();
        foreach (var snapshot in added)
        {
            if (addedHashes[snapshot.Path] is { } hash
                && hashToRemoved.Remove(Convert.ToHexString(hash), out var match))
            {
                moves.Add((match, snapshot));
            }
        }

        return moves;
    }

    private static byte[]? QuickHash(ISourceReader reader, string path)
    {
        try
        {
            using var stream = reader.Open(path);
            var length = stream.Length;
            var head = (int)Math.Min(QuickHashBlockSize, length);
            var tail = (int)Math.Min(QuickHashBlockSize, length - head);

            var data = new byte[sizeof(long) + head + tail];
            BinaryPrimitives.WriteInt64LittleEndian(data, length);
            stream.ReadExactly(data.AsSpan(sizeof(long), head));
            stream.Seek(-tail, SeekOrigin.End);
            stream.ReadExactly(data.AsSpan(sizeof(long) + head, tail));
            return SHA256.HashData(data);
        }
        catch (Exception exception) when (exception is SourceException or IOException)
        {
            return null;
        }
    }

    private void Recognize(long fileId, string path, string sourceRoot)
    {
        var match = FilenameRecognizer.Recognize(path, sourceRoot);
        switch (match)
        {
            case FilenameMatch.MovieMatch m:
                _store.InsertMovie(fileId, m.Title, m.Year);
                break;
            case FilenameMatch.EpisodeMatch e:
                _store.InsertEpisode(fileId, e.SeriesTitle, e.Season, e.Episode, e.EpisodeTitle);
                break;
            case FilenameMatch.TrackMatch t:
                _store.InsertTrack(fileId, t.Title, t.Artist, t.Album, t.TrackNumber, t.DiscNumber);
                break;
        }
    }

    [LoggerMessage(Level = LogLevel.Debug, Message = "Moved {From} -> {To}")]
    private static partial void LogMoved(ILogger logger, string from, string to);

    [LoggerMessage(Level = LogLevel.Debug, Message = "Added {Path}")]
    private static partial void LogAdded(ILogger logger, string path);

    [LoggerMessage(Level = LogLevel.Debug, Message = "Modified {Path}")]
    private static partial void LogModified(ILogger logger, string path);

    [LoggerMessage(Level = LogLevel.Debug, Message = "Removed {Path}")]
    private static partial void LogRemoved(ILogger logger, string path);

    [LoggerMessage(Level = LogLevel.Information, Message = "Scanned {Source}: {Added} added, {Removed} removed, {Moved} moved, {Modified} modified")]
    private static partial void LogScanComplete(ILogger logger, string source, int added, int removed, int moved, int modified);
}
