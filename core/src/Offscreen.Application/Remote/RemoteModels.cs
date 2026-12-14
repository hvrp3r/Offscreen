namespace Offscreen.Application.Remote;

public sealed record RendererState(
    string Status,
    string? Title = null,
    long PositionMs = 0,
    long DurationMs = 0,
    double Volume = 100)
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

public sealed record RendererCommand(
    string? Command,
    long? PositionMs = null,
    long? OffsetMs = null,
    double? Volume = null,
    string? Key = null);

public sealed record RendererSnapshot(string Id, string Name, RendererState State);

/// <summary>What the core tells a connected client.</summary>
public abstract record RemoteMessage;

public sealed record RenderersChanged(IReadOnlyList<RendererSnapshot> Renderers) : RemoteMessage;

public sealed record RendererRegistered(string RendererId) : RemoteMessage;

public sealed record PlaybackStateChanged(string RendererId, RendererState State) : RemoteMessage;

public sealed record CommandReceived(RendererCommand Command) : RemoteMessage;
