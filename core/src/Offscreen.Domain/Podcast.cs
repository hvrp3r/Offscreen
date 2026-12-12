namespace Offscreen.Domain;

public sealed record Podcast(
    long Id,
    string Title,
    string? FeedUrl,
    string? Description,
    string? CoverPath,
    DateTime AddedAt);

public sealed record PodcastEpisode(
    long Id,
    long PodcastId,
    long? FileId,
    int? EpisodeNumber,
    string? Title,
    string? Description,
    int? DurationMs,
    DateTime? PublishedAt);
