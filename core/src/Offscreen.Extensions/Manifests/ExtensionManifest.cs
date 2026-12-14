using System.Globalization;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace Offscreen.Extensions.Manifests;

public sealed record ExtensionManifest
{
    public const int ApiMajor = 1;
    public const int ApiMinor = 0;

    public required string Id { get; init; }
    public required string Name { get; init; }
    public required string Version { get; init; }
    public required string ApiVersion { get; init; }
    public required string Author { get; init; }
    public required string Description { get; init; }
    public string? License { get; init; }
    public required IReadOnlyList<string> Types { get; init; }
    public required IReadOnlyList<string> Permissions { get; init; }

    // Source-generated deserialization assigns null to an absent property.
    public IReadOnlyList<string> Hosts { get; init => field = value ?? []; } = [];

    public static ExtensionManifest Parse(ReadOnlyMemory<byte> json)
    {
        JsonDocument document;
        try
        {
            document = JsonDocument.Parse(json, new JsonDocumentOptions { AllowDuplicateProperties = false });
        }
        catch (JsonException exception)
        {
            throw new ExtensionException(ExtensionError.InvalidPackage, "The manifest is not valid JSON.", exception);
        }

        using (document)
        {
            var errors = ManifestSchema.Validate(document.RootElement);
            if (errors.Count > 0)
            {
                throw new ExtensionException(ExtensionError.InvalidPackage, string.Join(' ', errors));
            }

            var manifest = document.RootElement.Deserialize(ManifestJsonContext.Default.ExtensionManifest)!;
            manifest.CheckApiVersion();
            if (manifest.Permissions.Contains(ExtensionPermissions.Network) != manifest.Hosts.Count > 0)
            {
                throw new ExtensionException(
                    ExtensionError.InvalidPackage, "The network permission and the hosts list go together.");
            }

            return manifest;
        }
    }

    private void CheckApiVersion()
    {
        var parts = ApiVersion[1..].Split('.');
        var major = int.Parse(parts[0], CultureInfo.InvariantCulture);
        var minor = int.Parse(parts[1], CultureInfo.InvariantCulture);
        if (major != ApiMajor || minor > ApiMinor)
        {
            throw new ExtensionException(
                ExtensionError.IncompatibleApi,
                $"{Id} needs extension API {ApiVersion}; this core provides {ApiMajor}.{ApiMinor}.");
        }
    }
}

[JsonSourceGenerationOptions(PropertyNamingPolicy = JsonKnownNamingPolicy.CamelCase)]
[JsonSerializable(typeof(ExtensionManifest))]
internal sealed partial class ManifestJsonContext : JsonSerializerContext;
