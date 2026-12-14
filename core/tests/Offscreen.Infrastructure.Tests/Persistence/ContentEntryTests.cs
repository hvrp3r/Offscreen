using Offscreen.Application.Content;
using Offscreen.Infrastructure.Persistence;

namespace Offscreen.Infrastructure.Tests.Persistence;

public sealed class ContentEntryTests : IDisposable
{
    private const string Extension = "org.example.films";

    private static readonly DateTimeOffset Monday = new(2026, 12, 7, 12, 0, 0, TimeSpan.Zero);

    private readonly string _directory = Directory.CreateTempSubdirectory("offscreen-content-").FullName;
    private readonly OffscreenDb _db;
    private readonly LibraryStore _store;

    public ContentEntryTests()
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
    public void AnEntrySeenAgain_IsTheSameFilm()
    {
        Save(Monday, ("a", "Old title"));
        var film = Assert.Single(_store.GetMovies());

        Save(Monday.AddDays(1), ("a", "New title"));

        var updated = Assert.Single(_store.GetMovies());
        Assert.Equal((film.Id, "New title"), (updated.Id, updated.Title));
    }

    [Fact]
    public void Prune_RemovesTheEntriesNotSeenSince()
    {
        Save(Monday, ("gone", "Gone"), ("kept", "Kept"));
        Save(Monday.AddDays(8), ("kept", "Kept"));

        _store.PruneContentEntries(Extension, Monday.AddDays(1), keep: 10);

        Assert.Equal("Kept", Assert.Single(_store.GetMovies()).Title);
    }

    [Fact]
    public void Prune_KeepsTheLastSeenEntriesUpToTheCap()
    {
        Save(Monday, ("old", "Old"));
        Save(Monday.AddDays(1), ("a", "A"), ("b", "B"));

        _store.PruneContentEntries(Extension, Monday.AddDays(-7), keep: 2);

        Assert.Equal(["A", "B"], _store.GetMovies().Select(movie => movie.Title));
    }

    [Fact]
    public void Prune_LeavesTheOtherSourcesAlone()
    {
        Save(Monday, ("a", "A"));

        _store.PruneContentEntries("org.example.other", Monday.AddDays(1), keep: 0);

        Assert.Single(_store.GetMovies());
    }

    [Fact]
    public void Films_AreListedByTitleWhateverTheirCase()
    {
        Save(Monday, ("z", "zebra"), ("a", "Ant"), ("b", "bee"));

        Assert.Equal(["Ant", "bee", "zebra"], _store.GetMovies().Select(movie => movie.Title));
    }

    private void Save(DateTimeOffset seenAt, params (string Id, string Title)[] items)
    {
        var license = new ContentLicense("CC0", new Uri("https://example.org/cc0"));
        _store.SaveContentEntries(
            Extension, [.. items.Select(item => new ContentItem(item.Id, item.Title, license))], seenAt);
    }
}
