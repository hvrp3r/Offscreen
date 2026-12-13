using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Routing;
using Offscreen.Application.Scanning;

namespace Offscreen.Api;

public static class LibraryEndpoints
{
    public static IEndpointRouteBuilder MapLibraryEndpoints(this IEndpointRouteBuilder endpoints)
    {
        var library = endpoints.MapGroup("/api/v1/library");

        library.MapGet("/movies", (ILibraryStore store) =>
            store.GetMovies().Select(m => new MovieResponse(m.Id, m.Title, m.Year, m.PosterPath, m.RuntimeMinutes)));

        library.MapGet("/movies/{id}", (long id, ILibraryStore store) =>
            store.GetMovieDetail(id) is { } movie
                ? Results.Ok(new MovieDetailResponse(
                    movie.Id, movie.Title, movie.Year, movie.RuntimeMinutes, movie.PosterPath, movie.FilePath))
                : Results.NotFound());

        library.MapGet("/series", (ILibraryStore store) =>
            store.GetAllSeries().Select(s => new SeriesResponse(s.Id, s.Title, s.Year, s.PosterPath)));

        library.MapGet("/albums", (ILibraryStore store) =>
            store.GetAlbums().Select(a => new AlbumResponse(a.Id, a.Title, a.Year, a.CoverPath)));

        library.MapGet("/recent", (ILibraryStore store, int? limit) =>
            store.GetRecentlyAdded(limit ?? 20));

        return endpoints;
    }
}

public sealed record MovieResponse(long Id, string Title, int? Year, string? PosterPath, int? RuntimeMinutes);
public sealed record MovieDetailResponse(
    long Id, string Title, int? Year, int? RuntimeMinutes, string? PosterPath, string? FilePath);
public sealed record SeriesResponse(long Id, string Title, int? Year, string? PosterPath);
public sealed record AlbumResponse(long Id, string Title, int? Year, string? CoverPath);
