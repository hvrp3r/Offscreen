using System.Net;
using System.Net.Http.Json;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.Data.Sqlite;
using Microsoft.Extensions.DependencyInjection;
using Offscreen.Api;
using Offscreen.Application.Scanning;

namespace Offscreen.Api.Tests;

public sealed class LibraryMovieDetailTests : IDisposable
{
    private readonly string _dataDir = Path.Combine(Path.GetTempPath(), $"offscreen-api-{Guid.NewGuid():N}");
    private readonly WebApplicationFactory<Program> _factory;

    public LibraryMovieDetailTests()
    {
        Directory.CreateDirectory(_dataDir);
        _factory = new WebApplicationFactory<Program>().WithWebHostBuilder(builder =>
            builder.UseSetting("DataDir", _dataDir));
    }

    [Fact]
    public async Task MovieDetail_ReturnsTheFileAsAVersion()
    {
        var filePath = Path.Combine(_dataDir, "Big Buck Bunny (2008).mkv");
        var (id, fileId) = SeedMovie(filePath, "Big Buck Bunny", 2008);
        using var client = _factory.CreateClient();

        var detail = await client.GetFromJsonAsync<MovieDetailResponse>(
            $"/api/v1/library/movies/{id}", TestContext.Current.CancellationToken);

        Assert.NotNull(detail);
        Assert.Equal(id, detail.Id);
        Assert.Equal("Big Buck Bunny", detail.Title);
        Assert.Equal(2008, detail.Year);
        var version = Assert.Single(detail.Versions);
        Assert.Equal(version.Id, detail.PreferredVersionId);
        Assert.Equal("Films", version.Source);
        Assert.True(version.Available);
        Assert.Equal(new FileVersionResponse(fileId, "Big Buck Bunny (2008).mkv", 1024), version.File);
        Assert.Null(version.Content);
    }

    [Fact]
    public async Task MovieDetail_UnknownId_ReturnsNotFound()
    {
        using var client = _factory.CreateClient();

        using var response = await client.GetAsync(
            new Uri("/api/v1/library/movies/9999", UriKind.Relative), TestContext.Current.CancellationToken);

        Assert.Equal(HttpStatusCode.NotFound, response.StatusCode);
    }

    private (long Id, long FileId) SeedMovie(string filePath, string title, int year)
    {
        var store = _factory.Services.GetRequiredService<ILibraryStore>();
        var source = store.AddSource("Films", "local", _dataDir);
        var fileId = store.InsertFile(source.Id, new FileSnapshot(filePath, 1024, DateTime.UtcNow));
        store.InsertMovie(fileId, title, year);
        return (store.GetMovies().Single().Id, fileId);
    }

    public void Dispose()
    {
        _factory.Dispose();
        SqliteConnection.ClearAllPools();
        if (Directory.Exists(_dataDir))
        {
            Directory.Delete(_dataDir, recursive: true);
        }
    }
}
