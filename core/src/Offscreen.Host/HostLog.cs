namespace Offscreen.Host;

internal static partial class HostLog
{
    [LoggerMessage(Level = LogLevel.Warning, Message = "The server could not be announced on the network.")]
    public static partial void AnnouncementFailed(this ILogger logger, Exception exception);
}
