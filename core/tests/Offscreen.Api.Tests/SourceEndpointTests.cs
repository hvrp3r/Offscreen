using System.Net;
using System.Net.Http.Json;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;

namespace Offscreen.Api.Tests;

public sealed class SourceEndpointTests : IClassFixture<WebApplicationFactory<Program>>, IDisposable
{
    private readonly string _directory = Directory.CreateTempSubdirectory("offscreen-api-").FullName;
    private readonly WebApplicationFactory<Program> _factory;

    public SourceEndpointTests(WebApplicationFactory<Program> factory) =>
        _factory = factory.WithWebHostBuilder(builder => builder.UseSetting("DataDir", _directory));

    public void Dispose()
    {
        _factory.Dispose();
        Microsoft.Data.Sqlite.SqliteConnection.ClearAllPools();
        Directory.Delete(_directory, recursive: true);
    }

    [Theory]
    [InlineData("ftp", "ftp://nas/media", HttpStatusCode.BadRequest)]
    [InlineData("smb", "smb://user:password@nas/media", HttpStatusCode.BadRequest)]
    [InlineData("smb", "smb://127.0.0.1:1/media", HttpStatusCode.ServiceUnavailable)]
    [InlineData("local", "/does/not/exist", HttpStatusCode.UnprocessableEntity)]
    public async Task AddSource_RejectsUnusableSource(string kind, string uri, HttpStatusCode expected)
    {
        using var client = _factory.CreateClient();
        var cancellation = TestContext.Current.CancellationToken;

        using var response = await client.PostAsJsonAsync(
            "/api/v1/sources", new AddSourceRequest("nas", kind, uri), cancellation);

        Assert.Equal(expected, response.StatusCode);
        Assert.Empty((await client.GetFromJsonAsync<SourceResponse[]>("/api/v1/sources", cancellation))!);
    }

    [Fact]
    public async Task AddSource_Twice_Conflicts()
    {
        using var client = _factory.CreateClient();
        var cancellation = TestContext.Current.CancellationToken;
        var request = new AddSourceRequest("films", "local", _directory);

        using var first = await client.PostAsJsonAsync("/api/v1/sources", request, cancellation);
        using var second = await client.PostAsJsonAsync("/api/v1/sources", request, cancellation);

        Assert.Equal(HttpStatusCode.Created, first.StatusCode);
        Assert.Equal(HttpStatusCode.Conflict, second.StatusCode);
    }
}
