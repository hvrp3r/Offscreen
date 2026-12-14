using Microsoft.AspNetCore.Http.Json;
using Microsoft.Extensions.DependencyInjection;
using Offscreen.Api.Admin;
using Offscreen.Application.Pairing;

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
        services.Configure<JsonOptions>(options =>
            options.SerializerOptions.TypeInfoResolverChain.Insert(0, ApiJsonContext.Default));
        return services;
    }
}
