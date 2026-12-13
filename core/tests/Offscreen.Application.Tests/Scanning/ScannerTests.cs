using Microsoft.Extensions.Logging.Abstractions;
using Offscreen.Application.Scanning;
using Offscreen.Application.Sources;
using Offscreen.Domain;

namespace Offscreen.Application.Tests.Scanning;

public sealed class ScannerTests
{
    private readonly FakeSourceProvider _files = new();
    private readonly FakeLibraryStore _store = new();
    private readonly Scanner _scanner;

    public ScannerTests()
    {
        _scanner = new Scanner(new SourceProviders([_files]), _store, NullLogger<Scanner>.Instance);
    }

    [Fact]
    public void Scan_UnreachableSource_KeepsLibrary()
    {
        var source = _store.AddSource("test", "local", "/offline");
        _store.InsertFile(source.Id, new FileSnapshot("/offline/Movie.mkv", 500, DateTime.UnixEpoch));

        Assert.Throws<SourceException>(() => _scanner.Scan(source.Id));

        Assert.Single(_store.GetFiles(source.Id));
    }

    [Fact]
    public void Scan_AddsNewFiles()
    {
        var source = _store.AddSource("test", "local", "/media");
        _files.SetFiles("/media", [
            new FileSnapshot("/media/Movie.mkv", 1000, new DateTime(2024, 1, 1, 0, 0, 0, DateTimeKind.Utc)),
        ]);

        var result = _scanner.Scan(source.Id);

        Assert.Equal(1, result.Added);
        Assert.Equal(0, result.Removed);
        Assert.Equal(0, result.Moved);
        Assert.Single(_store.GetFiles(source.Id));
    }

    [Fact]
    public void Scan_RemovesDeletedFiles()
    {
        var source = _store.AddSource("test", "local", "/media");
        var snapshot = new FileSnapshot("/media/Old.mkv", 500, new DateTime(2024, 1, 1, 0, 0, 0, DateTimeKind.Utc));
        _store.InsertFile(source.Id, snapshot);
        _files.SetFiles("/media", []);

        var result = _scanner.Scan(source.Id);

        Assert.Equal(0, result.Added);
        Assert.Equal(1, result.Removed);
        Assert.Empty(_store.GetFiles(source.Id));
    }

    [Fact]
    public void Scan_DetectsModifiedFiles()
    {
        var source = _store.AddSource("test", "local", "/media");
        _store.InsertFile(source.Id, new FileSnapshot("/media/Movie.mkv", 500, new DateTime(2024, 1, 1, 0, 0, 0, DateTimeKind.Utc)));
        _files.SetFiles("/media", [
            new FileSnapshot("/media/Movie.mkv", 800, new DateTime(2024, 6, 1, 0, 0, 0, DateTimeKind.Utc)),
        ]);

        var result = _scanner.Scan(source.Id);

        Assert.Equal(0, result.Added);
        Assert.Equal(0, result.Removed);
        Assert.Equal(1, result.Modified);
        var stored = _store.GetFiles(source.Id);
        Assert.Equal(800, stored[0].Size);
    }

    [Fact]
    public void Scan_DetectsMovedFiles()
    {
        var source = _store.AddSource("test", "local", "/media");
        _store.InsertFile(source.Id, new FileSnapshot("/media/old/Movie.mkv", 500, new DateTime(2024, 1, 1, 0, 0, 0, DateTimeKind.Utc)));
        _files.SetContent("/media/old/Movie.mkv", [1, 2, 3]);
        _files.SetContent("/media/new/Movie.mkv", [1, 2, 3]);
        _files.SetFiles("/media", [
            new FileSnapshot("/media/new/Movie.mkv", 500, new DateTime(2024, 1, 1, 0, 0, 0, DateTimeKind.Utc)),
        ]);

        var result = _scanner.Scan(source.Id);

        Assert.Equal(1, result.Moved);
        Assert.Equal(0, result.Added);
        Assert.Equal(0, result.Removed);
        var stored = _store.GetFiles(source.Id);
        Assert.Single(stored);
        Assert.Equal("/media/new/Movie.mkv", stored[0].Path);
    }

    [Fact]
    public void Scan_UnchangedFiles_NoChanges()
    {
        var source = _store.AddSource("test", "local", "/media");
        var snapshot = new FileSnapshot("/media/Movie.mkv", 500, new DateTime(2024, 1, 1, 0, 0, 0, DateTimeKind.Utc));
        _store.InsertFile(source.Id, snapshot);
        _files.SetFiles("/media", [snapshot]);

        var result = _scanner.Scan(source.Id);

        Assert.Equal(0, result.Added);
        Assert.Equal(0, result.Removed);
        Assert.Equal(0, result.Modified);
        Assert.Equal(0, result.Moved);
    }

    [Fact]
    public void Scan_CreatesMovieForVideoFile()
    {
        var source = _store.AddSource("test", "local", "/media");
        _files.SetFiles("/media", [
            new FileSnapshot("/media/Inception (2010).mkv", 1000, new DateTime(2024, 1, 1, 0, 0, 0, DateTimeKind.Utc)),
        ]);

        _scanner.Scan(source.Id);

        var movie = Assert.Single(_store.Movies);
        Assert.Equal("Inception", movie.Title);
        Assert.Equal(2010, movie.Year);
    }

