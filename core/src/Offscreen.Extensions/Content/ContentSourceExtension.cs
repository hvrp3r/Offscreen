using System.Text.Json;
using System.Text.Json.Serialization;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Logging.Abstractions;
using Offscreen.Application.Content;
using Offscreen.Extensions.Network;
using Offscreen.Extensions.Runtime;

namespace Offscreen.Extensions.Content;

// The content source contract: source_collections, source_items and source_resolve exchange JSON.
// Nothing the extension answers is trusted.
public sealed partial class ContentSourceExtension : IContentSource, IDisposable
{
    public const string Type = "source";

    private const string CollectionsFunction = "source_collections";
    private const string ItemsFunction = "source_items";
    private const string ResolveFunction = "source_resolve";

    private readonly ExtensionInstance _instance;
    private readonly HostRules _hosts;
    private readonly ILogger _logger;

    public ContentSourceExtension(ExtensionInstance instance, ILogger<ContentSourceExtension>? logger = null)
    {
        var manifest = instance.Manifest;
        if (!manifest.Types.Contains(Type)
            || !instance.Exports(CollectionsFunction)
            || !instance.Exports(ItemsFunction)
            || !instance.Exports(ResolveFunction))
        {
            throw new ExtensionException(ExtensionError.InvalidPackage, $"{manifest.Id} is not a content source.");
        }

        _instance = instance;
        _hosts = new HostRules(manifest.Hosts);
        _logger = logger ?? NullLogger<ContentSourceExtension>.Instance;
    }

    public bool IsStopped => _instance.IsStopped;

    public async Task<IReadOnlyList<ContentCollection>> ListCollectionsAsync(
        CancellationToken cancellationToken = default)
    {
        var reply = await CallAsync(
            CollectionsFunction, "{}", ContentJsonContext.Default.CollectionsReply, cancellationToken);
        return [.. reply.Collections
            .Where(collection => IsText(collection?.Id) && IsText(collection?.Title))
            .Select(collection => new ContentCollection(collection!.Id!, collection.Title!, collection.Description))];
    }

    public async Task<ContentPage> ListItemsAsync(
        string collectionId, string? cursor = null, CancellationToken cancellationToken = default)
    {
        var request = JsonSerializer.Serialize(
            new ItemsRequest(collectionId, cursor), ContentJsonContext.Default.ItemsRequest);
        var reply = await CallAsync(ItemsFunction, request, ContentJsonContext.Default.ItemsReply, cancellationToken);

        var items = new List<ContentItem>();
        foreach (var item in reply.Items)
        {
            if (ToItem(item) is { } valid)
            {
                items.Add(valid);
            }
            else
            {
                LogDropped(_instance.Manifest.Id, item?.Id);
            }
        }

        return new ContentPage(items, reply.NextCursor);
    }

    public async Task<PlayableMedia> ResolveAsync(string itemId, CancellationToken cancellationToken = default)
    {
        var request = JsonSerializer.Serialize(new ResolveRequest(itemId), ContentJsonContext.Default.ResolveRequest);
        var reply = await CallAsync(
            ResolveFunction, request, ContentJsonContext.Default.ResolveReply, cancellationToken);
        return AllowedUrl(reply.Url) is { } url
            ? new PlayableMedia(url, reply.MimeType)
            : throw new ContentSourceException(
                ContentSourceError.InvalidResponse,
                $"{_instance.Manifest.Id} did not return an https URL on one of its hosts.");
    }

    public void Dispose() => _instance.Dispose();

    // A title is only listed with the license that allows showing it.
    private ContentItem? ToItem(ItemReply? item) =>
        item is not null && IsText(item.Id) && IsText(item.Title) && item.License is { } license && IsText(license.Name)
        && Uri.TryCreate(license.Url, UriKind.Absolute, out var licenseUrl) && licenseUrl.Scheme == Uri.UriSchemeHttps
            ? new ContentItem(
                item.Id!,
                item.Title!,
                new ContentLicense(license.Name!, licenseUrl),
                item.Year,
                item.Overview,
                item.Credit,
                item.DurationSeconds,
                AllowedUrl(item.PosterUrl),
                AllowedUrl(item.PageUrl))
            : null;

    private Uri? AllowedUrl(string? value) =>
        Uri.TryCreate(value, UriKind.Absolute, out var url) && _hosts.Allows(url) ? url : null;

    private static bool IsText(string? value) => !string.IsNullOrWhiteSpace(value);

    private async Task<T> CallAsync<T>(
        string function,
        string request,
        System.Text.Json.Serialization.Metadata.JsonTypeInfo<T> type,
        CancellationToken cancellationToken)
    {
        string output;
        try
        {
            output = await _instance.CallAsync(function, request, cancellationToken);
        }
        catch (ExtensionException exception)
        {
            var error = exception.Error == ExtensionError.Stopped
                ? ContentSourceError.Stopped
                : ContentSourceError.Failed;
            throw new ContentSourceException(error, exception.Message, exception);
        }

        try
        {
            return JsonSerializer.Deserialize(output, type) ?? throw new JsonException("The answer is null.");
        }
        catch (JsonException exception)
        {
            throw new ContentSourceException(
                ContentSourceError.InvalidResponse,
                $"{_instance.Manifest.Id} returned an invalid answer to {function}.",
                exception);
        }
    }

    [LoggerMessage(LogLevel.Warning, "Extension {Extension} listed an item without a title or a license: {Item}")]
    private partial void LogDropped(string extension, string? item);
}

internal sealed record ItemsRequest(string CollectionId, string? Cursor);

internal sealed record ResolveRequest(string ItemId);

internal sealed record CollectionsReply(IReadOnlyList<CollectionReply?> Collections);

internal sealed record CollectionReply(string? Id = null, string? Title = null, string? Description = null);

internal sealed record ItemsReply(IReadOnlyList<ItemReply?> Items, string? NextCursor = null);

internal sealed record ItemReply(
    string? Id = null,
    string? Title = null,
    LicenseReply? License = null,
    int? Year = null,
    string? Overview = null,
    string? Credit = null,
    int? DurationSeconds = null,
    string? PosterUrl = null,
    string? PageUrl = null);

internal sealed record LicenseReply(string? Name = null, string? Url = null);

internal sealed record ResolveReply(string? Url = null, string? MimeType = null);

[JsonSourceGenerationOptions(
    PropertyNamingPolicy = JsonKnownNamingPolicy.CamelCase,
    DefaultIgnoreCondition = JsonIgnoreCondition.WhenWritingNull,
    RespectNullableAnnotations = true,
    RespectRequiredConstructorParameters = true)]
[JsonSerializable(typeof(ItemsRequest))]
[JsonSerializable(typeof(ResolveRequest))]
[JsonSerializable(typeof(CollectionsReply))]
[JsonSerializable(typeof(ItemsReply))]
[JsonSerializable(typeof(ResolveReply))]
internal sealed partial class ContentJsonContext : JsonSerializerContext;
