using Offscreen.Infrastructure.Persistence;

namespace Offscreen.Infrastructure.Tests.Persistence;

public sealed class RemoveSourceTests : IDisposable
{
    private readonly string _directory = Directory.CreateTempSubdirectory("offscreen-remove-").FullName;
    private readonly OffscreenDb _db;
    private readonly LibraryStore _store;

    public RemoveSourceTests()
    {
        _db = new OffscreenDb(Path.Combine(_directory, "offscreen.db"));
        using var connection = _db.OpenConnection();
        Migrator.Apply(connection);
        _store = new LibraryStore(_db);
    }

    public void Dispose()
    {
        _db.Dispose();
        Microsoft.Data.Sqlite.SqliteConnection.ClearAllPools();
        Directory.Delete(_directory, recursive: true);
    }

    [Fact]
    public void RemoveSource_HidesItsMedia()
    {
        var source = AddMedia("nas", "smb://nas/media");
        var movie = Assert.Single(_store.GetMovies());

        _store.RemoveSource(source);

        Assert.Empty(_store.GetMovies());
        Assert.Null(_store.GetMovieDetail(movie.Id));
        Assert.Empty(_store.GetAllSeries());
        Assert.Empty(_store.GetAlbums());
        Assert.Empty(_store.GetRecentlyAdded(10));
    }

    [Fact]
    public void RemoveSource_ThenAddingItAgain_ShowsItsMediaOnce()
    {
        _store.RemoveSource(AddMedia("nas", "smb://nas/media"));

        AddMedia("nas", "smb://nas/media");

        Assert.Single(_store.GetMovies());
        Assert.Single(_store.GetAllSeries());
        Assert.Single(_store.GetAlbums());
    }

    private long AddMedia(string name, string uri)
    {
        var source = _store.AddSource(name, "smb", uri);
        _store.InsertMovie(AddFile(source.Id, $"{uri}/Sintel (2010).mkv"), "Sintel", 2010);
        _store.InsertEpisode(AddFile(source.Id, $"{uri}/Show S01E01.mkv"), "Show", 1, 1, null);
        _store.InsertTrack(AddFile(source.Id, $"{uri}/01 - Track.mp3"), "Track", "Artist", "Album", 1);
        return source.Id;
    }

    private long AddFile(long sourceId, string path) =>
        _store.InsertFile(sourceId, new(path, 1, DateTime.UtcNow));
}
