using Microsoft.AspNetCore.Http.Json;
using Microsoft.Extensions.DependencyInjection;
using Offscreen.Api.Admin;
using Offscreen.Api.Remote;
using Offscreen.Application.Pairing;
using Offscreen.Application.Remote;

namespace Offscreen.Api;

public static class ApiServiceCollectionExtensions
{
    public static IServiceCollection AddOffscreenApi(this IServiceCollection services)
    {
        services.AddProblemDetails();
        services.AddSingleton(TimeProvider.System);
        services.AddSingleton<PairingCodes>();
        services.AddSingleton<DeviceRegistry>();
        services.AddSingleton<AdminAccess>();
        services.AddSingleton<PairingInvitations>();
        services.AddSingleton<AdminPage>();
        services.AddSingleton(provider =>
        {
            var hub = new RemoteHub();
            // A revoked device must not keep watching on a connection it already holds.
            provider.GetRequiredService<DeviceRegistry>().Removed += hub.DisconnectDevice;
            return hub;
        });
        services.Configure<JsonOptions>(options =>
        {
            options.SerializerOptions.TypeInfoResolverChain.Insert(0, ApiJsonContext.Default);
            options.SerializerOptions.TypeInfoResolverChain.Insert(1, RemoteJsonContext.Default);
        });
        return services;
    }
}
