namespace Offscreen.Application.Content;

public enum ContentSourceError
{
    // The source reported a failure and can be called again.
    Failed,

    // The source crashed or exceeded a limit and no longer answers.
    Stopped,

    // The source answered something the contract does not allow.
    InvalidResponse,
}

public sealed class ContentSourceException : Exception
{
    public ContentSourceException(ContentSourceError error, string message, Exception? innerException = null)
        : base(message, innerException) => Error = error;

    public ContentSourceError Error { get; }
}
