namespace Offscreen.Host;

public sealed class ServerOptions
{
    public const string Section = "Server";

    /// <summary>The plain HTTP port, which only this machine can reach.</summary>
    public int Port { get; set; } = 8420;

    /// <summary>The HTTPS port, open on the network when <see cref="Listen"/> says so.</summary>
    public int SecurePort { get; set; } = 8421;

    /// <summary>What devices show for this server, the machine name by default.</summary>
    public string? Name { get; set; }

    /// <summary>The web page that pairs devices, for a server without a screen.</summary>
    public bool WebAdmin { get; set; } = true;

    /// <summary>Announces a shared server on the local network.</summary>
    public bool Discovery { get; set; } = true;

    public ListenMode Listen { get; set; } = ListenMode.Loopback;

    /// <summary>Set by a client that runs the core, so that it does not outlive the client.</summary>
    public bool StopOnInputClose { get; set; }
}

public enum ListenMode
{
    Loopback,
    Network,
}
