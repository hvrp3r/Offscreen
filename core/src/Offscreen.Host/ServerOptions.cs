namespace Offscreen.Host;

public sealed class ServerOptions
{
    public const string Section = "Server";

    public int Port { get; set; } = 8420;

    public ListenMode Listen { get; set; } = ListenMode.Loopback;

    /// <summary>Set by a client that runs the core, so that it does not outlive the client.</summary>
    public bool StopOnInputClose { get; set; }
}

public enum ListenMode
{
    Loopback,
    Network,
}
