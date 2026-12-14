namespace Offscreen.Application.Remote;

/// <summary>A connected client. It must not block the caller.</summary>
public interface IRemoteLink
{
    /// <summary>The paired device, or null for a client on the machine of the core.</summary>
    string? DeviceId { get; }

    void Send(RemoteMessage message);

    void Close();
}

public enum CommandOutcome
{
    Sent,
    NoRenderer,
    Invalid,
    QueueEmpty,
}

public enum QueueOutcome
{
    Done,
    NoRenderer,
    NoEntry,
    Full,
}

/// <summary>The players that can be driven, and the clients that watch them.</summary>
public sealed class RemoteHub
{
    public const int MaxLinks = 32;
    public const int MaxQueueLength = 100;
    public const int MaxTitleLength = 300;
    private const int MaxNameLength = 64;
    private const int MaxTracks = 64;
    private const int MaxIdLength = 64;
    private const int MaxUrlLength = 2048;

    private static readonly HashSet<string> NavigationKeys =
        new(StringComparer.Ordinal) { "up", "down", "left", "right", "select", "back" };

    private readonly Lock _lock = new();
    private readonly List<IRemoteLink> _links = [];
    private readonly Dictionary<IRemoteLink, Renderer> _renderers = [];
    private bool _closed;

    public IReadOnlyList<RendererSnapshot> Renderers
    {
        get
        {
            lock (_lock) return Snapshot();
        }
    }

    public bool Connect(IRemoteLink link)
    {
        lock (_lock)
        {
            if (_closed || _links.Count >= MaxLinks) return false;
            _links.Add(link);
            link.Send(new RenderersChanged(Snapshot()));
            return true;
        }
    }

    public void Disconnect(IRemoteLink link)
    {
        lock (_lock)
        {
            _links.Remove(link);
            if (_renderers.Remove(link)) Broadcast(new RenderersChanged(Snapshot()));
        }
    }

    public void Register(IRemoteLink link, string? name)
    {
        lock (_lock)
        {
            if (!_links.Contains(link) || _renderers.ContainsKey(link)) return;

            var renderer = new Renderer(Guid.CreateVersion7().ToString(), Label(name, MaxNameLength) ?? "Player");
            _renderers.Add(link, renderer);
            link.Send(new RendererRegistered(renderer.Id));
            Broadcast(new RenderersChanged(Snapshot()));
        }
    }

    public void Update(IRemoteLink link, RendererState state)
    {
        if (!RendererState.Statuses.Contains(state.Status)) return;

        lock (_lock)
        {
            if (!_renderers.TryGetValue(link, out var renderer)) return;

            var ended = state.Status == RendererState.Ended && renderer.State.Status != RendererState.Ended;
            renderer.State = state with
            {
                Title = Label(state.Title, MaxTitleLength),
                PositionMs = Math.Max(0, state.PositionMs),
                DurationMs = Math.Max(0, state.DurationMs),
                Volume = double.IsFinite(state.Volume) ? Math.Clamp(state.Volume, 0, 100) : 0,
                AudioTracks = Tracks(state.AudioTracks),
                SubtitleTracks = Tracks(state.SubtitleTracks),
                AudioTrack = Label(state.AudioTrack, MaxIdLength),
                SubtitleTrack = Label(state.SubtitleTrack, MaxIdLength),
            };
            Broadcast(new PlaybackStateChanged(renderer.Id, renderer.State));
            if (ended) PlayNext(link, renderer);
        }
    }

    public CommandOutcome Send(string rendererId, RendererCommand command)
    {
        if (!IsValid(command)) return CommandOutcome.Invalid;

        lock (_lock)
        {
            if (Find(rendererId) is not var (target, renderer)) return CommandOutcome.NoRenderer;

            // The queue is here, so the player is only told what comes out of it.
            if (command.Command == "next")
            {
                return PlayNext(target, renderer) ? CommandOutcome.Sent : CommandOutcome.QueueEmpty;
            }

            target.Send(new CommandReceived(command));
            return CommandOutcome.Sent;
        }
    }

    public QueueOutcome Enqueue(string rendererId, PlayItem item, out QueueEntry? entry)
    {
        lock (_lock)
        {
            entry = null;
            if (Find(rendererId) is not var (_, renderer)) return QueueOutcome.NoRenderer;
            if (renderer.Queue.Count >= MaxQueueLength) return QueueOutcome.Full;

            entry = new QueueEntry(Guid.CreateVersion7().ToString(), item);
            renderer.Queue.Add(entry);
            QueueHasChanged(renderer);
            return QueueOutcome.Done;
        }
    }

    public QueueOutcome Dequeue(string rendererId, string entryId) =>
        Edit(rendererId, entryId, (queue, index) => queue.RemoveAt(index));

    /// <summary>Moves an entry to a place counted from 0, brought back into the queue if outside it.</summary>
    public QueueOutcome Move(string rendererId, string entryId, int position) =>
        Edit(rendererId, entryId, (queue, index) =>
        {
            var entry = queue[index];
            queue.RemoveAt(index);
            queue.Insert(Math.Clamp(position, 0, queue.Count), entry);
        });

