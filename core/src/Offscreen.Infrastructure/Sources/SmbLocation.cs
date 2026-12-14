using Offscreen.Application.Sources;

namespace Offscreen.Infrastructure.Sources;

public sealed record SmbLocation(string Host, int Port, string Share, string Root)
{
    public const int DefaultPort = 445;
    private const string Scheme = "smb://";

    // Not parsed with Uri: '#' and '?' are valid in file and folder names.
    public static SmbLocation Parse(string uri)
    {
        ArgumentNullException.ThrowIfNull(uri);
        var value = uri.Trim().Replace('\\', '/');
        if (!value.StartsWith(Scheme, StringComparison.OrdinalIgnoreCase)) throw Invalid();

        var parts = value[Scheme.Length..].Split('/', StringSplitOptions.RemoveEmptyEntries);
        if (parts.Length < 2 || parts.Any(p => p is "." or "..")) throw Invalid();

        var (host, port) = ParseAuthority(parts[0]);
        return new SmbLocation(host, port, parts[1], string.Join('/', parts[2..]));
    }

    public static (string Host, int Port) ParseHost(string? host)
    {
        var value = (host ?? "").Trim().Replace('\\', '/');
        if (value.StartsWith(Scheme, StringComparison.OrdinalIgnoreCase)) value = value[Scheme.Length..];
        value = value.Trim('/');
        if (value.Length == 0 || value.IndexOfAny(['/', '?', '#']) >= 0) throw InvalidHost();

        return ParseAuthority(value);
    }

    public static string HostAddress(string host, int port) =>
        port == DefaultPort ? $"{Scheme}{host}" : $"{Scheme}{host}:{port}";

    public override string ToString()
    {
        var root = Root.Length == 0 ? "" : $"/{Root}";
        return $"{HostAddress(Host, Port)}/{Share}{root}";
    }

    private static (string Host, int Port) ParseAuthority(string value)
    {
        if (value.Contains('@', StringComparison.Ordinal))
        {
            throw new SourceException(SourceError.InvalidUri, "Credentials must not be part of the address.");
        }

        if (!Uri.TryCreate(Scheme + value, UriKind.Absolute, out var authority) || authority.Host.Length == 0)
        {
            throw InvalidHost();
        }

        return (authority.Host, authority.Port > 0 ? authority.Port : DefaultPort);
    }

    private static SourceException Invalid() =>
        new(SourceError.InvalidUri, "Expected an address like smb://host/share/folder.");

    private static SourceException InvalidHost() =>
        new(SourceError.InvalidUri, "Expected a host name or address, with an optional port.");
}
