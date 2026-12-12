namespace Offscreen.Domain;

public sealed record Source(long Id, string Name, string Kind, string Uri, DateTime AddedAt);
