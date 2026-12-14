namespace Offscreen.Application.Content;

// Keeps what the content sources listed, each item as a version of a film.
public interface IContentEntryStore
{
    void SaveContentEntries(string extensionId, IReadOnlyList<ContentItem> items, DateTimeOffset seenAt);

    // Removes the entries last seen before the given date, then the oldest ones beyond the cap.
    void PruneContentEntries(string extensionId, DateTimeOffset seenBefore, int keep);
}
