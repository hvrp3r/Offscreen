using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Http.Features;
using Microsoft.AspNetCore.Routing;
using Offscreen.Application.Remote;
using Offscreen.Application.Scanning;

namespace Offscreen.Api.Remote;

public static class RemoteEndpoints
{
    public static IEndpointRouteBuilder MapRemoteEndpoints(this IEndpointRouteBuilder endpoints)
    {
        endpoints.MapGet("/api/v1/events", async (HttpContext context, RemoteHub hub) =>
        {
            if (!context.WebSockets.IsWebSocketRequest)
            {
                await Problems.Create("webSocketRequired", "This endpoint is a WebSocket.",
                    StatusCodes.Status400BadRequest).ExecuteAsync(context);
                return;
            }

            using var socket = await context.WebSockets.AcceptWebSocketAsync();
            using var link = new SocketLink(socket, context.Caller().Device?.Id);
            if (hub.Connect(link))
            {
                await link.Run(hub, context.RequestAborted);
            }
        });

        MapRenderers(endpoints.MapGroup("/api/v1/renderers"));
        MapSharedMedia(endpoints.MapGroup("/api/v1/shared-media"));
        return endpoints;
    }

    private static void MapRenderers(RouteGroupBuilder renderers)
    {
        renderers.MapGet("/", (RemoteHub hub) => Results.Ok(hub.Renderers));

        renderers.MapPost("/{id}/commands",
            (string id, RendererCommand command, RemoteHub hub, ILibraryStore library, SharedMediaStore media) =>
            {
                if (command is { Command: "open", Item: { } item })
                {
                    if (!RemoteHub.IsValid(item)) return InvalidCommand();
                    if (Describe(item, library, media) is not { } described) return UnknownItem();
                    command = command with { Item = described };
                }

                return hub.Send(id, command) switch
                {
                    CommandOutcome.Sent => Results.Accepted(),
                    CommandOutcome.NoRenderer => NoRenderer(),
                    CommandOutcome.QueueEmpty => Problems.Create(
                        "queueEmpty", "Nothing comes next.", StatusCodes.Status409Conflict),
                    _ => InvalidCommand(),
                };
            });

        renderers.MapPost("/{id}/queue",
            (string id, PlayItem item, RemoteHub hub, ILibraryStore library, SharedMediaStore media) =>
            {
                if (!RemoteHub.IsValid(item)) return InvalidCommand();
                if (Describe(item, library, media) is not { } described) return UnknownItem();

                var outcome = hub.Enqueue(id, described, out var entry);
                return outcome == QueueOutcome.Done
                    ? Results.Created($"/api/v1/renderers/{id}/queue/{entry!.Id}", entry)
                    : Queued(outcome);
            });

        renderers.MapPost("/{id}/queue/{entryId}/move",
            (string id, string entryId, MoveRequest move, RemoteHub hub) =>
                move.Position is { } position ? Queued(hub.Move(id, entryId, position)) : InvalidCommand());

        renderers.MapDelete("/{id}/queue/{entryId}",
            (string id, string entryId, RemoteHub hub) => Queued(hub.Dequeue(id, entryId)));

        renderers.MapDelete("/{id}/queue", (string id, RemoteHub hub) => Queued(hub.ClearQueue(id)));
    }

    private static void MapSharedMedia(RouteGroupBuilder shared)
    {
        shared.MapPost("/", async (HttpContext context, SharedMediaStore store) =>
        {
            var name = Label(context.Request.Query["name"]);
            if (name is null || !IsMusic(name))
            {
                return Problems.Create("unsupportedMedia", "Only music can be sent.",
                    StatusCodes.Status415UnsupportedMediaType);
            }

            // Far more than the limit of the other requests.
            if (context.Features.Get<IHttpMaxRequestBodySizeFeature>() is { IsReadOnly: false } limit)
            {
                limit.MaxRequestBodySize = store.MaxSize;
            }

            try
            {
                if (context.Request.ContentLength > store.MaxSize) throw new SharedMediaTooLargeException();
                var media = await store.Add(name, context.Request.Body, context.RequestAborted);
                return Results.Created(
                    $"/api/v1/shared-media/{media.Id}",
                    new SharedMediaResponse(media.Id, media.Name, media.Size));
            }
            catch (SharedMediaTooLargeException)
            {
                return Problems.Create("tooLarge", "This file is too large.",
                    StatusCodes.Status413PayloadTooLarge);
            }
        });

        shared.MapMethods("/{id}", [HttpMethods.Get, HttpMethods.Head], (string id, SharedMediaStore store) =>
            store.Find(id) is { } media && File.Exists(media.Path)
                ? Results.File(
                    media.Path,
                    StreamEndpoints.ContentTypes[Path.GetExtension(media.Path)],
                    enableRangeProcessing: true)
                : Results.NotFound());
    }

    private static bool IsMusic(string name) =>
        StreamEndpoints.ContentTypes.TryGetValue(Path.GetExtension(name), out var type)
        && type.StartsWith("audio/", StringComparison.Ordinal);

    // The title a player and the remotes show comes from here, not from whoever asks.
    private static PlayItem? Describe(PlayItem item, ILibraryStore library, SharedMediaStore media)
    {
        if (item.MovieId is { } movieId)
        {
            return library.GetMovieDetail(movieId) is { } movie
                && (item.VersionId is null || movie.Versions.Any(version => version.Id == item.VersionId))
                    ? item with { Title = movie.Title }
                    : null;
        }

        if (item.MediaId is { } mediaId)
        {
            return media.Find(mediaId) is { } sent
                ? item with { VersionId = null, Title = Path.GetFileNameWithoutExtension(sent.Name) }
                : null;
        }

        var url = new Uri(item.Url!);
        var last = Uri.UnescapeDataString(url.Segments[^1].TrimEnd('/'));
        return item with { VersionId = null, Title = Label(item.Title) ?? Label(last) ?? url.Host };
    }

    private static string? Label(string? value) => RemoteHub.Label(value, RemoteHub.MaxTitleLength);

    private static IResult Queued(QueueOutcome outcome) => outcome switch
    {
        QueueOutcome.Done => Results.NoContent(),
        QueueOutcome.NoRenderer => NoRenderer(),
        QueueOutcome.NoEntry => Problems.Create(
            "noEntry", "This is no longer in the queue.", StatusCodes.Status404NotFound),
        _ => Problems.Create("queueFull", "The queue is full.", StatusCodes.Status409Conflict),
    };

    private static IResult NoRenderer() =>
        Problems.Create("noRenderer", "This player is not connected.", StatusCodes.Status404NotFound);

    private static IResult InvalidCommand() =>
        Problems.Create("invalidCommand", "This command is not valid.", StatusCodes.Status400BadRequest);

    private static IResult UnknownItem() =>
        Problems.Create("unknownItem", "There is nothing to play here.", StatusCodes.Status404NotFound);
}
