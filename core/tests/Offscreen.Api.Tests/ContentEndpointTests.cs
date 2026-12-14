using System.Net;
using System.Text.Json;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.AspNetCore.TestHost;
using Microsoft.Extensions.DependencyInjection;
using Offscreen.Application.Content;

namespace Offscreen.Api.Tests;

public sealed class ContentEndpointTests : IDisposable
{
    private const string Source = "org.example.films";

    private static readonly string[] Paths = ["collections", "collections/open/items", "items/sintel/media"];

    private readonly string _data = Directory.CreateTempSubdirectory("offscreen-content-").FullName;
    private readonly FakeSource _source = new();
    private readonly WebApplicationFactory<Program> _root = new();
    private readonly WebApplicationFactory<Program> _factory;

    public ContentEndpointTests() =>
        _factory = _root.WithWebHostBuilder(builder =>
        {
            builder.UseSetting("DataDir", _data);
            builder.ConfigureTestServices(services => services.AddSingleton(
                new ContentSources([new ContentSourceRegistration(Source, "Free films", _source)])));
        });

    private static CancellationToken Cancellation => TestContext.Current.CancellationToken;

    public void Dispose()
    {
        _factory.Dispose();
        _root.Dispose();
        Microsoft.Data.Sqlite.SqliteConnection.ClearAllPools();
        Directory.Delete(_data, recursive: true);
    }

    [Fact]
    public async Task ListSources_NamesEachSource()
    {
        var sources = await Get("/api/v1/content", HttpStatusCode.OK);

        var source = Assert.Single(sources.EnumerateArray());
        Assert.Equal(Source, source.GetProperty("id").GetString());
        Assert.Equal("Free films", source.GetProperty("name").GetString());
    }

    [Fact]
    public async Task ListCollections_ReturnsThemWithTheirDescription()
    {
        var collections = await Get($"/api/v1/content/{Source}/collections", HttpStatusCode.OK);

        var collection = Assert.Single(collections.EnumerateArray());
        Assert.Equal("open", collection.GetProperty("id").GetString());
        Assert.Equal("Open movies", collection.GetProperty("title").GetString());
        Assert.Equal("Free to share.", collection.GetProperty("description").GetString());
    }

    [Fact]
    public async Task ListItems_GivesTheLicenseOfEachItem()
    {
        var page = await Get($"/api/v1/content/{Source}/collections/open/items?cursor=2", HttpStatusCode.OK);

        Assert.Equal(("open", "2"), _source.Listed);
        Assert.Equal("3", page.GetProperty("nextCursor").GetString());
        var item = Assert.Single(page.GetProperty("items").EnumerateArray());
        Assert.Equal("sintel", item.GetProperty("id").GetString());
        Assert.Equal("CC BY 3.0", item.GetProperty("license").GetProperty("name").GetString());
        Assert.Equal(
            "https://creativecommons.org/licenses/by/3.0/",
            item.GetProperty("license").GetProperty("url").GetString());
        Assert.Equal("https://example.org/sintel.jpg", item.GetProperty("posterUrl").GetString());
    }

    [Fact]
    public async Task Media_ResolvesAPlayableUrl()
    {
        var media = await Get($"/api/v1/content/{Source}/items/sintel/media", HttpStatusCode.OK);

        Assert.Equal("https://example.org/the%20film.mp4", media.GetProperty("url").GetString());
        Assert.Equal("video/mp4", media.GetProperty("mimeType").GetString());
    }

    [Theory]
    [InlineData(ContentSourceError.Failed, HttpStatusCode.BadGateway, "sourceFailed")]
    [InlineData(ContentSourceError.InvalidResponse, HttpStatusCode.BadGateway, "sourceInvalid")]
    [InlineData(ContentSourceError.Stopped, HttpStatusCode.ServiceUnavailable, "sourceStopped")]
    public async Task AFailingSource_IsReportedWithACode(
        ContentSourceError failure, HttpStatusCode status, string code)
    {
        _source.Failure = new ContentSourceException(failure, "The source failed.");

        foreach (var path in Paths)
        {
            var problem = await Get($"/api/v1/content/{Source}/{path}", status);

            Assert.Equal(code, problem.GetProperty("error").GetString());
            Assert.Equal("The source failed.", problem.GetProperty("detail").GetString());
        }
    }

    [Fact]
    public async Task AnUnknownSource_IsNotFound()
    {
        var problem = await Get("/api/v1/content/org.example.other/collections", HttpStatusCode.NotFound);

        Assert.Equal("notFound", problem.GetProperty("error").GetString());
    }

    [Fact]
    public async Task AnUnpairedDevice_CannotBrowse()
    {
        var context = await _factory.SendFromAnotherMachine("GET", $"/api/v1/content/{Source}/collections");

        Assert.Equal(StatusCodes.Status401Unauthorized, context.Response.StatusCode);
    }

    private async Task<JsonElement> Get(string path, HttpStatusCode expected)
    {
        using var client = _factory.CreateClient();
        using var response = await client.GetAsync(path, Cancellation);
        Assert.Equal(expected, response.StatusCode);
        using var body = JsonDocument.Parse(await response.Content.ReadAsStringAsync(Cancellation));
        return body.RootElement.Clone();
    }

    private sealed class FakeSource : IContentSource
    {
        public ContentSourceException? Failure { get; set; }

        public bool IsStopped => false;

        public (string Collection, string? Cursor) Listed { get; private set; }

        public Task<IReadOnlyList<ContentCollection>> ListCollectionsAsync(
            CancellationToken cancellationToken = default) =>
            Answer<IReadOnlyList<ContentCollection>>([new("open", "Open movies", "Free to share.")]);

        public Task<ContentPage> ListItemsAsync(
            string collectionId, string? cursor = null, CancellationToken cancellationToken = default)
        {
            Listed = (collectionId, cursor);
            var license = new ContentLicense("CC BY 3.0", new Uri("https://creativecommons.org/licenses/by/3.0/"));
            var item = new ContentItem(
                "sintel", "Sintel", license, PosterUrl: new Uri("https://example.org/sintel.jpg"));
            return Answer(new ContentPage([item], "3"));
        }

        public Task<PlayableMedia> ResolveAsync(string itemId, CancellationToken cancellationToken = default) =>
            Answer(new PlayableMedia(new Uri("https://example.org/the%20film.mp4"), "video/mp4"));

        private Task<T> Answer<T>(T value) =>
            Failure is null ? Task.FromResult(value) : Task.FromException<T>(Failure);
    }
}
