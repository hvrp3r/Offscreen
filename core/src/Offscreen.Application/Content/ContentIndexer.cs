using Microsoft.Extensions.Logging;

namespace Offscreen.Application.Content;

public sealed record ContentIndexerOptions
{
    public int EntriesPerSource { get; init; } = 500;

    // Spares the service the source reads, and leaves room for the calls of the user.
    public TimeSpan PageDelay { get; init; } = TimeSpan.FromSeconds(1);
}

// Walks the collections of the content sources and keeps their items as library entries.
public sealed partial class ContentIndexer
{
    public static readonly TimeSpan GracePeriod = TimeSpan.FromDays(7);

    // A source can answer new cursors for ever.
    private const int MaxPagesPerWalk = 200;

    private readonly ContentSources _sources;
    private readonly IContentEntryStore _store;
    private readonly ContentIndexerOptions _options;
    private readonly TimeProvider _time;
    private readonly ILogger<ContentIndexer> _logger;

    public ContentIndexer(
        ContentSources sources,
        IContentEntryStore store,
        ContentIndexerOptions options,
        TimeProvider time,
        ILogger<ContentIndexer> logger)
    {
        _sources = sources;
        _store = store;
        _options = options;
        _time = time;
        _logger = logger;
    }

    // Returns false when a source could not be walked to the end.
    public async Task<bool> WalkAsync(CancellationToken cancellationToken = default)
    {
        var complete = true;
        foreach (var registration in _sources.All)
        {
            complete &= await WalkAsync(registration, cancellationToken);
        }

        return complete;
    }

    private async Task<bool> WalkAsync(ContentSourceRegistration registration, CancellationToken cancellationToken)
    {
        var (id, source) = (registration.Id, registration.Source);
        var started = _time.GetUtcNow();

        IReadOnlyList<ContentCollection> collections;
        try
        {
            collections = await source.ListCollectionsAsync(cancellationToken);
        }
        catch (ContentSourceException exception)
        {
            LogWalkFailed(_logger, exception, id);
            return false;
        }

        // One page of each collection in turn, so that the cap does not leave the last ones out.
        var pages = new Queue<(string Collection, string? Cursor)>(
            collections.Select(collection => (collection.Id, (string?)null)));
        var asked = new HashSet<(string, string?)>(pages);
        var seen = new HashSet<string>(StringComparer.Ordinal);
        var complete = true;

        for (var calls = 0;
            pages.Count > 0 && seen.Count < _options.EntriesPerSource && calls < MaxPagesPerWalk;
            calls++)
        {
            if (calls > 0)
            {
                await Task.Delay(_options.PageDelay, _time, cancellationToken);
            }

            var (collection, cursor) = pages.Dequeue();
            ContentPage page;
            try
            {
                page = await source.ListItemsAsync(collection, cursor, cancellationToken);
            }
            catch (ContentSourceException exception)
            {
                LogWalkFailed(_logger, exception, id);
                complete = false;
                continue;
            }

            var items = page.Items
                .Where(item => seen.Count < _options.EntriesPerSource && seen.Add(item.Id))
                .ToList();
            _store.SaveContentEntries(id, items, _time.GetUtcNow());

            if (page.NextCursor is { } next && asked.Add((collection, next)))
            {
                pages.Enqueue((collection, next));
            }
        }

        if (complete)
        {
            _store.PruneContentEntries(id, started - GracePeriod, _options.EntriesPerSource);
            LogWalked(_logger, id, seen.Count);
        }

        return complete;
    }

    [LoggerMessage(LogLevel.Warning, "The content source {Source} could not be indexed completely.")]
    private static partial void LogWalkFailed(ILogger logger, Exception exception, string source);

    [LoggerMessage(LogLevel.Information, "Indexed {Count} items of the content source {Source}.")]
    private static partial void LogWalked(ILogger logger, string source, int count);
}
