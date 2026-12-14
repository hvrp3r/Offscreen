namespace Offscreen.Domain;

// License names the terms of a film that only content sources offer.
public sealed record Movie(
    long Id,
    string Title,
    string? SortTitle,
    int? Year,
    string? Overview,
    string? PosterPath,
    string? BackdropPath,
    int? RuntimeMinutes,
    DateTime AddedAt,
    string? PosterUrl,
    string? License);

// Versions come in the order they are preferred when none was used yet.
public sealed record MovieDetail(
    long Id,
    string Title,
    int? Year,
    int? RuntimeMinutes,
    string? PosterPath,
    IReadOnlyList<MovieVersion> Versions);

// Exactly one of File and Content is set.
public sealed record MovieVersion(long Id, DateTime? UsedAt, FileVersion? File, ContentVersion? Content);

public sealed record FileVersion(long FileId, string Path, long? Size, string SourceName);

public sealed record ContentVersion(
    string ExtensionId,
    string ItemId,
    string LicenseName,
    string LicenseUrl,
    string? Credit,
    string? PosterUrl,
    string? PageUrl);
