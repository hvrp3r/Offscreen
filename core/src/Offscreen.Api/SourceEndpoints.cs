using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Routing;
using Offscreen.Application.Scanning;
using Offscreen.Application.Secrets;
using Offscreen.Application.Sources;

namespace Offscreen.Api;

public static class SourceEndpoints
{
    public static IEndpointRouteBuilder MapSourceEndpoints(this IEndpointRouteBuilder endpoints)
    {
        var sources = endpoints.MapGroup("/api/v1/sources");

        sources.MapGet("/", (ILibraryStore store) =>
            store.GetSources().Select(s => new SourceResponse(s.Id, s.Name, s.Kind, s.Uri)));

        sources.MapPost("/", (AddSourceRequest request, ILibraryStore store, SourceProviders providers, ISecretStore secrets) =>
        {
            if (providers.Find(request.Kind) is not { } provider)
            {
                return Results.Problem($"Unsupported source kind '{request.Kind}'.", statusCode: StatusCodes.Status400BadRequest);
            }

            var credentials = request.Username is { Length: > 0 } username
                ? new SourceCredentials(username, request.Password ?? "", request.Domain ?? "")
                : null;

            string uri;
            try
            {
                uri = provider.Normalize(request.Uri);
                if (store.GetSources().Any(s => s.Uri == uri))
                {
                    return Results.Problem("This source already exists.", statusCode: StatusCodes.Status409Conflict);
                }
                provider.Probe(uri, credentials);
            }
            catch (SourceException exception)
            {
                return Problem(exception);
            }

            var source = store.AddSource(request.Name, request.Kind, uri);
            // SQLite may reuse the id of a deleted source, so never inherit its secret.
            SourceCredentials.Delete(secrets, source.Id);
            credentials?.Save(secrets, source.Id);

            return Results.Created($"/api/v1/sources/{source.Id}",
                new SourceResponse(source.Id, source.Name, source.Kind, source.Uri));
        });

        sources.MapDelete("/{id}", (long id, ILibraryStore store, ISecretStore secrets) =>
        {
            store.RemoveSource(id);
            SourceCredentials.Delete(secrets, id);
            return Results.NoContent();
        });

        sources.MapPost("/{id}/scan", (long id, ILibraryStore store, Scanner scanner) =>
        {
            if (store.GetSource(id) is null) return Results.NotFound();

            try
            {
                return Results.Ok(scanner.Scan(id));
            }
            catch (SourceException exception)
            {
                return Problem(exception);
            }
        });

        return endpoints;
    }

    private static IResult Problem(SourceException exception) =>
        Results.Problem(exception.Message, statusCode: exception.Error switch
        {
            SourceError.InvalidUri => StatusCodes.Status400BadRequest,
            SourceError.Unreachable => StatusCodes.Status503ServiceUnavailable,
            _ => StatusCodes.Status422UnprocessableEntity,
        });
}

public sealed record AddSourceRequest(
    string Name, string Kind, string Uri, string? Username = null, string? Password = null, string? Domain = null)
{
    public override string ToString() => $"{Kind} source '{Name}' at {Uri}";
}

public sealed record SourceResponse(long Id, string Name, string Kind, string Uri);
