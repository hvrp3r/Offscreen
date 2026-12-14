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

public sealed record MovieDetail(
    long Id,
    string Title,
    int? Year,
    int? RuntimeMinutes,
    string? PosterPath,
    string? FilePath);
