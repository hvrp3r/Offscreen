using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.AspNetCore.TestHost;
using Microsoft.Extensions.DependencyInjection;

namespace Offscreen.Api.Tests;

/// <summary>A core shared on the network, with its own data and clock.</summary>
public abstract class SharedCoreTest : IDisposable
{
    private protected readonly string Data = Directory.CreateTempSubdirectory("offscreen-pairing-").FullName;
    private protected readonly ManualTime Time = new();
    private readonly WebApplicationFactory<Program> _root = new();
    private WebApplicationFactory<Program>? _factory;

    private protected WebApplicationFactory<Program> Factory => _factory ??= Create("Network");

    private protected WebApplicationFactory<Program> Create(string listen, bool webAdmin = true) =>
        _root.WithWebHostBuilder(builder =>
        {
            builder.UseSetting("DataDir", Data);
            builder.UseSetting("Server:Listen", listen);
            builder.UseSetting("Server:Discovery", "false");
            builder.UseSetting("Server:Name", "Living room");
            builder.UseSetting("Server:WebAdmin", $"{webAdmin}");
            builder.ConfigureTestServices(services => services.AddSingleton<TimeProvider>(Time));
        });

    public void Dispose()
    {
        GC.SuppressFinalize(this);
        _factory?.Dispose();
        _root.Dispose();
        Microsoft.Data.Sqlite.SqliteConnection.ClearAllPools();
        Directory.Delete(Data, recursive: true);
    }
}
