using System.Net;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Routing;
using Offscreen.Application.Scanning;
using Offscreen.Application.Sources;

namespace Offscreen.Api;

public static class StreamEndpoints
{
    private static readonly Dictionary<string, string> ContentTypes = new(StringComparer.OrdinalIgnoreCase)
    {
        [".mp4"] = "video/mp4",
        [".m4v"] = "video/mp4",
        [".mkv"] = "video/x-matroska",
        [".webm"] = "video/webm",
        [".avi"] = "video/x-msvideo",
        [".mov"] = "video/quicktime",
        [".wmv"] = "video/x-ms-wmv",
        [".ts"] = "video/mp2t",
        [".flv"] = "video/x-flv",
        [".mp3"] = "audio/mpeg",
        [".flac"] = "audio/flac",
        [".ogg"] = "audio/ogg",
        [".opus"] = "audio/ogg",
        [".wav"] = "audio/wav",
        [".aac"] = "audio/aac",
        [".m4a"] = "audio/mp4",
        [".wma"] = "audio/x-ms-wma",
    };

    public static IEndpointRouteBuilder MapStreamEndpoints(this IEndpointRouteBuilder endpoints)
    {
        endpoints.MapMethods("/api/v1/stream/{fileId}", [HttpMethods.Get, HttpMethods.Head],
            (long fileId, HttpContext context, ILibraryStore store, SourceProviders providers) =>
            {
                // File content stays on this machine until devices can be paired.
                if (context.Connection.RemoteIpAddress is { } address && !IPAddress.IsLoopback(address))
                {
                    return Results.Problem("Streaming is only available on this machine.", statusCode: StatusCodes.Status403Forbidden);
                }

                if (store.GetFile(fileId) is not { } file || store.GetSource(file.SourceId) is not { } source)
                {
                    return Results.NotFound();
                }

                Stream content;
                try
                {
                    content = providers.Get(source.Kind).Open(source, file.Path);
                }
                catch (SourceException exception)
                {
                    return Results.Problem(exception.Message, statusCode: exception.Error switch
                    {
                        SourceError.NotFound => StatusCodes.Status404NotFound,
                        SourceError.Unreachable => StatusCodes.Status503ServiceUnavailable,
                        _ => StatusCodes.Status422UnprocessableEntity,
                    });
                }

                return Results.Stream(
                    content,
                    ContentTypes.GetValueOrDefault(Path.GetExtension(file.Path), "application/octet-stream"),
                    lastModified: file.ModifiedAt,
                    enableRangeProcessing: true);
            });

        return endpoints;
    }
}
