namespace Offscreen.Extensions.Tests;

public sealed class PermissionTests
{
    private static readonly string Requesting =
        TestExtensions.Manifest(permissions: ["network"], hosts: ["example.org"]);

    [Fact]
    public async Task Load_LinksTheFunctionsOfAGrantedPermission()
    {
        using var host = new ExtensionHost(transport: new FakeTransport(_ => FakeTransport.Ok("answer")));
        using var extension = host.Load(TestExtensions.Package("fetch", Requesting), ["network"]);

        var reply = await extension.CallAsync(
            "run", """{"url":"https://example.org/"}""", TestContext.Current.CancellationToken);

        Assert.Equal("""{"status":200,"body":"answer"}""", reply);
    }

    [Fact]
    public void Load_RefusesAPermissionTheUserDidNotGrant() => AssertDenied(Requesting, []);

    [Fact]
    public void Load_RefusesAPermissionTheManifestDoesNotRequest() =>
        AssertDenied(TestExtensions.Manifest(), ["network"]);

    private static void AssertDenied(string manifest, string[] granted)
    {
        using var host = new ExtensionHost();

        var exception = Assert.Throws<ExtensionException>(
            () => host.Load(TestExtensions.Package("fetch", manifest), granted));

        Assert.Equal(ExtensionError.PermissionDenied, exception.Error);
        Assert.Contains("network", exception.Message);
    }
}
