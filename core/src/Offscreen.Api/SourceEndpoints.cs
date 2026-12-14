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

        // Changes stay on this machine until devices can be paired.
        sources.MapPost("/", (
            AddSourceRequest request, HttpContext context, ILibraryStore store, SourceProviders providers,
            ISecretStore secrets) =>
        {
            if (context.IsRemote()) return LocalOnly();
            if (providers.Find(request.Kind) is not { } provider)
            {
                return UnsupportedKind(request.Kind);
            }

            var credentials = Credentials(request.Username, request.Password, request.Domain);

            string uri;
            try
            {
                uri = provider.Normalize(request.Uri);
                if (store.GetSources().Any(s => s.Uri == uri))
                {
                    return Problem("duplicate", "This source already exists.", StatusCodes.Status409Conflict);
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

        sources.MapPost("/test", (TestSourceRequest request, HttpContext context, SourceProviders providers) =>
        {
            // These reach out to any host with any credentials, so they stay on this machine.
            if (context.IsRemote()) return LocalOnly();
            if (providers.Find(request.Kind) is not { } provider) return UnsupportedKind(request.Kind);

            try
            {
                provider.Probe(
                    provider.Normalize(request.Uri),
                    Credentials(request.Username, request.Password, request.Domain));
                return Results.NoContent();
            }
            catch (SourceException exception)
            {
                return Problem(exception);
            }
        });

        sources.MapPost("/shares", (ListSharesRequest request, HttpContext context, IShareBrowser browser) =>
        {
            if (context.IsRemote()) return LocalOnly();

            try
            {
                return Results.Ok(browser.ListShares(
                    request.Host, Credentials(request.Username, request.Password, request.Domain)));
            }
            catch (SourceException exception)
            {
                return Problem(exception);
            }
        });

        sources.MapDelete("/{id}", (long id, HttpContext context, ILibraryStore store, ISecretStore secrets) =>
        {
            if (context.IsRemote()) return LocalOnly();

            store.RemoveSource(id);
            SourceCredentials.Delete(secrets, id);
            return Results.NoContent();
        });

        sources.MapPost("/{id}/scan", (long id, HttpContext context, ILibraryStore store, Scanner scanner) =>
        {
            if (context.IsRemote()) return LocalOnly();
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

    private static SourceCredentials? Credentials(string? username, string? password, string? domain) =>
        username is { Length: > 0 } ? new SourceCredentials(username, password ?? "", domain ?? "") : null;

    private static IResult UnsupportedKind(string kind) =>
        Problem("unsupported", $"Unsupported source kind '{kind}'.", StatusCodes.Status400BadRequest);

    private static IResult LocalOnly() =>
        Problem("forbidden", "This is only available on this machine.", StatusCodes.Status403Forbidden);

    private static IResult Problem(SourceException exception)
    {
        var (code, status) = exception.Error switch
        {
            SourceError.InvalidUri => ("invalidUri", StatusCodes.Status400BadRequest),
            SourceError.Unreachable => ("unreachable", StatusCodes.Status503ServiceUnavailable),
            SourceError.AccessDenied => ("accessDenied", StatusCodes.Status422UnprocessableEntity),
            _ => ("notFound", StatusCodes.Status422UnprocessableEntity),
        };
        return Problem(code, exception.Message, status);
    }

    // Clients translate the code; the detail is for logs and developers.
    private static IResult Problem(string code, string detail, int status) =>
        Results.Problem(detail, statusCode: status, extensions: [new("error", code)]);
}

public sealed record AddSourceRequest(
    string Name, string Kind, string Uri, string? Username = null, string? Password = null, string? Domain = null)
{
    public override string ToString() => $"{Kind} source '{Name}' at {Uri}";
}

public sealed record TestSourceRequest(
    string Kind, string Uri, string? Username = null, string? Password = null, string? Domain = null)
{
    public override string ToString() => $"{Kind} source at {Uri}";
}

public sealed record ListSharesRequest(string Host, string? Username = null, string? Password = null, string? Domain = null)
{
    public override string ToString() => $"shares of {Host}";
}

public sealed record SourceResponse(long Id, string Name, string Kind, string Uri);
