namespace Offscreen.Host;

internal static partial class HostLog
{
    [LoggerMessage(Level = LogLevel.Warning, Message = "The server could not be announced on the network.")]
    public static partial void AnnouncementFailed(this ILogger logger, Exception exception);

    [LoggerMessage(Level = LogLevel.Error, Message = "The content sources could not be indexed.")]
    public static partial void IndexingFailed(this ILogger logger, Exception exception);

    [LoggerMessage(Level = LogLevel.Information, Message = "Extension {Extension} {Version} loaded.")]
    public static partial void ExtensionLoaded(this ILogger logger, string extension, string version);

    [LoggerMessage(Level = LogLevel.Warning, Message = "The extension package {Path} could not be loaded.")]
    public static partial void ExtensionFailed(this ILogger logger, Exception exception, string path);

    [LoggerMessage(Level = LogLevel.Warning, Message = "The extension package {Path} is not a new content source.")]
    public static partial void ExtensionIgnored(this ILogger logger, string path);
}
