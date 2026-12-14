using Microsoft.Extensions.Logging.Abstractions;
using Offscreen.Application.Content;

namespace Offscreen.Application.Tests.Content;

public sealed class ContentIndexerTests
{
    private readonly FakeSource _source = new();
    private readonly FakeStore _store = new();

    private static CancellationToken Cancellation => TestContext.Current.CancellationToken;

    [Fact]
    public async Task Walk_TakesOnePageOfEachCollectionInTurn()
    {
        _source.Add("silent", ["a", "b"], ["c"]);
        _source.Add("prelinger", ["d"]);

        Assert.True(await Walk());

        Assert.Equal(["silent:", "prelinger:", "silent:1"], _source.Asked);
        Assert.Equal(["a", "b", "d", "c"], _store.Saved);
        Assert.True(_store.Pruned);
        Assert.InRange(
            _store.SeenBefore,
            DateTimeOffset.UtcNow - ContentIndexer.GracePeriod - TimeSpan.FromMinutes(1),
            DateTimeOffset.UtcNow - ContentIndexer.GracePeriod);
    }

    [Fact]
    public async Task Walk_StopsAtTheCapOfTheSource()
    {
        _source.Add("silent", ["a", "b"], ["c", "d"], ["e"]);

        Assert.True(await Walk(cap: 3));

        Assert.Equal(["a", "b", "c"], _store.Saved);
        Assert.Equal(["silent:", "silent:1"], _source.Asked);
        Assert.Equal(3, _store.Kept);
    }

    [Fact]
    public async Task Walk_EndsWhenASourceRepeatsItsCursor()
    {
        _source.Add("endless", ["a"], ["a"]);
        _source.RepeatLastCursor = true;

        Assert.True(await Walk());

        Assert.Equal(["endless:", "endless:1"], _source.Asked);
    }

    [Fact]
    public async Task Walk_ThatFails_KeepsThePreviousEntries()
    {
        _source.Add("broken", ["a"]);
        _source.Add("silent", ["b"]);
        _source.Broken = "broken";

        Assert.False(await Walk());

        Assert.Equal(["b"], _store.Saved);
        Assert.False(_store.Pruned);
    }

    [Fact]
    public async Task Walk_OfASourceThatCannotListItsCollections_ChangesNothing()
    {
        _source.Failure = new ContentSourceException(ContentSourceError.Stopped, "stopped");

        Assert.False(await Walk());

        Assert.Empty(_store.Saved);
        Assert.False(_store.Pruned);
    }

    private Task<bool> Walk(int cap = 100) =>
        new ContentIndexer(
                new ContentSources([new ContentSourceRegistration("org.example.films", "Films", _source)]),
                _store,
                new ContentIndexerOptions { EntriesPerSource = cap, PageDelay = TimeSpan.Zero },
                TimeProvider.System,
                NullLogger<ContentIndexer>.Instance)
            .WalkAsync(Cancellation);

    private sealed class FakeStore : IContentEntryStore
    {
        public List<string> Saved { get; } = [];

        public bool Pruned { get; private set; }

        public int Kept { get; private set; }

        public DateTimeOffset SeenBefore { get; private set; }

        public void SaveContentEntries(string extensionId, IReadOnlyList<ContentItem> items, DateTimeOffset seenAt) =>
            Saved.AddRange(items.Select(item => item.Id));

        public void PruneContentEntries(string extensionId, DateTimeOffset seenBefore, int keep) =>
            (Pruned, Kept, SeenBefore) = (true, keep, seenBefore);
    }

    private sealed class FakeSource : IContentSource
    {
        private static readonly ContentLicense License = new("CC0", new Uri("https://example.org/cc0"));

        private readonly List<(string Id, string[][] Pages)> _collections = [];

        public List<string> Asked { get; } = [];

        public ContentSourceException? Failure { get; set; }

        public string? Broken { get; set; }

        public bool RepeatLastCursor { get; set; }

        public bool IsStopped => false;

        public void Add(string collection, params string[][] pages) => _collections.Add((collection, pages));

        public Task<IReadOnlyList<ContentCollection>> ListCollectionsAsync(
            CancellationToken cancellationToken = default) =>
            Failure is null
                ? Task.FromResult<IReadOnlyList<ContentCollection>>(
                    [.. _collections.Select(collection => new ContentCollection(collection.Id, collection.Id))])
                : Task.FromException<IReadOnlyList<ContentCollection>>(Failure);

        public Task<ContentPage> ListItemsAsync(
            string collectionId, string? cursor = null, CancellationToken cancellationToken = default)
        {
            Asked.Add($"{collectionId}:{cursor}");
            if (collectionId == Broken)
            {
                return Task.FromException<ContentPage>(
                    new ContentSourceException(ContentSourceError.Failed, "unreachable"));
            }

            var pages = _collections.Single(collection => collection.Id == collectionId).Pages;
            var page = cursor is null ? 0 : int.Parse(cursor, System.Globalization.CultureInfo.InvariantCulture);
            var next = page + 1 < pages.Length ? $"{page + 1}"
                : RepeatLastCursor ? $"{page}" : null;
            return Task.FromResult(new ContentPage(
                [.. pages[page].Select(id => new ContentItem(id, id, License))], next));
        }

        public Task<PlayableMedia> ResolveAsync(string itemId, CancellationToken cancellationToken = default) =>
            throw new NotSupportedException();
    }
}
