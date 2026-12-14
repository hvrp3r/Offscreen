namespace Offscreen.Application.Pairing;

/// <param name="Fingerprint">SHA-256 of the certificate, null when the core does not listen on the network.</param>
/// <param name="Addresses">The addresses of this machine on the network, which change over time.</param>
public sealed record ServerInfo(
    string Id, string Name, int SecurePort, string? Fingerprint, bool WebAdmin, Func<IReadOnlyList<string>> Addresses)
{
    public bool Shared => Fingerprint is not null;

    /// <summary>The part of the fingerprint short enough for a person to compare between two screens.</summary>
    public string? SecurityCode => Fingerprint is null
        ? null
        : string.Join(' ', Fingerprint[..16].ToUpperInvariant().Chunk(4).Select(group => new string(group)));
}
