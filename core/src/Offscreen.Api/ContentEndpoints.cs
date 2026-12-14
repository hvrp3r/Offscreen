using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Routing;
using Offscreen.Application.Content;

namespace Offscreen.Api;

public static class ContentEndpoints
{
    public static IEndpointRouteBuilder MapContentEndpoints(this IEndpointRouteBuilder endpoints)
    {
        var content = endpoints.MapGroup("/api/v1/content");

        content.MapGet("/", (ContentSources sources) =>
            sources.All.Select(source => new ContentSourceResponse(source.Id, source.Name)));

        content.MapGet("/{sourceId}/collections", (
                string sourceId, ContentSources sources, CancellationToken cancellationToken) =>
            FromSource(sources, sourceId, async source =>
                Results.Ok((await source.ListCollectionsAsync(cancellationToken)).ToArray())));

        content.MapGet("/{sourceId}/collections/{collectionId}/items", (
                string sourceId,
                string collectionId,
                string? cursor,
                ContentSources sources,
                CancellationToken cancellationToken) =>
            FromSource(sources, sourceId, async source =>
                Results.Ok(await source.ListItemsAsync(collectionId, cursor, cancellationToken))));

        content.MapGet("/{sourceId}/items/{itemId}/media", (
                string sourceId, string itemId, ContentSources sources, CancellationToken cancellationToken) =>
            FromSource(sources, sourceId, async source =>
                Results.Ok(await source.ResolveAsync(itemId, cancellationToken))));

        return endpoints;
    }

    private static async Task<IResult> FromSource(
        ContentSources sources, string sourceId, Func<IContentSource, Task<IResult>> call)
    {
        if (sources.Find(sourceId) is not { } source)
        {
            return Problems.Create("notFound", "There is no such content source.", StatusCodes.Status404NotFound);
        }

        try
        {
            return await call(source);
        }
        catch (ContentSourceException exception)
        {
            var (code, status) = exception.Error switch
            {
                ContentSourceError.Stopped => ("sourceStopped", StatusCodes.Status503ServiceUnavailable),
                ContentSourceError.InvalidResponse => ("sourceInvalid", StatusCodes.Status502BadGateway),
                _ => ("sourceFailed", StatusCodes.Status502BadGateway),
            };
            return Problems.Create(code, exception.Message, status);
        }
    }
}

public sealed record ContentSourceResponse(string Id, string Name);
