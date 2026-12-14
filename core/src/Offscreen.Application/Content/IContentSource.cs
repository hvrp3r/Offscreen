namespace Offscreen.Application.Content;

// Browses a catalog the library does not own. Failures are reported as ContentSourceException.
public interface IContentSource
{
    Task<IReadOnlyList<ContentCollection>> ListCollectionsAsync(CancellationToken cancellationToken = default);

    Task<ContentPage> ListItemsAsync(
        string collectionId, string? cursor = null, CancellationToken cancellationToken = default);

    Task<PlayableMedia> ResolveAsync(string itemId, CancellationToken cancellationToken = default);
}