    public QueueOutcome ClearQueue(string rendererId)
    {
        lock (_lock)
        {
            if (Find(rendererId) is not var (_, renderer)) return QueueOutcome.NoRenderer;

            renderer.Queue.Clear();
            QueueHasChanged(renderer);
            return QueueOutcome.Done;
        }
    }

    public void DisconnectDevice(string deviceId) => CloseWhere(link => link.DeviceId == deviceId);

    public void CloseAll()
    {
        lock (_lock) _closed = true;
        CloseWhere(_ => true);
    }

    private void CloseWhere(Func<IRemoteLink, bool> match)
    {
        IRemoteLink[] closing;
        lock (_lock) closing = [.. _links.Where(match)];
        foreach (var link in closing)
        {
            Disconnect(link);
            link.Close();
        }
    }

    private static bool IsValid(RendererCommand command) => command.Command switch
    {
        "play" or "pause" or "playPause" or "stop" => true,
        "seek" => command.PositionMs is >= 0,
        "seekBy" => command.OffsetMs is not null,
        "volume" => command.Volume is >= 0 and <= 100,
        "volumeBy" => command.Volume is >= -100 and <= 100,
        "navigate" => command.Key is not null && NavigationKeys.Contains(command.Key),
        "audioTrack" or "subtitleTrack" => command.TrackId is { Length: > 0 and <= MaxIdLength },
        "open" => command.Item is not null && IsValid(command.Item),
        "next" => true,
        _ => false,
    };

    /// <summary>Whether an item names one thing to play, and nothing a player should not open.</summary>
    public static bool IsValid(PlayItem item)
    {
        var named = (item.MovieId is null ? 0 : 1) + (item.Url is null ? 0 : 1) + (item.MediaId is null ? 0 : 1);
        if (named != 1) return false;
        if (item.MediaId is { } media) return media.Length is > 0 and <= MaxIdLength;
        // libmpv opens far more than web addresses, local files among them.
        return item.Url is not { } url
            || (url.Length <= MaxUrlLength
                && Uri.TryCreate(url, UriKind.Absolute, out var address)
                && address.Scheme == Uri.UriSchemeHttps);
    }

    private (IRemoteLink Link, Renderer Renderer)? Find(string rendererId)
    {
        foreach (var (link, renderer) in _renderers)
        {
            if (renderer.Id == rendererId) return (link, renderer);
        }
        return null;
    }

    private QueueOutcome Edit(string rendererId, string entryId, Action<List<QueueEntry>, int> change)
    {
        lock (_lock)
        {
            if (Find(rendererId) is not var (_, renderer)) return QueueOutcome.NoRenderer;
            var index = renderer.Queue.FindIndex(entry => entry.Id == entryId);
            if (index < 0) return QueueOutcome.NoEntry;

            change(renderer.Queue, index);
            QueueHasChanged(renderer);
            return QueueOutcome.Done;
        }
    }

    private bool PlayNext(IRemoteLink link, Renderer renderer)
    {
        if (renderer.Queue.Count == 0) return false;

        var next = renderer.Queue[0];
        renderer.Queue.RemoveAt(0);
        link.Send(new CommandReceived(new RendererCommand("open", Item: next.Item)));
        QueueHasChanged(renderer);
        return true;
    }

    private void QueueHasChanged(Renderer renderer) =>
        Broadcast(new QueueChanged(renderer.Id, [.. renderer.Queue]));

    private static IReadOnlyList<MediaTrack>? Tracks(IReadOnlyList<MediaTrack>? tracks) =>
        tracks is null
            ? null
            : [.. tracks.Where(track => track is { Id.Length: > 0 and <= MaxIdLength }).Take(MaxTracks)
                .Select(track => new MediaTrack(
                    track.Id, Label(track.Title, MaxTitleLength), Label(track.Language, MaxNameLength)))];

    private IReadOnlyList<RendererSnapshot> Snapshot() =>
        [.. _renderers.Values.OrderBy(r => r.Id, StringComparer.Ordinal)
            .Select(r => new RendererSnapshot(r.Id, r.Name, r.State, [.. r.Queue]))];

    private void Broadcast(RemoteMessage message)
    {
        foreach (var link in _links)
        {
            if (!_renderers.ContainsKey(link)) link.Send(message);
        }
    }

    public static string? Label(string? value, int maxLength)
    {
        var label = new string((value ?? "").Where(c => !char.IsControl(c)).ToArray()).Trim();
        if (label.Length == 0) return null;
        return label.Length <= maxLength ? label : label[..maxLength];
    }

    private sealed class Renderer(string id, string name)
    {
        public string Id { get; } = id;
        public string Name { get; } = name;
        public RendererState State { get; set; } = new(RendererState.Idle);
        public List<QueueEntry> Queue { get; } = [];
    }
}
