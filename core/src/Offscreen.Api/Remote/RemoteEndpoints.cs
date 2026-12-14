using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Routing;
using Offscreen.Application.Remote;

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

        var renderers = endpoints.MapGroup("/api/v1/renderers");

        renderers.MapGet("/", (RemoteHub hub) => Results.Ok(hub.Renderers));

        renderers.MapPost("/{id}/commands", (string id, RendererCommand command, RemoteHub hub) =>
            hub.Send(id, command) switch
            {
                CommandOutcome.Sent => Results.Accepted(),
                CommandOutcome.NoRenderer => Problems.Create(
                    "noRenderer", "This player is not connected.", StatusCodes.Status404NotFound),
                _ => Problems.Create(
                    "invalidCommand", "This command is not valid.", StatusCodes.Status400BadRequest),
            });

        return endpoints;
    }
}
