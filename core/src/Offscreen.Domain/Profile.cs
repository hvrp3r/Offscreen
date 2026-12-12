namespace Offscreen.Domain;

public sealed record Profile(long Id, string Name, string? Avatar, bool IsChild, DateTime CreatedAt);

public sealed record Progress(long ProfileId, long FileId, long PositionMs, bool Completed, DateTime UpdatedAt);
