using System.Net;
using System.Net.Sockets;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Hosting.Server;
using Microsoft.AspNetCore.Hosting.Server.Features;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.Extensions.DependencyInjection;
using Offscreen.Host;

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
    [InlineData(null, "localhost")]
    [InlineData("loopback", "localhost")]
    [InlineData("Network", "[::]")]
    public void Listen_ChoosesTheInterfaces(string? mode, string host)
    {
        var port = FreePort();
        using var factory = new WebApplicationFactory<Program>().WithWebHostBuilder(builder =>
        {
            builder.UseSetting("DataDir", _data);
            builder.UseSetting("Server:Port", $"{port}");
            if (mode is not null) builder.UseSetting("Server:Listen", mode);
        });
        factory.UseKestrel();
        factory.StartServer();

        var addresses = factory.Services.GetRequiredService<IServer>()
            .Features.Get<IServerAddressesFeature>()!.Addresses;

        Assert.Equal($"http://{host}:{port}", Assert.Single(addresses));
    }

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
