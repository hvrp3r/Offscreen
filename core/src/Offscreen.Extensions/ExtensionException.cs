namespace Offscreen.Extensions;

public enum ExtensionError
{
    InvalidPackage,
    IncompatibleApi,
    PermissionDenied,

    // The extension reported a failure and can be called again.
    Failed,

    // The extension trapped or exceeded a limit and was unloaded.
    Stopped,
}

public sealed class ExtensionException : Exception
{
    public ExtensionException(ExtensionError error, string message, Exception? innerException = null)
        : base(message, innerException) => Error = error;

    public ExtensionError Error { get; }
}
