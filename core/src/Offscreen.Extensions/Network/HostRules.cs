namespace Offscreen.Extensions.Network;

// The hosts of a manifest, the only places an extension may reach.
internal sealed class HostRules(IReadOnlyList<string> hosts)
{
    public bool Allows(Uri url) =>
        url.IsAbsoluteUri
        && url.Scheme == Uri.UriSchemeHttps
        && url.IsDefaultPort
        && url.UserInfo.Length == 0
        && url.HostNameType == UriHostNameType.Dns
        && hosts.Any(rule => rule.StartsWith("*.", StringComparison.Ordinal)
            ? url.IdnHost.EndsWith(rule[1..], StringComparison.OrdinalIgnoreCase)
            : url.IdnHost.Equals(rule, StringComparison.OrdinalIgnoreCase));
}
