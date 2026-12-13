using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;

namespace Offscreen.Api.Tests;

public sealed class StreamEndpointTests : IClassFixture<WebApplicationFactory<Program>>, IDisposable
{
    private readonly string _data = Directory.CreateTempSubdirectory("offscreen-data-").FullName;
    private readonly string _media = Directory.CreateTempSubdirectory("offscreen-media-").FullName;
    private readonly WebApplicationFactory<Program> _factory;

    public StreamEndpointTests(WebApplicationFactory<Program> factory) =>
        _factory = factory.WithWebHostBuilder(builder => builder.UseSetting("DataDir", _data));

    private string Movie => Path.Combine(_media, "Sintel (2010).mkv");

    public void Dispose()
    {
        _factory.Dispose();
        Microsoft.Data.Sqlite.SqliteConnection.ClearAllPools();
        Directory.Delete(_data, recursive: true);
        Directory.Delete(_media, recursive: true);
    }

    [Fact]
    public async Task Stream_ReturnsWholeFile()
    {
        using var client = await ClientWithScannedMovie();

        using var response = await client.GetAsync(Uri(1), TestContext.Current.CancellationToken);

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Equal("video/x-matroska", response.Content.Headers.ContentType?.MediaType);
        Assert.Equal("0123456789", await response.Content.ReadAsStringAsync(TestContext.Current.CancellationToken));
    }

    [Theory]
    [InlineData(2L, 5L, "2345")]
    [InlineData(7L, null, "789")]
    [InlineData(null, 3L, "789")]
    public async Task Stream_ReturnsRequestedRange(long? from, long? to, string expected)
    {
        using var client = await ClientWithScannedMovie();
        using var request = new HttpRequestMessage(HttpMethod.Get, Uri(1));
        request.Headers.Range = new RangeHeaderValue(from, to);

        using var response = await client.SendAsync(request, TestContext.Current.CancellationToken);

        Assert.Equal(HttpStatusCode.PartialContent, response.StatusCode);
        Assert.Equal(expected, await response.Content.ReadAsStringAsync(TestContext.Current.CancellationToken));
    }

    [Fact]
    public async Task Stream_Head_ReturnsLengthWithoutContent()
    {
        using var client = await ClientWithScannedMovie();
        using var request = new HttpRequestMessage(HttpMethod.Head, Uri(1));

        using var response = await client.SendAsync(request, TestContext.Current.CancellationToken);

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Equal(10, response.Content.Headers.ContentLength);
        Assert.Empty(await response.Content.ReadAsByteArrayAsync(TestContext.Current.CancellationToken));
    }

    [Fact]
    public async Task Stream_UnknownOrDeletedFile_IsNotFound()
    {
        using var client = await ClientWithScannedMovie();

        using var unknown = await client.GetAsync(Uri(99), TestContext.Current.CancellationToken);
        File.Delete(Movie);
        using var deleted = await client.GetAsync(Uri(1), TestContext.Current.CancellationToken);

        Assert.Equal(HttpStatusCode.NotFound, unknown.StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, deleted.StatusCode);
    }

    [Fact]
    public async Task Stream_FromAnotherMachine_IsForbidden()
    {
        using var client = await ClientWithScannedMovie();

        var context = await _factory.Server.SendAsync(
            c =>
            {
                c.Request.Method = HttpMethod.Get.Method;
                c.Request.Path = "/api/v1/stream/1";
                c.Connection.RemoteIpAddress = IPAddress.Parse("192.168.1.20");
            },
            TestContext.Current.CancellationToken);

        Assert.Equal(403, context.Response.StatusCode);
    }

    private static Uri Uri(long fileId) => new($"/api/v1/stream/{fileId}", UriKind.Relative);

    private async Task<HttpClient> ClientWithScannedMovie()
    {
        var cancellation = TestContext.Current.CancellationToken;
        await File.WriteAllTextAsync(Movie, "0123456789", cancellation);
        var client = _factory.CreateClient();

        using var added = await client.PostAsJsonAsync(
            "/api/v1/sources", new AddSourceRequest("films", "local", _media), cancellation);
        var source = await added.Content.ReadFromJsonAsync<SourceResponse>(cancellation);
        using var scanned = await client.PostAsync(
            new Uri($"/api/v1/sources/{source!.Id}/scan", UriKind.Relative), null, cancellation);
        scanned.EnsureSuccessStatusCode();

        return client;
    }
}
