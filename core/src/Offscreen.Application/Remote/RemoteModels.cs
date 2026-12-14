namespace Offscreen.Application.Remote;

/// <summary>An audio or subtitle track of what plays.</summary>
public sealed record MediaTrack(string Id, string? Title = null, string? Language = null);

public sealed record RendererState(
    string Status,
    string? Title = null,
    long PositionMs = 0,
    long DurationMs = 0,
    double Volume = 100,
    IReadOnlyList<MediaTrack>? AudioTracks = null,
    IReadOnlyList<MediaTrack>? SubtitleTracks = null,
    string? AudioTrack = null,
    string? SubtitleTrack = null)
{
    public const string Idle = "idle";
    public const string Playing = "playing";
    public const string Paused = "paused";
    public const string Buffering = "buffering";
    public const string Ended = "ended";
    public const string Failed = "error";

    public static readonly IReadOnlySet<string> Statuses =
        new HashSet<string>(StringComparer.Ordinal) { Idle, Playing, Paused, Buffering, Ended, Failed };
}

/// <summary>Something to play: a film of the library, a video on the web, or a file sent by a device.</summary>
public sealed record PlayItem(
    long? MovieId = null,
    long? VersionId = null,
    string? Url = null,
    string? MediaId = null,
    string? Title = null);

public sealed record QueueEntry(string Id, PlayItem Item);

public sealed record RendererCommand(
    string? Command,
    long? PositionMs = null,
    long? OffsetMs = null,
    double? Volume = null,
    string? Key = null,
    string? TrackId = null,
    PlayItem? Item = null);

public sealed record RendererSnapshot(
    string Id, string Name, RendererState State, IReadOnlyList<QueueEntry> Queue);

/// <summary>What the core tells a connected client.</summary>
public abstract record RemoteMessage;

public sealed record RenderersChanged(IReadOnlyList<RendererSnapshot> Renderers) : RemoteMessage;

public sealed record RendererRegistered(string RendererId) : RemoteMessage;

public sealed record PlaybackStateChanged(string RendererId, RendererState State) : RemoteMessage;

public sealed record QueueChanged(string RendererId, IReadOnlyList<QueueEntry> Items) : RemoteMessage;

public sealed record CommandReceived(RendererCommand Command) : RemoteMessage;
