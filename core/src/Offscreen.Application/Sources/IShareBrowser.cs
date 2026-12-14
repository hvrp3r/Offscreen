namespace Offscreen.Application.Sources;

public interface IShareBrowser
{
    ShareList ListShares(string host, SourceCredentials? credentials);
}

// The address is the normalized form of the host, to which a share name can be appended.
public sealed record ShareList(string Address, IReadOnlyList<string> Shares);
