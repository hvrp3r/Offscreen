namespace Offscreen.Application.Sources;

public enum SourceError
{
    InvalidUri,
    Unreachable,
    AccessDenied,
    NotFound,
}

public sealed class SourceException : Exception
{
    public SourceException(SourceError error, string message, Exception? innerException = null)
        : base(message, innerException) => Error = error;

    public SourceError Error { get; }
}
