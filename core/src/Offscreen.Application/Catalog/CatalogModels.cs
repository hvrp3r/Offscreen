namespace Offscreen.Application.Catalog;

// Seasons are in watching order, with the specials (season 0) last.
public sealed record SeriesDetail(
    long Id,
    string Title,
    int? Year,
    string? Overview,
    string? PosterPath,
    IReadOnlyList<SeasonDetail> Seasons);

public sealed record SeasonDetail(int Number, string? Title, IReadOnlyList<EpisodeItem> Episodes);

public sealed record EpisodeItem(
    long Id,
    int Number,
    string? Title,
    string? Overview,
    int? RuntimeMinutes,
    long FileId);

public sealed record AlbumDetail(
    long Id,
    string Title,
    int? Year,
    string? CoverPath,
    long? ArtistId,
    string? Artist,
    IReadOnlyList<TrackItem> Tracks);

public sealed record TrackItem(
    long Id,
    string Title,
    int DiscNumber,
    int? TrackNumber,
    int? DurationMs,
    long FileId,
    string? Artist,
    string? Album);

public sealed record ArtistSummary(long Id, string Name);

public sealed record ArtistDetail(
    long Id,
    string Name,
    IReadOnlyList<ArtistAlbum> Albums,
    IReadOnlyList<TrackItem> Tracks);

public sealed record ArtistAlbum(long Id, string Title, int? Year, string? CoverPath);
