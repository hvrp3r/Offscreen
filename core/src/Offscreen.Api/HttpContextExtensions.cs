using System.Net;
using Microsoft.AspNetCore.Http;

namespace Offscreen.Api;

internal static class HttpContextExtensions
{
    public static bool IsRemote(this HttpContext context) =>
        context.Connection.RemoteIpAddress is { } address && !IPAddress.IsLoopback(address);
}
