using Net.Codecrete.QrCodeGenerator;
using Offscreen.Application.Pairing;

namespace Offscreen.Api;

/// <param name="Link">What the QR code contains: all a device needs to pair.</param>
/// <param name="Qr">The modules of the QR code, one string of 0 and 1 per row.</param>
public sealed record PairingCodeResponse(string Code, int ExpiresInSeconds, string Link, IReadOnlyList<string> Qr);

public sealed record PairingStatusResponse(
    bool Shared, int Port, IReadOnlyList<string> Addresses, string? SecurityCode, PairingCodeResponse? Code);

/// <summary>What a screen shows to let a device pair.</summary>
public sealed class PairingInvitations(ServerInfo server, PairingCodes codes)
{
    public PairingStatusResponse Status()
    {
        var addresses = server.Shared ? server.Addresses() : [];
        return new PairingStatusResponse(
            server.Shared, server.SecurePort, addresses, server.SecurityCode,
            server.Shared && codes.Current() is { } code ? Describe(code, addresses) : null);
    }

    private PairingCodeResponse Describe(PairingCode code, IReadOnlyList<string> addresses)
    {
        var link = $"offscreen://pair?name={Uri.EscapeDataString(server.Name)}&port={server.SecurePort}"
            + $"&fp={server.Fingerprint}&code={code.Value}"
            + string.Concat(addresses.Select(address => $"&host={Uri.EscapeDataString(address)}"));

        var qr = QrCode.EncodeText(link, QrCode.Ecc.Medium);
        var rows = Enumerable.Range(0, qr.Size)
            .Select(y => string.Create(qr.Size, y, (row, line) =>
            {
                for (var x = 0; x < row.Length; x++) row[x] = qr.GetModule(x, line) ? '1' : '0';
            }))
            .ToList();

        return new PairingCodeResponse(code.Value, (int)Math.Ceiling(code.ExpiresIn.TotalSeconds), link, rows);
    }
}
