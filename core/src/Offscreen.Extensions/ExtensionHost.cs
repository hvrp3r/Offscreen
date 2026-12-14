using System.Text.RegularExpressions;
using Extism.Sdk;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Logging.Abstractions;
using Offscreen.Extensions.Network;
using Offscreen.Extensions.Packaging;
using Offscreen.Extensions.Runtime;
using Manifest = Extism.Sdk.Manifest;

namespace Offscreen.Extensions;

public sealed partial class ExtensionHost : IDisposable
{
    private const int PageSize = 64 * 1024;

    private readonly ExtensionLimits _limits;
    private readonly HttpClient _client;
    private readonly ILogger _logger;

    // The transport replaces the network, which tests must not reach.
    public ExtensionHost(
        ExtensionLimits? limits = null, HttpMessageHandler? transport = null, ILogger<ExtensionHost>? logger = null)
    {
        _limits = limits ?? new ExtensionLimits();
        _logger = logger ?? NullLogger<ExtensionHost>.Instance;
        _client = new HttpClient(transport ?? PublicNetwork.CreateHandler())
        {
            // Each request carries its own deadline.
            Timeout = Timeout.InfiniteTimeSpan,
        };
        _client.DefaultRequestHeaders.UserAgent.ParseAdd($"Offscreen/{CoreVersion()}");
    }

    public ExtensionInstance Load(ExtensionPackage package, IReadOnlyCollection<string> granted)
    {
        var manifest = package.Manifest;
        var permissions = manifest.Permissions.Intersect(granted, StringComparer.Ordinal)
            .ToHashSet(StringComparer.Ordinal);
        var gateway = new HttpGateway(_client, new HostRules(manifest.Hosts), _limits);
        var imports = new SandboxImports(manifest.Id, _limits, _logger);
        HostFunction[] functions = [.. imports.Link(), .. HostFunctions.Link(permissions, gateway)];

        // Were a replaced function of Extism linked again, it would still refuse: no host is listed,
        // and variables have no room.
        var sandbox = new Manifest(new ByteArrayWasmSource(package.Module, "main"))
        {
            Timeout = _limits.CallTimeout,
            MemoryOptions = new MemoryOptions
            {
                MaxPages = _limits.MemoryBytes / PageSize,
                MaxHttpResponseBytes = 0,
                MaxVarBytes = 0,
            },
        };

        try
        {
            var plugin = new Plugin(sandbox, functions, withWasi: true);
            return new ExtensionInstance(manifest, plugin, functions, gateway, imports, _limits, _logger);
        }
        catch (ExtismException exception)
        {
            foreach (var function in functions)
            {
                function.Dispose();
            }

            throw LoadError(manifest.Id, exception);
        }
    }

    public void Dispose() => _client.Dispose();

    private static ExtensionException LoadError(string id, ExtismException exception)
    {
        var missing = MissingImport().Match(exception.Message);
        if (missing.Success && HostFunctions.PermissionFor(missing.Groups[1].Value) is { } permission)
        {
            return new ExtensionException(
                ExtensionError.PermissionDenied, $"{id} needs the {permission} permission.", exception);
        }

        return new ExtensionException(
            ExtensionError.InvalidPackage, $"{id} cannot be loaded: {exception.Message}", exception);
    }

    private static string CoreVersion() =>
        typeof(ExtensionHost).Assembly.GetName().Version?.ToString(3) ?? "0";

    [GeneratedRegex("unknown import: `extism:host/user::([^`]+)`")]
    private static partial Regex MissingImport();
}
