using Offscreen.Application.Content;
using Offscreen.Extensions;
using Offscreen.Extensions.Content;
using Offscreen.Extensions.Packaging;

namespace Offscreen.Host;

internal static class BundledExtensions
{
    // A package that cannot be loaded is logged and left out: it must not stop the core.
    public static ContentSources LoadContentSources(
        ExtensionOptions options, ExtensionHost host, ILoggerFactory loggers)
    {
        var logger = loggers.CreateLogger(typeof(BundledExtensions));
        var directory = options.Directory ?? Path.Combine(AppContext.BaseDirectory, "extensions");
        var sources = new List<ContentSourceRegistration>();
        var packages = System.IO.Directory.Exists(directory)
            ? System.IO.Directory.GetFiles(directory, "*.offx").Order(StringComparer.Ordinal)
            : Enumerable.Empty<string>();

        foreach (var path in packages)
        {
            try
            {
                var package = ExtensionPackage.Read(path);
                var manifest = package.Manifest;
                if (!manifest.Types.Contains(ContentSourceExtension.Type)
                    || sources.Any(source => source.Id == manifest.Id))
                {
                    logger.ExtensionIgnored(path);
                    continue;
                }

                var source = Load(host, package, options.Grants.GetValueOrDefault(manifest.Id, []), loggers);
                sources.Add(new ContentSourceRegistration(manifest.Id, manifest.Name, source));
                logger.ExtensionLoaded(manifest.Id, manifest.Version);
            }
            // The native runtime is missing when the Visual C++ library is not installed.
            catch (Exception exception) when (exception is ExtensionException
                or IOException or UnauthorizedAccessException or DllNotFoundException)
            {
                logger.ExtensionFailed(exception, path);
            }
        }

        return new ContentSources(sources);
    }

    private static ContentSourceExtension Load(
        ExtensionHost host, ExtensionPackage package, string[] granted, ILoggerFactory loggers)
    {
        var instance = host.Load(package, granted);
        try
        {
            return new ContentSourceExtension(instance, loggers.CreateLogger<ContentSourceExtension>());
        }
        catch (ExtensionException)
        {
            instance.Dispose();
            throw;
        }
    }
}
