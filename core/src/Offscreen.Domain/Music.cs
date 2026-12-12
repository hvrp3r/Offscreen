namespace Offscreen.Domain;

public sealed record Artist(
    long Id,
    string Name,
    string? SortName,
    string? ImagePath,
    DateTime AddedAt);

public sealed record Album(
    long Id,
    long? ArtistId,
    string Title,
    string? SortTitle,
    int? Year,
    string? CoverPath,
    DateTime AddedAt);

public sealed record Track(
    long Id,
    long? AlbumId,
    long? FileId,
    long? ArtistId,
    string Title,
    int? TrackNumber,
    int DiscNumber,
    int? DurationMs);
