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
        AddFile("/media/old/Movie.mkv", [1, 2, 3]);
        _scanner.Scan(source.Id);
        var id = Assert.Single(_store.GetFiles(source.Id)).Id;

        _files.Move("/media/old/Movie.mkv", "/media/new/Movie.mkv");
        var result = _scanner.Scan(source.Id);

        Assert.Equal(new ScanResult(0, 0, 1, 0), result);
        var stored = Assert.Single(_store.GetFiles(source.Id));
        Assert.Equal(id, stored.Id);
        Assert.Equal("/media/new/Movie.mkv", stored.Path);
    }

    [Fact]
    public void Scan_HashesStoredFilesThatHaveNone()
    {
        var source = _store.AddSource("test", "local", "/media");
        AddFile("/media/old/Movie.mkv", [1, 2, 3]);
        _store.InsertFile(source.Id, _files.Snapshot("/media/old/Movie.mkv"));
        _scanner.Scan(source.Id);

        _files.Move("/media/old/Movie.mkv", "/media/new/Movie.mkv");
        var result = _scanner.Scan(source.Id);

        Assert.Equal(1, result.Moved);
    }

    [Fact]
    public void Scan_RehashesModifiedFiles()
    {
        var source = _store.AddSource("test", "local", "/media");
        AddFile("/media/old/Movie.mkv", [1, 2, 3]);
        _scanner.Scan(source.Id);
        AddFile("/media/old/Movie.mkv", [4, 5, 6, 7]);
        _scanner.Scan(source.Id);

        _files.Move("/media/old/Movie.mkv", "/media/new/Movie.mkv");
        var result = _scanner.Scan(source.Id);

        Assert.Equal(1, result.Moved);
    }

    [Theory]
    [InlineData(0, 0)]
    [InlineData(100_000, 1)]
    [InlineData(199_999, 0)]
    public void Scan_PairsFilesOnTheirFirstAndLastBlocks(int changedByte, int expectedMoves)
    {
        var source = _store.AddSource("test", "local", "/media");
        var content = new byte[200_000];
        AddFile("/media/old/Movie.mkv", content);
        _scanner.Scan(source.Id);

        var other = content.ToArray();
        other[changedByte] = 1;
        _files.Remove("/media/old/Movie.mkv");
        AddFile("/media/new/Movie.mkv", other);
        var result = _scanner.Scan(source.Id);

        Assert.Equal(expectedMoves, result.Moved);
    }

    [Fact]
    public void Scan_DoesNotReopenHashedUnchangedFiles()
    {
        var source = _store.AddSource("test", "local", "/media");
        AddFile("/media/Movie.mkv", [1, 2, 3]);
        _scanner.Scan(source.Id);
        _scanner.Scan(source.Id);

        Assert.Equal(1, _files.Opened);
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

    [Fact]
    public void Scan_LooseTrackAtSourceRoot_HasNoAlbum()
    {
        var source = _store.AddSource("test", "local", "/media");
        _files.SetFiles("/media", [
            new FileSnapshot("/media/Daft Punk - Around the World.mp3", 1000, DateTime.UnixEpoch),
        ]);

        _scanner.Scan(source.Id);

        Assert.Null(Assert.Single(_store.Tracks).Album);
    }

    private void AddFile(string path, byte[] content) => _files.Add("/media", path, content);

    private sealed class FakeSourceProvider : ISourceProvider
    {
        private readonly Dictionary<string, List<FileSnapshot>> _directories = new(StringComparer.OrdinalIgnoreCase);
        private readonly Dictionary<string, byte[]> _contents = new(StringComparer.OrdinalIgnoreCase);

        public string Kind => "local";

        public void SetFiles(string directory, List<FileSnapshot> files) => _directories[directory] = files;
        public int Opened { get; private set; }

        public void Add(string directory, string path, byte[] content)
        {
            if (!_directories.TryGetValue(directory, out var files)) _directories[directory] = files = [];
            files.RemoveAll(f => f.Path == path);
            files.Add(new FileSnapshot(path, content.Length, DateTime.UnixEpoch.AddSeconds(content.Length)));
            _contents[path] = content;
        }

        public void Remove(string path)
        {
            foreach (var files in _directories.Values) files.RemoveAll(f => f.Path == path);
            _contents.Remove(path);
        }

        public void Move(string from, string to)
        {
            var content = _contents[from];
            Remove(from);
            Add("/media", to, content);
        }

        public FileSnapshot Snapshot(string path) => _directories.Values.SelectMany(f => f).Single(f => f.Path == path);

        public string Normalize(string uri) => uri;

        public void Probe(string uri, SourceCredentials? credentials)
        {
        }

        public IEnumerable<FileSnapshot> Enumerate(Source source) =>
            _directories.TryGetValue(source.Uri, out var files)
                ? files
                : throw new SourceException(SourceError.Unreachable, "unreachable");

        public Stream Open(Source source, string path)
        {
            Opened++;
            return _contents.TryGetValue(path, out var content)
                ? new MemoryStream(content)
                : throw new SourceException(SourceError.NotFound, "missing");
        }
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

        public FileLocation? GetFile(long fileId) => throw new NotSupportedException();

        public IReadOnlyList<StoredFile> GetFiles(long sourceId)
        {
            if (!_files.TryGetValue(sourceId, out var files)) return [];
            return files.Select(f => new StoredFile(f.Id, f.Snapshot.Path, f.Snapshot.Size, f.Snapshot.ModifiedAt, f.Hash)).ToList();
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

        public void SetFileHash(long fileId, byte[]? hash)
        {
            foreach (var files in _files.Values)
            {
                var idx = files.FindIndex(f => f.Id == fileId);
                if (idx >= 0) { files[idx] = (fileId, files[idx].Snapshot, hash); return; }
            }
        }

        public void InsertMovie(long fileId, string title, int? year) =>
            Movies.Add((fileId, title, year));

        public void InsertEpisode(long fileId, string seriesTitle, int season, int episode, string? episodeTitle) =>
            Episodes.Add((fileId, seriesTitle, season, episode, episodeTitle));

        public void InsertTrack(
            long fileId, string title, string? artist, string? album, int? trackNumber, int discNumber = 1) =>
            Tracks.Add((fileId, title, artist, album, trackNumber));

        public IReadOnlyList<Movie> GetMovies() => [];
        public MovieDetail? GetMovieDetail(long id) => null;
        public bool MarkVersionUsed(long movieId, long versionId, DateTimeOffset at) => false;
        public IReadOnlyList<Series> GetAllSeries() => [];
        public IReadOnlyList<Album> GetAlbums() => [];
        public IReadOnlyList<RecentItem> GetRecentlyAdded(int limit) => [];
    }
}
