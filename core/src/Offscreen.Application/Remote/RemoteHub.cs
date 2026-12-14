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
}

/// <summary>The players that can be driven, and the clients that watch them.</summary>
public sealed class RemoteHub
{
    public const int MaxLinks = 32;
    private const int MaxNameLength = 64;
    private const int MaxTitleLength = 300;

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

            renderer.State = state with
            {
                Title = Label(state.Title, MaxTitleLength),
                PositionMs = Math.Max(0, state.PositionMs),
                DurationMs = Math.Max(0, state.DurationMs),
                Volume = double.IsFinite(state.Volume) ? Math.Clamp(state.Volume, 0, 100) : 0,
            };
            Broadcast(new PlaybackStateChanged(renderer.Id, renderer.State));
        }
    }

    public CommandOutcome Send(string rendererId, RendererCommand command)
    {
        if (!IsValid(command)) return CommandOutcome.Invalid;

        lock (_lock)
        {
            var target = _renderers.FirstOrDefault(pair => pair.Value.Id == rendererId).Key;
            if (target is null) return CommandOutcome.NoRenderer;

            target.Send(new CommandReceived(command));
            return CommandOutcome.Sent;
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
        _ => false,
    };

    private IReadOnlyList<RendererSnapshot> Snapshot() =>
        [.. _renderers.Values.OrderBy(r => r.Id, StringComparer.Ordinal)
            .Select(r => new RendererSnapshot(r.Id, r.Name, r.State))];

    private void Broadcast(RemoteMessage message)
    {
        foreach (var link in _links)
        {
            if (!_renderers.ContainsKey(link)) link.Send(message);
        }
    }

    private static string? Label(string? value, int maxLength)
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
    }
}
