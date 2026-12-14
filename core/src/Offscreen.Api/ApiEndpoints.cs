using System.Reflection;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Routing;
using Offscreen.Api.Admin;
using Offscreen.Api.Remote;
using Offscreen.Application.Pairing;

namespace Offscreen.Api;

public static class ApiEndpoints
{
    public static readonly string Version =
        typeof(ApiEndpoints).Assembly.GetCustomAttribute<AssemblyInformationalVersionAttribute>()?.InformationalVersion
        ?? "unknown";

    public static IEndpointRouteBuilder MapOffscreenApi(this IEndpointRouteBuilder endpoints)
    {
        var v1 = endpoints.MapGroup("/api/v1");
        v1.MapGet("/health", (HttpContext context, ServerInfo server) =>
            {
                var caller = context.Caller();
                return new HealthResponse("ok", Version, caller.Local, caller.Authorized, server.Id, server.Name);
            })
            .Allow(Access.Anyone);
        endpoints.MapSourceEndpoints();
        endpoints.MapLibraryEndpoints();
        endpoints.MapCatalogEndpoints();
        endpoints.MapStreamEndpoints();
        endpoints.MapContentEndpoints();
        endpoints.MapPairingEndpoints();
        endpoints.MapRemoteEndpoints();
        endpoints.MapAdminEndpoints();
        return endpoints;
    }
}
