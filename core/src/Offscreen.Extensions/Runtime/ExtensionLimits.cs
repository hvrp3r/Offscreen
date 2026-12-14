namespace Offscreen.Extensions.Runtime;

public sealed record ExtensionLimits
{
    public TimeSpan CallTimeout { get; init; } = TimeSpan.FromSeconds(30);

    public int MemoryBytes { get; init; } = 64 * 1024 * 1024;

    public TimeSpan RequestTimeout { get; init; } = TimeSpan.FromSeconds(10);

    public int RequestsPerCall { get; init; } = 10;

    public int ResponseBytes { get; init; } = 4 * 1024 * 1024;

    public int LogMessagesPerCall { get; init; } = 100;

    public int LogMessageBytes { get; init; } = 4 * 1024;
}