    [Fact]
    public void Scan_CreatesEpisodeForSeriesFile()
    {
        var source = _store.AddSource("test", "local", "/media");
        _files.SetFiles("/media", [
            new FileSnapshot("/media/Breaking.Bad.S01E01.Pilot.mkv", 1000, new DateTime(2024, 1, 1, 0, 0, 0, DateTimeKind.Utc)),
        ]);

        _scanner.Scan(source.Id);

        var episode = Assert.Single(_store.Episodes);
        Assert.Equal("Breaking Bad", episode.Series);
        Assert.Equal(1, episode.Season);
        Assert.Equal(1, episode.Episode);
    }

    private sealed class FakeSourceProvider : ISourceProvider
    {
        private readonly Dictionary<string, List<FileSnapshot>> _directories = new(StringComparer.OrdinalIgnoreCase);
        private readonly Dictionary<string, byte[]> _contents = new(StringComparer.OrdinalIgnoreCase);

        public string Kind => "local";

        public void SetFiles(string directory, List<FileSnapshot> files) => _directories[directory] = files;
        public void SetContent(string path, byte[] content) => _contents[path] = content;

        public string Normalize(string uri) => uri;

        public void Probe(string uri, SourceCredentials? credentials)
        {
        }

        public IEnumerable<FileSnapshot> Enumerate(Source source) =>
            _directories.TryGetValue(source.Uri, out var files)
                ? files
                : throw new SourceException(SourceError.Unreachable, "unreachable");

        public Stream Open(Source source, string path) =>
            _contents.TryGetValue(path, out var content)
                ? new MemoryStream(content)
                : throw new SourceException(SourceError.NotFound, "missing");
    }

    private sealed class FakeLibraryStore : ILibraryStore
    {
        private long _nextId = 1;
        private readonly List<Source> _sources = [];
        private readonly Dictionary<long, List<(long Id, FileSnapshot Snapshot, byte[]? Hash)>> _files = [];
        public List<(long FileId, string Title, int? Year)> Movies { get; } = [];
        public List<(long FileId, string Series, int Season, int Episode, string? Title)> Episodes { get; } = [];
        public List<(long FileId, string Title, string? Artist, string? Album, int? TrackNumber)> Tracks { get; } = [];

        public IReadOnlyList<Source> GetSources() => _sources;
        public Source? GetSource(long id) => _sources.Find(s => s.Id == id);

        public Source AddSource(string name, string kind, string uri)
        {
            var source = new Source(_nextId++, name, kind, uri, DateTime.UtcNow);
            _sources.Add(source);
            _files[source.Id] = [];
            return source;
        }

        public void RemoveSource(long id)
        {
            _sources.RemoveAll(s => s.Id == id);
            _files.Remove(id);
        }

        public IReadOnlyList<StoredFile> GetFiles(long sourceId)
        {
            if (!_files.TryGetValue(sourceId, out var files)) return [];
            return files.Select(f => new StoredFile(f.Id, f.Snapshot.Path, f.Snapshot.Size, f.Snapshot.ModifiedAt)).ToList();
        }

        public long InsertFile(long sourceId, FileSnapshot snapshot)
        {
            var id = _nextId++;
            _files[sourceId].Add((id, snapshot, null));
            return id;
        }

        public void UpdateFile(long fileId, FileSnapshot snapshot)
        {
            foreach (var files in _files.Values)
            {
                var idx = files.FindIndex(f => f.Id == fileId);
                if (idx >= 0) { files[idx] = (fileId, snapshot, files[idx].Hash); return; }
            }
        }

        public void MoveFile(long fileId, string newPath)
        {
            foreach (var files in _files.Values)
            {
                var idx = files.FindIndex(f => f.Id == fileId);
                if (idx >= 0)
                {
                    var (id, old, hash) = files[idx];
                    files[idx] = (id, new FileSnapshot(newPath, old.Size, old.ModifiedAt), hash);
                    return;
                }
            }
        }

        public void RemoveFile(long fileId)
        {
            foreach (var files in _files.Values)
                files.RemoveAll(f => f.Id == fileId);
        }

        public void SetFileHash(long fileId, byte[] hash)
        {
            foreach (var files in _files.Values)
            {
                var idx = files.FindIndex(f => f.Id == fileId);
                if (idx >= 0) { files[idx] = (fileId, files[idx].Snapshot, hash); return; }
            }
        }

        public byte[]? GetFileHash(long fileId)
        {
            foreach (var files in _files.Values)
            {
                var entry = files.Find(f => f.Id == fileId);
                if (entry.Id == fileId) return entry.Hash;
            }
            return null;
        }

        public void InsertMovie(long fileId, string title, int? year) =>
            Movies.Add((fileId, title, year));

        public void InsertEpisode(long fileId, string seriesTitle, int season, int episode, string? episodeTitle) =>
            Episodes.Add((fileId, seriesTitle, season, episode, episodeTitle));

        public void InsertTrack(long fileId, string title, string? artist, string? album, int? trackNumber) =>
            Tracks.Add((fileId, title, artist, album, trackNumber));

        public IReadOnlyList<Movie> GetMovies() => [];
        public IReadOnlyList<Series> GetAllSeries() => [];
        public IReadOnlyList<Album> GetAlbums() => [];
        public IReadOnlyList<RecentItem> GetRecentlyAdded(int limit) => [];
    }
}
