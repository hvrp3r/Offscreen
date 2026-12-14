namespace Offscreen.Api;

/// <param name="Local">Whether the caller runs on the same machine as the core.</param>
public sealed record HealthResponse(string Status, string Version, bool Local);
