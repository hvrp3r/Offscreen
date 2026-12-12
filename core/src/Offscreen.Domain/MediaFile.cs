namespace Offscreen.Domain;

public sealed record MediaFile(
    long Id,
    long SourceId,
    string Path,
    long? Size,
    DateTime? ModifiedAt,
    DateTime ScannedAt);
