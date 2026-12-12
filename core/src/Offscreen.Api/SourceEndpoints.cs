using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Routing;
using Offscreen.Application.Scanning;

namespace Offscreen.Api;

public static class SourceEndpoints
{
    public static IEndpointRouteBuilder MapSourceEndpoints(this IEndpointRouteBuilder endpoints)
    {
        var sources = endpoints.MapGroup("/api/v1/sources");

        sources.MapGet("/", (ILibraryStore store) =>
            store.GetSources().Select(s => new SourceResponse(s.Id, s.Name, s.Kind, s.Uri)));

        sources.MapPost("/", (AddSourceRequest request, ILibraryStore store) =>
        {
            var source = store.AddSource(request.Name, request.Kind, request.Uri);
            return Results.Created($"/api/v1/sources/{source.Id}",
                new SourceResponse(source.Id, source.Name, source.Kind, source.Uri));
        });

        sources.MapDelete("/{id}", (long id, ILibraryStore store) =>
        {
            store.RemoveSource(id);
            return Results.NoContent();
        });

        sources.MapPost("/{id}/scan", (long id, Scanner scanner) =>
        {
            var result = scanner.Scan(id);
            return Results.Ok(result);
        });

        return endpoints;
    }
}

public sealed record AddSourceRequest(string Name, string Kind, string Uri);
public sealed record SourceResponse(long Id, string Name, string Kind, string Uri);
