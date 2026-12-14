using System.Net;
using System.Net.Sockets;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Hosting.Server;
using Microsoft.AspNetCore.Hosting.Server.Features;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.Extensions.DependencyInjection;
using Offscreen.Application.Pairing;
using Offscreen.Host;
using Offscreen.Infrastructure.Security;

namespace Offscreen.Api.Tests;

public sealed class ServerOptionsTests : IDisposable
{
    private readonly string _data = Directory.CreateTempSubdirectory("offscreen-server-").FullName;

    public void Dispose()
    {
        Microsoft.Data.Sqlite.SqliteConnection.ClearAllPools();
        Directory.Delete(_data, recursive: true);
    }

    [Theory]
    [InlineData(null)]
    [InlineData("loopback")]
    public void Listen_ByDefault_IsPlainHttpOnThisMachine(string? mode)
    {
        var port = FreePort();
        using var factory = Start(mode, port, FreePort());

        Assert.Equal($"http://localhost:{port}", Assert.Single(Addresses(factory)));
    }

    [Fact]
    public async Task Listen_OnTheNetwork_AddsHttpsWithThePinnedCertificate()
    {
        var port = FreePort();
        var securePort = FreePort();
        using var factory = Start("Network", port, securePort);
        string? presented = null;
        using var handler = new HttpClientHandler
        {
            ServerCertificateCustomValidationCallback = (_, certificate, _, _) =>
            {
                presented = ServerCertificate.Fingerprint(certificate!);
                return true;
            },
        };
        using var client = new HttpClient(handler);

        var health = await client.GetStringAsync(
            new Uri($"https://127.0.0.1:{securePort}/api/v1/health"), TestContext.Current.CancellationToken);

        Assert.Equal([$"http://localhost:{port}", $"https://[::]:{securePort}"], Addresses(factory).Order());
        Assert.Contains("\"status\":\"ok\"", health, StringComparison.Ordinal);
        Assert.Equal(factory.Services.GetRequiredService<ServerInfo>().Fingerprint, presented);
    }

    [Fact]
    public void Certificate_IsKeptAcrossStarts()
    {
        using var first = Start("Network", FreePort(), FreePort());
        var fingerprint = first.Services.GetRequiredService<ServerInfo>().Fingerprint;
        var id = first.Services.GetRequiredService<ServerInfo>().Id;
        first.Dispose();

        using var second = Start("Network", FreePort(), FreePort());

        Assert.Equal(fingerprint, second.Services.GetRequiredService<ServerInfo>().Fingerprint);
        Assert.Equal(id, second.Services.GetRequiredService<ServerInfo>().Id);
    }

    private WebApplicationFactory<Program> Start(string? mode, int port, int securePort)
    {
        var factory = new WebApplicationFactory<Program>().WithWebHostBuilder(builder =>
        {
            builder.UseSetting("DataDir", _data);
            builder.UseSetting("Server:Port", $"{port}");
            builder.UseSetting("Server:SecurePort", $"{securePort}");
            builder.UseSetting("Server:Discovery", "false");
            if (mode is not null) builder.UseSetting("Server:Listen", mode);
        });
        factory.UseKestrel();
        factory.StartServer();
        return factory;
    }

    private static ICollection<string> Addresses(WebApplicationFactory<Program> factory) =>
        factory.Services.GetRequiredService<IServer>().Features.Get<IServerAddressesFeature>()!.Addresses;

    [Fact]
    public async Task InputWatcher_StopsWhenTheInputCloses()
    {
        var stopped = false;

        await InputWatcher.StopWhenClosed(new MemoryStream(), () => stopped = true);

        Assert.True(stopped);
    }

    private static int FreePort()
    {
        using var listener = new TcpListener(IPAddress.Loopback, 0);
        listener.Start();
        return ((IPEndPoint)listener.LocalEndpoint).Port;
    }
}
