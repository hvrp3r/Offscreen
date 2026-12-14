using System.Net.WebSockets;
using System.Text.Json;
using System.Text.Json.Serialization.Metadata;
using System.Threading.Channels;
using Offscreen.Application.Remote;

namespace Offscreen.Api.Remote;

/// <summary>A client connected by WebSocket.</summary>
internal sealed class SocketLink(WebSocket socket, string? deviceId) : IRemoteLink, IDisposable
{
    private const int MaxMessageSize = 64 * 1024;
    private static readonly TimeSpan CloseTimeout = TimeSpan.FromSeconds(2);

    // A client that cannot keep up is dropped rather than buffered without end.
    private readonly Channel<byte[]> _outgoing = Channel.CreateBounded<byte[]>(
        new BoundedChannelOptions(128) { FullMode = BoundedChannelFullMode.Wait });
    private readonly CancellationTokenSource _closed = new();

    public string? DeviceId => deviceId;

    public void Send(RemoteMessage message)
    {
        var bytes = message switch
        {
            RenderersChanged m => Envelope("renderers", m, RemoteJsonContext.Default.OutgoingMessageRenderersChanged),
            RendererRegistered m => Envelope("renderer.registered", m,
                RemoteJsonContext.Default.OutgoingMessageRendererRegistered),
            PlaybackStateChanged m => Envelope("playback.state", m,
                RemoteJsonContext.Default.OutgoingMessagePlaybackStateChanged),
            QueueChanged m => Envelope("queue.changed", m, RemoteJsonContext.Default.OutgoingMessageQueueChanged),
            CommandReceived m => Envelope("command", m.Command,
                RemoteJsonContext.Default.OutgoingMessageRendererCommand),
            _ => throw new ArgumentOutOfRangeException(nameof(message)),
        };
        if (!_outgoing.Writer.TryWrite(bytes)) Close();
    }

    public void Close() => _outgoing.Writer.TryComplete();

    /// <summary>Exchanges messages until either side closes.</summary>
    public async Task Run(RemoteHub hub, CancellationToken aborted)
    {
        var sending = SendAll(aborted);
        try
        {
            using var stop = CancellationTokenSource.CreateLinkedTokenSource(aborted, _closed.Token);
            await ReceiveAll(hub, stop.Token);
        }
        catch (Exception exception) when (exception is WebSocketException or OperationCanceledException)
        {
            // The client left without closing, or this side closes.
        }
        finally
        {
            hub.Disconnect(this);
            Close();
            await sending;
        }
    }

    private async Task SendAll(CancellationToken aborted)
    {
        try
        {
            await foreach (var message in _outgoing.Reader.ReadAllAsync(aborted))
            {
                await socket.SendAsync(message, WebSocketMessageType.Text, true, aborted);
            }

            using var timeout = CancellationTokenSource.CreateLinkedTokenSource(aborted);
            timeout.CancelAfter(CloseTimeout);
            if (socket.State is WebSocketState.Open or WebSocketState.CloseReceived)
            {
                await socket.CloseOutputAsync(WebSocketCloseStatus.NormalClosure, null, timeout.Token);
            }
        }
        catch (Exception exception) when (exception is WebSocketException or OperationCanceledException)
        {
            // Nobody left to tell.
        }
        finally
        {
            await _closed.CancelAsync();
        }
    }

    private async Task ReceiveAll(RemoteHub hub, CancellationToken stop)
    {
        var buffer = new byte[MaxMessageSize];
        var length = 0;
        while (socket.State == WebSocketState.Open)
        {
            var result = await socket.ReceiveAsync(buffer.AsMemory(length), stop);
            if (result.MessageType == WebSocketMessageType.Close) return;

            length += result.Count;
            if (result.EndOfMessage)
            {
                Handle(hub, buffer.AsSpan(0, length));
                length = 0;
            }
            else if (length == buffer.Length)
            {
                return;
            }
        }
    }

    // A message that means nothing here comes from another version: it is ignored.
    private void Handle(RemoteHub hub, ReadOnlySpan<byte> message)
    {
        try
        {
            var incoming = JsonSerializer.Deserialize(message, RemoteJsonContext.Default.IncomingMessage);
            if (incoming?.Payload.ValueKind != JsonValueKind.Object) return;

            switch (incoming.Type)
            {
                case "renderer.register":
                    hub.Register(this, incoming.Payload.Deserialize(RemoteJsonContext.Default.RegisterRequest)?.Name);
                    break;
                case "renderer.state":
                    if (incoming.Payload.Deserialize(RemoteJsonContext.Default.RendererState) is { Status: not null } state)
                    {
                        hub.Update(this, state);
                    }
                    break;
            }
        }
        catch (JsonException)
        {
        }
    }

    private static byte[] Envelope<T>(string type, T payload, JsonTypeInfo<OutgoingMessage<T>> typeInfo) =>
        JsonSerializer.SerializeToUtf8Bytes(
            new OutgoingMessage<T>(type, Guid.CreateVersion7().ToString(), payload), typeInfo);

    public void Dispose() => _closed.Dispose();
}
