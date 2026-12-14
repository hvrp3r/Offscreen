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

        if (parts[0].Contains('@', StringComparison.Ordinal))
        {
            throw new SourceException(SourceError.InvalidUri, "Credentials must not be part of the address.");
        }

        if (!Uri.TryCreate(Scheme + parts[0], UriKind.Absolute, out var authority) || authority.Host.Length == 0)
        {
            throw Invalid();
        }

        return new SmbLocation(
            authority.Host,
            authority.Port > 0 ? authority.Port : DefaultPort,
            parts[1],
            string.Join('/', parts[2..]));
    }

    public override string ToString()
    {
        var port = Port == DefaultPort ? "" : $":{Port}";
        var root = Root.Length == 0 ? "" : $"/{Root}";
        return $"{Scheme}{Host}{port}/{Share}{root}";
    }

    private static SourceException Invalid() =>
        new(SourceError.InvalidUri, "Expected an address like smb://host/share/folder.");
}
