using System.Net;
using System.Text.Json;
using Offscreen.Extensions.Network;
using Offscreen.Extensions.Runtime;

namespace Offscreen.Extensions.Tests;

public sealed class NetworkTests
{
    private static readonly string Manifest =
        TestExtensions.Manifest(permissions: ["network"], hosts: ["example.org", "*.cdn.example.org"]);

    [Theory]
    [InlineData("https://example.org/a")]
    [InlineData("https://EXAMPLE.org:443/a")]
    [InlineData("https://eu.cdn.example.org/a")]
    public async Task Get_ReachesAListedHost(string url)
    {
        var (reply, transport) = await GetAsync(url, _ => FakeTransport.Ok("body"));

        Assert.Equal("body", reply.GetProperty("body").GetString());
        Assert.Single(transport.Requests);
    }

    [Theory]
    [InlineData("http://example.org/")]
    [InlineData("https://example.org:8420/")]
    [InlineData("https://user@example.org/")]
    [InlineData("https://other.org/")]
    [InlineData("https://sub.example.org/")]
    [InlineData("https://cdn.example.org/")]
    [InlineData("https://eu.cdn.example.org.other.org/")]
    [InlineData("https://127.0.0.1/")]
    [InlineData("https://[::1]/")]
    [InlineData("file:///etc/passwd")]
    [InlineData("/relative")]
    public async Task Get_RefusesAnythingElse(string url)
    {
        var (reply, transport) = await GetAsync(url, _ => FakeTransport.Ok("body"));

        Assert.True(reply.TryGetProperty("error", out _), reply.GetRawText());
        Assert.Empty(transport.Requests);
    }

    [Fact]
    public async Task Get_FollowsARedirectToAListedHost()
    {
        var (reply, transport) = await GetAsync(
            "https://example.org/start",
            url => url.AbsolutePath == "/start" ? FakeTransport.Redirect("/end") : FakeTransport.Ok(url.AbsolutePath));

        Assert.Equal("/end", reply.GetProperty("body").GetString());
        Assert.Equal(2, transport.Requests.Count);
    }

    [Fact]
    public async Task Get_RefusesARedirectToAnotherHost()
    {
        var (reply, transport) = await GetAsync(
            "https://example.org/", _ => FakeTransport.Redirect("https://other.org/"));

        Assert.Contains("not an allowed host", reply.GetProperty("error").GetString());
        Assert.Single(transport.Requests);
    }

    [Fact]
    public async Task Get_RefusesALargeResponse()
    {
        var (reply, _) = await GetAsync(
            "https://example.org/",
            _ => FakeTransport.Ok(new string('a', 2000)),
            new ExtensionLimits { ResponseBytes = 1000 });

        Assert.Contains("larger than", reply.GetProperty("error").GetString());
    }

    [Fact]
    public async Task Get_ReportsAFailedConnection()
    {
        var (reply, _) = await GetAsync(
            "https://example.org/", _ => throw new HttpRequestException("Connection refused."));

        Assert.Equal("Connection refused.", reply.GetProperty("error").GetString());
    }

    [Theory]
    [InlineData("93.184.215.14", true)]
    [InlineData("2606:2800:21f:cb07:6820:80da:af6b:8b2c", true)]
    [InlineData("127.0.0.1", false)]
    [InlineData("10.0.0.1", false)]
    [InlineData("172.31.255.255", false)]
    [InlineData("192.168.1.1", false)]
    [InlineData("169.254.169.254", false)]
    [InlineData("100.64.0.1", false)]
    [InlineData("0.0.0.0", false)]
    [InlineData("224.0.0.251", false)]
    [InlineData("255.255.255.255", false)]
    [InlineData("::", false)]
    [InlineData("::1", false)]
    [InlineData("::ffff:192.168.1.1", false)]
    [InlineData("fe80::1", false)]
    [InlineData("fd00::1", false)]
    [InlineData("ff02::fb", false)]
    [InlineData("2002:c0a8:101::1", false)]
    [InlineData("64:ff9b::c0a8:101", false)]
    public void IsPublic_ExcludesLocalAddresses(string address, bool expected) =>
        Assert.Equal(expected, PublicNetwork.IsPublic(IPAddress.Parse(address)));

    [Fact]
    public async Task Handler_RefusesANameThatPointsToThisMachine()
    {
        using var client = new HttpClient(PublicNetwork.CreateHandler());

        var exception = await Assert.ThrowsAsync<HttpRequestException>(
            () => client.GetAsync("http://localhost:9/", TestContext.Current.CancellationToken));

        Assert.Contains("no public address", exception.ToString());
    }

    private static async Task<(JsonElement Reply, FakeTransport Transport)> GetAsync(
        string url, Func<Uri, HttpResponseMessage> answer, ExtensionLimits? limits = null)
    {
        var transport = new FakeTransport(answer);
        using var host = new ExtensionHost(limits, transport);
        using var extension = host.Load(TestExtensions.Package("fetch", Manifest), ["network"]);
        var reply = await extension.CallAsync(
            "run", JsonSerializer.Serialize(new { url }), TestContext.Current.CancellationToken);
        using var document = JsonDocument.Parse(reply);
        return (document.RootElement.Clone(), transport);
    }
}
