namespace Offscreen.Domain;

public sealed record Movie(
    long Id,
    long? FileId,
    string Title,
    string? SortTitle,
    int? Year,
    string? Overview,
    string? PosterPath,
    string? BackdropPath,
    int? RuntimeMinutes,
    DateTime AddedAt);
