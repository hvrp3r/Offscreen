using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Routing;
using Offscreen.Application.Catalog;

namespace Offscreen.Api;

public static class CatalogEndpoints
{
    public static IEndpointRouteBuilder MapCatalogEndpoints(this IEndpointRouteBuilder endpoints)
    {
        var library = endpoints.MapGroup("/api/v1/library");

        library.MapGet("/series/{id}", (long id, ICatalogStore catalog) =>
            catalog.GetSeries(id) is { } series ? Results.Ok(series) : Results.NotFound());

        library.MapGet("/albums/{id}", (long id, ICatalogStore catalog) =>
            catalog.GetAlbum(id) is { } album ? Results.Ok(album) : Results.NotFound());

        library.MapGet("/artists", (ICatalogStore catalog) => catalog.GetArtists());

        library.MapGet("/artists/{id}", (long id, ICatalogStore catalog) =>
            catalog.GetArtist(id) is { } artist ? Results.Ok(artist) : Results.NotFound());

        library.MapGet("/loose-tracks", (ICatalogStore catalog) => catalog.GetLooseTracks());

        return endpoints;
    }
}
