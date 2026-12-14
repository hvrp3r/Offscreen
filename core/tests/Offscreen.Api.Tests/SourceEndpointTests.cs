using System.Net;
using System.Net.Http.Json;
using System.Text;
using System.Text.Json;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Http.Features;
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
    [InlineData("/api/v1/sources/test", """{"kind":"local","uri":"/"}""")]
    [InlineData("/api/v1/sources/shares", """{"host":"nas"}""")]
    public async Task ConnectionChecks_FromAnotherMachine_AreForbidden(string path, string body)
    {
        var content = Encoding.UTF8.GetBytes(body);

        var context = await _factory.Server.SendAsync(
            c =>
            {
                c.Request.Method = HttpMethod.Post.Method;
                c.Request.Path = path;
                c.Request.ContentType = "application/json";
                c.Request.ContentLength = content.Length;
                c.Request.Body = new MemoryStream(content);
                c.Features.Set<IHttpRequestBodyDetectionFeature>(new HasBody());
                c.Connection.RemoteIpAddress = IPAddress.Parse("192.168.1.20");
            },
            TestContext.Current.CancellationToken);

        Assert.Equal(403, context.Response.StatusCode);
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

    private sealed class HasBody : IHttpRequestBodyDetectionFeature
    {
        public bool CanHaveBody => true;
    }
}
