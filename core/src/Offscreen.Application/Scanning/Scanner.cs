using System.Security.Cryptography;
using Microsoft.Extensions.Logging;
using Offscreen.Application.Sources;
using Offscreen.Domain;

namespace Offscreen.Application.Scanning;

public sealed partial class Scanner
{
    private const int QuickHashSize = 64 * 1024;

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

        foreach (var (path, snapshot) in onDisk)
        {
            if (stored.TryGetValue(path, out var existing))
            {
                if (existing.Size != snapshot.Size || existing.ModifiedAt != snapshot.ModifiedAt)
                {
                    modified.Add((existing, snapshot));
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

        var moves = DetectMoves(provider, source, removed, added);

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
            Recognize(fileId, snapshot.Path);
            LogAdded(_logger, snapshot.Path);
        }

        foreach (var (existing, snapshot) in modified)
        {
            _store.UpdateFile(existing.Id, snapshot);
            LogModified(_logger, snapshot.Path);
        }

        foreach (var file in removed)
        {
            _store.RemoveFile(file.Id);
            LogRemoved(_logger, file.Path);
        }

        LogScanComplete(_logger, source.Name, added.Count, removed.Count, moves.Count, modified.Count);

        return new ScanResult(added.Count, removed.Count, moves.Count, modified.Count);
    }

    private List<(StoredFile From, FileSnapshot To)> DetectMoves(
        ISourceProvider provider, Source source, List<StoredFile> removed, List<FileSnapshot> added)
    {
        if (removed.Count == 0 || added.Count == 0)
        {
            return [];
        }

        var moves = new List<(StoredFile, FileSnapshot)>();
        var hashToRemoved = new Dictionary<string, StoredFile>();

        foreach (var file in removed)
        {
            var hash = _store.GetFileHash(file.Id);
            if (hash is null)
            {
                var computed = QuickHash(provider, source, file.Path);
                if (computed.Length > 0)
                {
                    _store.SetFileHash(file.Id, computed);
                    hash = computed;
                }
            }

            if (hash is { Length: > 0 })
            {
                hashToRemoved[Convert.ToHexString(hash)] = file;
            }
        }

        foreach (var snapshot in added.ToList())
        {
            var hash = QuickHash(provider, source, snapshot.Path);
            if (hash.Length == 0) continue;

            var hex = Convert.ToHexString(hash);
            if (hashToRemoved.TryGetValue(hex, out var match))
            {
                moves.Add((match, snapshot));
                hashToRemoved.Remove(hex);
            }
        }

        return moves;
    }

    private static byte[] QuickHash(ISourceProvider provider, Source source, string path)
    {
        try
        {
            using var stream = provider.Open(source, path);
            var buffer = new byte[Math.Min(QuickHashSize, stream.Length)];
            stream.ReadExactly(buffer);
            return SHA256.HashData(buffer);
        }
        catch (Exception exception) when (exception is SourceException or IOException)
        {
            return [];
        }
    }

    private void Recognize(long fileId, string path)
    {
        var match = FilenameRecognizer.Recognize(path);
        switch (match)
        {
            case FilenameMatch.MovieMatch m:
                _store.InsertMovie(fileId, m.Title, m.Year);
                break;
            case FilenameMatch.EpisodeMatch e:
                _store.InsertEpisode(fileId, e.SeriesTitle, e.Season, e.Episode, e.EpisodeTitle);
                break;
            case FilenameMatch.TrackMatch t:
                _store.InsertTrack(fileId, t.Title, t.Artist, t.Album, t.TrackNumber);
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
