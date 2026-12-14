using System.IO.Compression;
using System.Text.Json;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;

namespace Offscreen.Api.Tests;

// The core with real packages, whose module answers from memory.
public sealed class BundledExtensionTests : IDisposable
{
    private const string Id = "org.example.test";

    private static readonly string[] Types = ["source"];
    private static readonly string[] Permissions = ["network"];
    private static readonly string[] Hosts = ["example.org"];

    private readonly string _data = Directory.CreateTempSubdirectory("offscreen-data-").FullName;
    private readonly string _packages = Directory.CreateTempSubdirectory("offscreen-packages-").FullName;
    private readonly WebApplicationFactory<Program> _root = new();
    private WebApplicationFactory<Program>? _factory;

    private static CancellationToken Cancellation => TestContext.Current.CancellationToken;

    public void Dispose()
    {
        _factory?.Dispose();
        _root.Dispose();
        Microsoft.Data.Sqlite.SqliteConnection.ClearAllPools();
        Directory.Delete(_data, recursive: true);
        Directory.Delete(_packages, recursive: true);
    }

    [Fact]
    public async Task APackageBesideTheCore_IsOfferedAsAContentSource()
    {
        Package("films.offx");
        await File.WriteAllTextAsync(Path.Combine(_packages, "broken.offx"), "not a zip", Cancellation);
        using var client = Start(granted: true);

        var sources = await client.GetStringAsync("/api/v1/content", Cancellation);
        var collections = await client.GetStringAsync($"/api/v1/content/{Id}/collections", Cancellation);

        Assert.Equal($$"""[{"id":"{{Id}}","name":"Test"}]""", sources);
        using var body = JsonDocument.Parse(collections);
        Assert.Equal("all", Assert.Single(body.RootElement.EnumerateArray()).GetProperty("id").GetString());
    }

    [Fact]
    public async Task APackageWithoutItsPermission_IsLeftOut()
    {
        Package("films.offx");
        using var client = Start(granted: false);

        Assert.Equal("[]", await client.GetStringAsync("/api/v1/content", Cancellation));
    }

    private HttpClient Start(bool granted)
    {
        _factory = _root.WithWebHostBuilder(builder =>
        {
            builder.UseSetting("DataDir", _data);
            builder.UseSetting("Extensions:Directory", _packages);
            if (granted)
            {
                builder.UseSetting($"Extensions:Grants:{Id}:0", "network");
            }
        });
        return _factory.CreateClient();
    }

    private void Package(string name)
    {
        var manifest = JsonSerializer.Serialize(new Dictionary<string, object>
        {
            ["id"] = Id,
            ["name"] = "Test",
            ["version"] = "1.0.0",
            ["apiVersion"] = "^1.0",
            ["author"] = "Tests",
            ["description"] = "A test extension.",
            ["types"] = Types,
            ["permissions"] = Permissions,
            ["hosts"] = Hosts,
        });

        using var zip = ZipFile.Open(Path.Combine(_packages, name), ZipArchiveMode.Create);
        using (var writer = new StreamWriter(zip.CreateEntry("manifest.json").Open()))
        {
            writer.Write(manifest);
        }

        zip.CreateEntryFromFile(
            Path.Combine(AppContext.BaseDirectory, "Fixtures", "network_source.wasm"), "plugin.wasm");
    }
}
