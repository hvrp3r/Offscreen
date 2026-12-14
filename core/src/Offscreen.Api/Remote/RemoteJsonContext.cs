using System.Text.Json;
using System.Text.Json.Serialization;
using Offscreen.Application.Remote;

namespace Offscreen.Api.Remote;

internal sealed record OutgoingMessage<T>(string Type, string Id, T Payload);

internal sealed record IncomingMessage(string? Type, JsonElement Payload);

internal sealed record RegisterRequest(string? Name);

public sealed record MoveRequest(int? Position);

public sealed record SharedMediaResponse(string Id, string Name, long Size);

[JsonSourceGenerationOptions(JsonSerializerDefaults.Web,
    DefaultIgnoreCondition = JsonIgnoreCondition.WhenWritingNull)]
[JsonSerializable(typeof(IncomingMessage))]
[JsonSerializable(typeof(RegisterRequest))]
[JsonSerializable(typeof(RendererState))]
[JsonSerializable(typeof(RendererCommand))]
[JsonSerializable(typeof(IReadOnlyList<RendererSnapshot>))]
[JsonSerializable(typeof(OutgoingMessage<RenderersChanged>))]
[JsonSerializable(typeof(OutgoingMessage<RendererRegistered>))]
[JsonSerializable(typeof(OutgoingMessage<PlaybackStateChanged>))]
[JsonSerializable(typeof(OutgoingMessage<RendererCommand>))]
[JsonSerializable(typeof(OutgoingMessage<QueueChanged>))]
[JsonSerializable(typeof(PlayItem))]
[JsonSerializable(typeof(QueueEntry))]
[JsonSerializable(typeof(IReadOnlyList<QueueEntry>))]
[JsonSerializable(typeof(MoveRequest))]
[JsonSerializable(typeof(SharedMediaResponse))]
internal sealed partial class RemoteJsonContext : JsonSerializerContext;
