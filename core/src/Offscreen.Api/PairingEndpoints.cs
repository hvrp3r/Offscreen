using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Routing;
using Offscreen.Application.Pairing;

namespace Offscreen.Api;

public static class PairingEndpoints
{
    private const int MaxNameLength = 64;

    public static IEndpointRouteBuilder MapPairingEndpoints(this IEndpointRouteBuilder endpoints)
    {
        var pairing = endpoints.MapGroup("/api/v1/pairing");

        pairing.MapPost("/", (PairRequest request, PairingCodes codes, DeviceRegistry devices) =>
        {
            var name = Label(request.Name);
            var platform = Label(request.Platform);
            if (request.Code is null || name is null || platform is null)
            {
                return Problems.Create("invalidRequest", "A code, a name and a platform are required.",
                    StatusCodes.Status400BadRequest);
            }

            switch (codes.Redeem(request.Code))
            {
                case Redemption.Wrong:
                    return Problems.Create("wrongCode", "The code is wrong.", StatusCodes.Status403Forbidden);
                case Redemption.Closed:
                    return Problems.Create("noCode", "No code can be used: ask for a new one on the server.",
                        StatusCodes.Status409Conflict);
            }

            var paired = devices.Add(name, platform);
            return Results.Created($"/api/v1/devices/{paired.Device.Id}",
                new PairResponse(paired.Device.Id, paired.Token));
        }).Allow(Access.Anyone);

        pairing.MapGet("/", (PairingInvitations invitations) => invitations.Status())
            .Allow(Access.ThisMachine);

        pairing.MapPost("/code", (ServerInfo server, PairingCodes codes, PairingInvitations invitations) =>
        {
            if (!server.Shared)
            {
                return Problems.Create("notShared", "This server does not listen on the network.",
                    StatusCodes.Status409Conflict);
            }

            codes.Create();
            return Results.Ok(invitations.Status());
        }).Allow(Access.ThisMachine);

        pairing.MapDelete("/code", (PairingCodes codes) =>
        {
            codes.Cancel();
            return Results.NoContent();
        }).Allow(Access.ThisMachine);

        var paired = endpoints.MapGroup("/api/v1/devices");

        paired.MapGet("/", (DeviceRegistry devices) =>
                devices.GetAll().Select(d => new DeviceResponse(d.Id, d.Name, d.Platform, d.PairedAt, d.LastSeenAt)))
            .Allow(Access.ThisMachine);

        paired.MapDelete("/{id}", (string id, DeviceRegistry devices) =>
                devices.Remove(id) ? Results.NoContent() : Results.NotFound())
            .Allow(Access.ThisMachine);

        return endpoints;
    }

    private static string? Label(string? value)
    {
        var label = new string((value ?? "").Where(c => !char.IsControl(c)).ToArray()).Trim();
        return label.Length is > 0 and <= MaxNameLength ? label : null;
    }
}

public sealed record PairRequest(string? Code, string? Name, string? Platform)
{
    public override string ToString() => $"pairing of '{Name}' ({Platform})";
}

public sealed record PairResponse(string DeviceId, string Token)
{
    public override string ToString() => $"device {DeviceId}";
}

public sealed record DeviceResponse(string Id, string Name, string Platform, DateTime PairedAt, DateTime? LastSeenAt);
