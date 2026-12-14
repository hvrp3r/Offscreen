using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Routing;
using Offscreen.Application.Content;
using Offscreen.Application.Scanning;
using Offscreen.Domain;

namespace Offscreen.Api;

public static class LibraryEndpoints
{
    public static IEndpointRouteBuilder MapLibraryEndpoints(this IEndpointRouteBuilder endpoints)
    {
        var library = endpoints.MapGroup("/api/v1/library");

        library.MapGet("/movies", (ILibraryStore store) =>
            store.GetMovies().Select(m => new MovieResponse(
                m.Id, m.Title, m.Year, m.PosterPath, m.RuntimeMinutes, m.PosterUrl, m.License)));

        library.MapGet("/movies/{id}", (long id, ILibraryStore store, ContentSources sources) =>
            store.GetMovieDetail(id) is { } movie
                ? Results.Ok(Describe(movie, sources))
                : Results.NotFound());

        library.MapPost("/movies/{id}/versions/{versionId}/used",
            (long id, long versionId, ILibraryStore store, TimeProvider time) =>
                store.MarkVersionUsed(id, versionId, time.GetUtcNow()) ? Results.NoContent() : Results.NotFound());

        library.MapGet("/series", (ILibraryStore store) =>
            store.GetAllSeries().Select(s => new SeriesResponse(s.Id, s.Title, s.Year, s.PosterPath)));

        library.MapGet("/albums", (ILibraryStore store) =>
            store.GetAlbums().Select(a => new AlbumResponse(a.Id, a.Title, a.Year, a.CoverPath)));

        library.MapGet("/recent", (ILibraryStore store, int? limit) =>
            store.GetRecentlyAdded(limit ?? 20));

        return endpoints;
    }

    private static MovieDetailResponse Describe(MovieDetail movie, ContentSources sources)
    {
        var versions = movie.Versions.Select(version => Describe(version, sources)).ToArray();

        // The last one played, else the first one that can be.
        var preferred = movie.Versions.Zip(versions)
            .Where(pair => pair.Second.Available)
            .OrderByDescending(pair => pair.First.UsedAt ?? DateTime.MinValue)
            .Select(pair => (long?)pair.Second.Id)
            .FirstOrDefault();

        return new MovieDetailResponse(
            movie.Id,
            movie.Title,
            movie.Year,
            movie.RuntimeMinutes,
            movie.PosterPath,
            movie.Versions.Select(version => version.Content?.PosterUrl).FirstOrDefault(url => url is not null),
            preferred,
            versions);
    }

    private static MovieVersionResponse Describe(MovieVersion version, ContentSources sources)
    {
        if (version.File is { } file)
        {
            return new MovieVersionResponse(
                version.Id,
                file.SourceName,
                true,
                new FileVersionResponse(file.FileId, FileName(file.Path), file.Size),
                null);
        }

        var content = version.Content!;
        var source = sources.All.FirstOrDefault(registration => registration.Id == content.ExtensionId);
        return new MovieVersionResponse(
            version.Id,
            source?.Name ?? content.ExtensionId,
            source is { Source.IsStopped: false },
            null,
            new ContentVersionResponse(
                content.ExtensionId,
                content.ItemId,
                content.LicenseName,
                content.LicenseUrl,
                content.Credit,
                content.PageUrl));
    }

    // A library scanned on another system may hold either separator.
    private static string FileName(string path) => path[(path.LastIndexOfAny(['/', '\\']) + 1)..];
}

public sealed record MovieResponse(
    long Id, string Title, int? Year, string? PosterPath, int? RuntimeMinutes, string? PosterUrl, string? License);
public sealed record MovieDetailResponse(
    long Id,
    string Title,
    int? Year,
    int? RuntimeMinutes,
    string? PosterPath,
    string? PosterUrl,
    long? PreferredVersionId,
    IReadOnlyList<MovieVersionResponse> Versions);
// Source is the name of where the version comes from, and either File or Content is set.
public sealed record MovieVersionResponse(
    long Id, string Source, bool Available, FileVersionResponse? File, ContentVersionResponse? Content);
public sealed record FileVersionResponse(long Id, string Name, long? Size);
public sealed record ContentVersionResponse(
    string SourceId, string ItemId, string LicenseName, string LicenseUrl, string? Credit, string? PageUrl);
public sealed record SeriesResponse(long Id, string Title, int? Year, string? PosterPath);
public sealed record AlbumResponse(long Id, string Title, int? Year, string? CoverPath);
