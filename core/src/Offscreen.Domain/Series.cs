namespace Offscreen.Domain;

public sealed record Series(
    long Id,
    string Title,
    string? SortTitle,
    int? Year,
    string? Overview,
    string? PosterPath,
    string? BackdropPath,
    DateTime AddedAt);

public sealed record Season(
    long Id,
    long SeriesId,
    int SeasonNumber,
    string? Title,
    string? PosterPath);

public sealed record Episode(
    long Id,
    long SeasonId,
    long? FileId,
    int EpisodeNumber,
    string? Title,
    string? Overview,
    int? RuntimeMinutes);
