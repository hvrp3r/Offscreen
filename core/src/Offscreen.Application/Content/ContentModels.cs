using System.Diagnostics.CodeAnalysis;

namespace Offscreen.Application.Content;

[SuppressMessage("Naming", "CA1711", Justification = "A collection of the catalog, not a .NET collection.")]
public sealed record ContentCollection(string Id, string Title, string? Description = null);

public sealed record ContentLicense(string Name, Uri Url);

public sealed record ContentItem(
    string Id,
    string Title,
    ContentLicense License,
    int? Year = null,
    string? Overview = null,
    string? Credit = null,
    int? DurationSeconds = null,
    Uri? PosterUrl = null,
    Uri? PageUrl = null);

// NextCursor is opaque to the caller and null on the last page.
public sealed record ContentPage(IReadOnlyList<ContentItem> Items, string? NextCursor = null);

public sealed record PlayableMedia(Uri Url, string? MimeType = null);
