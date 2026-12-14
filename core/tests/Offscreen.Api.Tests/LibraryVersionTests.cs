using System.Net;
using System.Net.Http.Json;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.AspNetCore.TestHost;
using Microsoft.Data.Sqlite;
using Microsoft.Extensions.DependencyInjection;
using Offscreen.Application.Content;
using Offscreen.Application.Scanning;
using Offscreen.Infrastructure.Persistence;

namespace Offscreen.Api.Tests;

public sealed class LibraryVersionTests : IDisposable
{
    private const string Extension = "org.example.films";

    private readonly string _data = Directory.CreateTempSubdirectory("offscreen-versions-").FullName;
    private readonly FakeSource _source = new();
    private readonly ManualTime _time = new();
    private readonly WebApplicationFactory<Program> _root = new();
    private readonly WebApplicationFactory<Program> _factory;

    public LibraryVersionTests() =>
        _factory = _root.WithWebHostBuilder(builder =>
        {
            builder.UseSetting("DataDir", _data);
            builder.ConfigureTestServices(services =>
            {
                services.AddSingleton<TimeProvider>(_time);
                services.AddSingleton(
                    new ContentSources([new ContentSourceRegistration(Extension, "Free films", _source)]));
            });
        });

    private static CancellationToken Cancellation => TestContext.Current.CancellationToken;

    public void Dispose()
    {
        _factory.Dispose();
        _root.Dispose();
        SqliteConnection.ClearAllPools();
        Directory.Delete(_data, recursive: true);
    }

    [Fact]
    public async Task AContentItem_IsListedWithItsLicenseAndPoster()
    {
        Index("sintel", "Sintel");
        using var client = _factory.CreateClient();

        var movie = Assert.Single(await Movies(client));
        var detail = await Detail(client, movie.Id);

        Assert.Equal(("Sintel", 2010, 15), (movie.Title, movie.Year, movie.RuntimeMinutes));
        Assert.Equal("CC BY 3.0", movie.License);
        Assert.Equal("https://example.org/sintel.jpg", movie.PosterUrl);
        var version = Assert.Single(detail.Versions);
        Assert.Equal("Free films", version.Source);
        Assert.True(version.Available);
        Assert.Null(version.File);
        Assert.Equal(
            new ContentVersionResponse(
                Extension, "sintel", "CC BY 3.0", "https://creativecommons.org/licenses/by/3.0/",
                "Blender Foundation", null),
            version.Content);
    }

    [Fact]
    public async Task AStoppedSource_KeepsItsFilmsButTheyCannotBePlayed()
    {
        Index("sintel", "Sintel");
        _source.IsStopped = true;
        using var client = _factory.CreateClient();

        var detail = await Detail(client, Assert.Single(await Movies(client)).Id);

        Assert.False(Assert.Single(detail.Versions).Available);
        Assert.Null(detail.PreferredVersionId);
    }

    [Fact]
    public async Task TheFileIsPreferred_UntilAnotherVersionIsUsed()
    {
        var (movie, file, content) = FilmWithTwoVersions();
        using var client = _factory.CreateClient();

        var detail = await Detail(client, movie);
        Assert.Equal([file, content], detail.Versions.Select(version => version.Id));
        Assert.Equal(file, detail.PreferredVersionId);
        Assert.Null(Assert.Single(await Movies(client)).License);

        await Use(client, movie, content, HttpStatusCode.NoContent);
        Assert.Equal(content, (await Detail(client, movie)).PreferredVersionId);

        _time.Advance(TimeSpan.FromHours(1));
        await Use(client, movie, file, HttpStatusCode.NoContent);
        Assert.Equal(file, (await Detail(client, movie)).PreferredVersionId);
    }

    [Fact]
    public async Task TheLastUsedVersion_IsNotPreferredWhenItCannotBePlayed()
    {
        var (movie, file, content) = FilmWithTwoVersions();
        using var client = _factory.CreateClient();
        await Use(client, movie, content, HttpStatusCode.NoContent);

        _source.IsStopped = true;

        Assert.Equal(file, (await Detail(client, movie)).PreferredVersionId);
    }

    [Fact]
    public async Task UsingAVersionOfAnotherFilm_IsNotFound()
    {
        var (movie, _, content) = FilmWithTwoVersions();
        using var client = _factory.CreateClient();

        await Use(client, movie + 100, content, HttpStatusCode.NotFound);
    }

    [Fact]
    public async Task RecentlyAdded_ListsTheFilesOfTheUserOnly()
    {
        Index("sintel", "Sintel");
        using var client = _factory.CreateClient();

        Assert.Equal("[]", await client.GetStringAsync("/api/v1/library/recent", Cancellation));
    }

    private void Index(string itemId, string title)
    {
        var license = new ContentLicense("CC BY 3.0", new Uri("https://creativecommons.org/licenses/by/3.0/"));
        var item = new ContentItem(
            itemId, title, license, 2010, Credit: "Blender Foundation", DurationSeconds: 888,
            PosterUrl: new Uri("https://example.org/sintel.jpg"));
        _factory.Services.GetRequiredService<IContentEntryStore>()
            .SaveContentEntries(Extension, [item], _time.GetUtcNow());
    }

    // Nothing merges films yet, so the second version is attached by hand.
    private (long Movie, long File, long Content) FilmWithTwoVersions()
    {
        var store = _factory.Services.GetRequiredService<ILibraryStore>();
        var source = store.AddSource("Films", "local", _data);
        var fileId = store.InsertFile(
            source.Id, new FileSnapshot(Path.Combine(_data, "Sintel.mkv"), 1024, DateTime.UtcNow));
        store.InsertMovie(fileId, "Sintel", 2010);
        var movie = Assert.Single(store.GetMovies()).Id;
        Index("sintel", "Sintel (archive)");

        using (var connection = _factory.Services.GetRequiredService<OffscreenDb>().OpenConnection())
        {
            using var command = connection.CreateCommand();
            command.CommandText = "UPDATE movie_versions SET movie_id = $id WHERE content_entry_id IS NOT NULL;";
            command.Parameters.AddWithValue("$id", movie);
            command.ExecuteNonQuery();
        }

        var versions = store.GetMovieDetail(movie)!.Versions;
        return (movie, versions[0].Id, versions[1].Id);
    }

    private static async Task<MovieResponse[]> Movies(HttpClient client) =>
        (await client.GetFromJsonAsync<MovieResponse[]>("/api/v1/library/movies", Cancellation))!;

    private static async Task<MovieDetailResponse> Detail(HttpClient client, long id) =>
        (await client.GetFromJsonAsync<MovieDetailResponse>($"/api/v1/library/movies/{id}", Cancellation))!;

    private static async Task Use(HttpClient client, long movie, long version, HttpStatusCode expected)
    {
        using var response = await client.PostAsync(
            new Uri($"/api/v1/library/movies/{movie}/versions/{version}/used", UriKind.Relative),
            null,
            Cancellation);
        Assert.Equal(expected, response.StatusCode);
    }

    private sealed class FakeSource : IContentSource
    {
        public bool IsStopped { get; set; }

        public Task<IReadOnlyList<ContentCollection>> ListCollectionsAsync(
            CancellationToken cancellationToken = default) => throw new NotSupportedException();

        public Task<ContentPage> ListItemsAsync(
            string collectionId, string? cursor = null, CancellationToken cancellationToken = default) =>
            throw new NotSupportedException();

        public Task<PlayableMedia> ResolveAsync(string itemId, CancellationToken cancellationToken = default) =>
            throw new NotSupportedException();
    }
}
