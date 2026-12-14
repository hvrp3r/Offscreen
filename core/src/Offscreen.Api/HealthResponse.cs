namespace Offscreen.Api;

/// <param name="Local">Whether the caller is on the machine of the core, which some operations require.</param>
/// <param name="Authorized">Whether the caller may use the core: it is local or paired.</param>
public sealed record HealthResponse(
    string Status, string Version, bool Local, bool Authorized, string Id, string Name);
