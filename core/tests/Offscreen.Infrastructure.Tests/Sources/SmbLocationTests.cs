using Offscreen.Application.Sources;
using Offscreen.Infrastructure.Sources;

namespace Offscreen.Infrastructure.Tests.Sources;

public sealed class SmbLocationTests
{
    [Theory]
    [InlineData("smb://nas/media", "nas", 445, "media", "")]
    [InlineData("SMB://nas/media/", "nas", 445, "media", "")]
    [InlineData("smb://192.168.1.10:1445/media/Films/4K", "192.168.1.10", 1445, "media", "Films/4K")]
    [InlineData(@"smb://nas\media\My Films #1", "nas", 445, "media", "My Films #1")]
    public void Parse_SplitsAddress(string uri, string host, int port, string share, string root)
    {
        Assert.Equal(new SmbLocation(host, port, share, root), SmbLocation.Parse(uri));
    }

    [Theory]
    [InlineData("nas", "nas", 445)]
    [InlineData(" smb://NAS/ ", "nas", 445)]
    [InlineData(@"\\192.168.1.10", "192.168.1.10", 445)]
    [InlineData("nas:1445", "nas", 1445)]
    public void ParseHost_AcceptsWaysOfWritingAHost(string input, string host, int port)
    {
        Assert.Equal((host, port), SmbLocation.ParseHost(input));
    }

    [Theory]
    [InlineData("/home/media")]
    [InlineData("smb://nas")]
    [InlineData("smb://user:password@nas/media")]
    [InlineData("smb://nas/media/../private")]
    public void Parse_RejectsInvalidAddress(string uri)
    {
        var exception = Assert.Throws<SourceException>(() => SmbLocation.Parse(uri));

        Assert.Equal(SourceError.InvalidUri, exception.Error);
    }
}
