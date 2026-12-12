namespace Offscreen.Application.Scanning;

public sealed record FileSnapshot(string Path, long Size, DateTime ModifiedAt);
