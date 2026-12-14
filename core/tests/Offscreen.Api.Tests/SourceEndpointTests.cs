using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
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

    [Theory]
    [InlineData("ftp", "ftp://nas/media", HttpStatusCode.BadRequest, "unsupported")]
    [InlineData("smb", "nas", HttpStatusCode.BadRequest, "invalidUri")]
    [InlineData("smb", "smb://127.0.0.1:1/media", HttpStatusCode.ServiceUnavailable, "unreachable")]
    [InlineData("local", "/does/not/exist", HttpStatusCode.UnprocessableEntity, "notFound")]
    public async Task TestSource_ReportsWhyItFails(string kind, string uri, HttpStatusCode status, string error)
    {
        using var client = _factory.CreateClient();
        var cancellation = TestContext.Current.CancellationToken;

        using var response = await client.PostAsJsonAsync(
            "/api/v1/sources/test", new TestSourceRequest(kind, uri), cancellation);

        Assert.Equal(status, response.StatusCode);
        Assert.Equal(error, await ErrorCode(response));
    }

    [Fact]
    public async Task TestSource_AcceptsAUsableSourceWithoutSavingIt()
    {
        using var client = _factory.CreateClient();
        var cancellation = TestContext.Current.CancellationToken;

        using var response = await client.PostAsJsonAsync(
            "/api/v1/sources/test", new TestSourceRequest("local", _directory), cancellation);

        Assert.Equal(HttpStatusCode.NoContent, response.StatusCode);
        Assert.Empty((await client.GetFromJsonAsync<SourceResponse[]>("/api/v1/sources", cancellation))!);
    }

    [Theory]
    [InlineData("nas/media", HttpStatusCode.BadRequest, "invalidUri")]
    [InlineData("user:password@nas", HttpStatusCode.BadRequest, "invalidUri")]
    [InlineData("", HttpStatusCode.BadRequest, "invalidUri")]
    [InlineData("127.0.0.1:1", HttpStatusCode.ServiceUnavailable, "unreachable")]
    public async Task ListShares_ReportsWhyItFails(string host, HttpStatusCode status, string error)
    {
        using var client = _factory.CreateClient();
        var cancellation = TestContext.Current.CancellationToken;

        using var response = await client.PostAsJsonAsync(
            "/api/v1/sources/shares", new ListSharesRequest(host), cancellation);

        Assert.Equal(status, response.StatusCode);
        Assert.Equal(error, await ErrorCode(response));
    }

    [Theory]
    [InlineData("POST", "/api/v1/sources/test", """{"kind":"local","uri":"/"}""")]
    [InlineData("POST", "/api/v1/sources/shares", """{"host":"nas"}""")]
    [InlineData("GET", "/api/v1/sources", null)]
    [InlineData("POST", "/api/v1/sources", """{"name":"films","kind":"local","uri":"/"}""")]
    [InlineData("DELETE", "/api/v1/sources/1", null)]
    [InlineData("POST", "/api/v1/sources/1/scan", null)]
    public async Task Sources_FromAnUnpairedMachine_AreRefused(string method, string path, string? body)
    {
        using var client = _factory.CreateClient();
        var cancellation = TestContext.Current.CancellationToken;
        using var added = await client.PostAsJsonAsync(
            "/api/v1/sources", new AddSourceRequest("kept", "local", _directory), cancellation);

        var context = await _factory.SendFromAnotherMachine(method, path, body);

        Assert.Equal(401, context.Response.StatusCode);
        var source = Assert.Single(
            (await client.GetFromJsonAsync<SourceResponse[]>("/api/v1/sources", cancellation))!);
        Assert.Equal("kept", source.Name);
    }

    [Fact]
    public async Task Sources_FromAPairedDevice_CanBeManaged()
    {
        using var client = _factory.CreateClient();
        var token = _factory.PairedToken();
        var body = JsonSerializer.Serialize(new AddSourceRequest("films", "local", _directory), JsonSerializerOptions.Web);

        var added = await _factory.SendFromAnotherMachine("POST", "/api/v1/sources", body, token);
        var listed = await _factory.SendFromAnotherMachine("GET", "/api/v1/sources", token: token);
        var scanned = await _factory.SendFromAnotherMachine("POST", "/api/v1/sources/1/scan", token: token);
        var removed = await _factory.SendFromAnotherMachine("DELETE", "/api/v1/sources/1", token: token);

        Assert.Equal(201, added.Response.StatusCode);
        Assert.Equal(200, listed.Response.StatusCode);
        Assert.Equal(200, scanned.Response.StatusCode);
        Assert.Equal(204, removed.Response.StatusCode);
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
        Assert.Equal("duplicate", await ErrorCode(second));
    }

    private static async Task<string?> ErrorCode(HttpResponseMessage response)
    {
        var problem = await response.Content.ReadFromJsonAsync<JsonElement>(TestContext.Current.CancellationToken);
        return problem.GetProperty("error").GetString();
    }
}
