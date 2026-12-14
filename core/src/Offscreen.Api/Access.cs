using System.Net;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.DependencyInjection;
using Offscreen.Application.Pairing;
using Offscreen.Domain;

namespace Offscreen.Api;

/// <summary>Who may call an endpoint. An endpoint that does not say is for this machine and paired devices.</summary>
public enum Access
{
    Paired,
    Anyone,
    ThisMachine,
}

internal sealed record AccessMetadata(Access Access);

/// <param name="Local">Trusted as this machine, without a token.</param>
/// <param name="Device">The paired device whose token the request carries.</param>
internal sealed record Caller(bool Local, Device? Device)
{
    public bool Authorized => Local || Device is not null;
}

public static class AccessControl
{
    private const string Bearer = "Bearer ";

    public static TBuilder Allow<TBuilder>(this TBuilder builder, Access access)
        where TBuilder : IEndpointConventionBuilder =>
        builder.WithMetadata(new AccessMetadata(access));

    public static IApplicationBuilder UseOffscreenAccess(this IApplicationBuilder app) =>
        app.Use(async (context, next) =>
        {
            // Browsers name the page a request comes from. Another site must not act through them.
            if (IsFromAnotherSite(context.Request))
            {
                await Forbidden().ExecuteAsync(context);
                return;
            }

            var access = context.GetEndpoint()?.Metadata.GetMetadata<AccessMetadata>()?.Access ?? Access.Paired;
            var local = IsThisMachine(context);
            var device = local || Token(context.Request) is not { } token
                ? null
                : context.RequestServices.GetRequiredService<DeviceRegistry>().Authenticate(token);
            var caller = new Caller(local, device);
            context.Features.Set(caller);

            if (access == Access.Anyone || local || (access == Access.Paired && device is not null))
            {
                await next(context);
                return;
            }

            await (device is null ? Unpaired() : Forbidden()).ExecuteAsync(context);
        });

    internal static Caller Caller(this HttpContext context) => context.Features.Get<Caller>()!;

    private static bool IsThisMachine(HttpContext context) =>
        (context.Connection.RemoteIpAddress is not { } address || IPAddress.IsLoopback(address))
        && IsDirectName(context.Request.Host.Host);

    // A web page can make its own domain name resolve to this machine, so only addresses and localhost count.
    private static bool IsDirectName(string host) =>
        host.Length == 0
        || host.Equals("localhost", StringComparison.OrdinalIgnoreCase)
        || IPAddress.TryParse(host.Trim('[', ']'), out _);

    private static bool IsFromAnotherSite(HttpRequest request) =>
        request.Headers.Origin is { Count: > 0 } origin
        && !string.Equals(origin, $"{request.Scheme}://{request.Host}", StringComparison.OrdinalIgnoreCase);

    private static string? Token(HttpRequest request) =>
        request.Headers.Authorization.ToString() is var header && header.StartsWith(Bearer, StringComparison.OrdinalIgnoreCase)
            ? header[Bearer.Length..].Trim()
            : null;

    private static IResult Unpaired() =>
        Problems.Create("unpaired", "Pair this device first.", StatusCodes.Status401Unauthorized);

    private static IResult Forbidden() =>
        Problems.Create("forbidden", "This is only available on the machine of the server.", StatusCodes.Status403Forbidden);
}
