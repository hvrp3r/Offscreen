using System.Net;
using System.Net.Http.Json;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.Data.Sqlite;
using Offscreen.Application.Catalog;
using Offscreen.Application.Scanning;

namespace Offscreen.Api.Tests;

public sealed class CatalogEndpointTests : IDisposable
{
    private readonly string _data = Directory.CreateTempSubdirectory("offscreen-catalog-").FullName;
    private readonly string _media = Directory.CreateTempSubdirectory("offscreen-media-").FullName;
    private readonly WebApplicationFactory<Program> _root = new();
    private readonly WebApplicationFactory<Program> _factory;

    public CatalogEndpointTests() =>
        _factory = _root.WithWebHostBuilder(builder => builder.UseSetting("DataDir", _data));

    private static CancellationToken Cancellation => TestContext.Current.CancellationToken;

    public void Dispose()
    {
        _factory.Dispose();
        _root.Dispose();
        SqliteConnection.ClearAllPools();
        Directory.Delete(_data, recursive: true);
        Directory.Delete(_media, recursive: true);
    }

    [Fact]
    public async Task ASeries_HasItsSeasonsAndEpisodesInOrder()
    {
        using var client = await ScannedLibrary(
            "Series/Show/Show - s02e01 - Second.mkv",
            "Series/Show/Show - s01e02 - Middle.mkv",
            "Series/Show/Show - s00e01 - Special.mkv",
            "Series/Show/Show - s01e01 - First.mkv");

        var series = Assert.Single(await Get<SeriesResponse[]>(client, "series"));
        var detail = await Get<SeriesDetail>(client, $"series/{series.Id}");

        Assert.Equal("Show", detail.Title);
        Assert.Equal([1, 2, 0], detail.Seasons.Select(season => season.Number));
        Assert.Equal(["First", "Middle"], detail.Seasons[0].Episodes.Select(episode => episode.Title));
    }

    [Fact]
    public async Task AnEpisodeAndATrack_AreServedByTheStreamEndpoint()
    {
        using var client = await ScannedLibrary(
            "Series/Show/Show S01E01.mkv", "Music/Band/Record/01 Song.ogg");

        var series = Assert.Single(await Get<SeriesResponse[]>(client, "series"));
        var episode = Assert.Single(
            Assert.Single((await Get<SeriesDetail>(client, $"series/{series.Id}")).Seasons).Episodes);
        var album = Assert.Single(await Get<AlbumResponse[]>(client, "albums"));
        var track = Assert.Single((await Get<AlbumDetail>(client, $"albums/{album.Id}")).Tracks);

        Assert.Equal(
            "Series/Show/Show S01E01.mkv",
            await client.GetStringAsync($"/api/v1/stream/{episode.FileId}", Cancellation));
        Assert.Equal(
            "Music/Band/Record/01 Song.ogg",
            await client.GetStringAsync($"/api/v1/stream/{track.FileId}", Cancellation));
    }

    [Fact]
    public async Task AnAlbum_ListsItsTracksDiscByDisc()
    {
        using var client = await ScannedLibrary(
            "Music/Band/Record/CD2/01 Third.ogg",
            "Music/Band/Record/CD1/02 Second.ogg",
            "Music/Band/Record/CD1/01 First.ogg");

        var summary = Assert.Single(await Get<AlbumResponse[]>(client, "albums"));
        var album = await Get<AlbumDetail>(client, $"albums/{summary.Id}");

        Assert.Equal(("Record", "Band"), (album.Title, album.Artist));
        Assert.Equal(["First", "Second", "Third"], album.Tracks.Select(track => track.Title));
        Assert.Equal([1, 1, 2], album.Tracks.Select(track => track.DiscNumber));
    }

    [Fact]
    public async Task AnArtist_HasTheirAlbumsAndAllTheirTracks()
    {
        using var client = await ScannedLibrary(
            "Music/Band - Alone.ogg",
            "Music/Band/Record/02 Second.ogg",
            "Music/Band/Record/01 First.ogg");

        var summary = Assert.Single(await Get<ArtistSummary[]>(client, "artists"));
        var artist = await Get<ArtistDetail>(client, $"artists/{summary.Id}");
        var loose = await Get<TrackItem[]>(client, "loose-tracks");

        Assert.Equal("Band", artist.Name);
        Assert.Equal("Record", Assert.Single(artist.Albums).Title);
        Assert.Equal(["First", "Second", "Alone"], artist.Tracks.Select(track => track.Title));
        Assert.Equal("Alone", Assert.Single(loose).Title);
    }

    [Theory]
    [InlineData("series/1")]
    [InlineData("albums/1")]
    [InlineData("artists/1")]
    public async Task WhatTheLibraryDoesNotHave_IsNotFound(string path)
    {
        using var client = _factory.CreateClient();

        using var response = await client.GetAsync(
            new Uri($"/api/v1/library/{path}", UriKind.Relative), Cancellation);

        Assert.Equal(HttpStatusCode.NotFound, response.StatusCode);
    }

    // Each file holds its own name, to tell the streams apart.
    private async Task<HttpClient> ScannedLibrary(params string[] files)
    {
        foreach (var file in files)
        {
            var path = Path.Combine(_media, file);
            Directory.CreateDirectory(Path.GetDirectoryName(path)!);
            await File.WriteAllTextAsync(path, file, Cancellation);
        }

        var client = _factory.CreateClient();
        using var added = await client.PostAsJsonAsync(
            "/api/v1/sources", new AddSourceRequest("media", "local", _media), Cancellation);
        var source = (await added.Content.ReadFromJsonAsync<SourceResponse>(Cancellation))!;
        using var scanned = await client.PostAsync(
            new Uri($"/api/v1/sources/{source.Id}/scan", UriKind.Relative), null, Cancellation);
        Assert.Equal(files.Length, (await scanned.Content.ReadFromJsonAsync<ScanResult>(Cancellation))!.Added);
        return client;
    }

    private static async Task<T> Get<T>(HttpClient client, string path) =>
        (await client.GetFromJsonAsync<T>($"/api/v1/library/{path}", Cancellation))!;
}
