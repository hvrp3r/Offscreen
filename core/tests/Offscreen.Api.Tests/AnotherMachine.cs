using System.Net;
using System.Text;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Http.Features;
using Microsoft.AspNetCore.Mvc.Testing;
using Offscreen.Application.Pairing;

namespace Offscreen.Api.Tests;

internal static class AnotherMachine
{
    private const string Address = "192.168.1.20";

    public static Task<HttpContext> SendFromAnotherMachine(
        this WebApplicationFactory<Program> factory, string method, string path,
        string? body = null, string? token = null) =>
        factory.Send(Address, method, path, body, token);

    public static Task<HttpContext> Send(
        this WebApplicationFactory<Program> factory, string from, string method, string path,
        string? body = null, string? token = null, string host = "localhost", string? origin = null) =>
        factory.Server.SendAsync(
            c =>
            {
                c.Request.Method = method;
                c.Request.Path = path;
                c.Request.Host = new HostString(host);
                if (token is not null) c.Request.Headers.Authorization = $"Bearer {token}";
                if (origin is not null) c.Request.Headers.Origin = origin;
                if (body is not null)
                {
                    var content = Encoding.UTF8.GetBytes(body);
                    c.Request.ContentType = "application/json";
                    c.Request.ContentLength = content.Length;
                    c.Request.Body = new MemoryStream(content);
                    c.Features.Set<IHttpRequestBodyDetectionFeature>(new HasBody());
                }
                c.Connection.RemoteIpAddress = IPAddress.Parse(from);
            },
            TestContext.Current.CancellationToken);

    public static string PairedToken(this WebApplicationFactory<Program> factory) =>
        ((DeviceRegistry)factory.Services.GetService(typeof(DeviceRegistry))!).Add("Phone", "android").Token;

    private sealed class HasBody : IHttpRequestBodyDetectionFeature
    {
        public bool CanHaveBody => true;
    }
}
