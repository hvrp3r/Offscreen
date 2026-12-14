namespace Offscreen.Domain;

public sealed record Device(string Id, string Name, string Platform, DateTime PairedAt, DateTime? LastSeenAt);
