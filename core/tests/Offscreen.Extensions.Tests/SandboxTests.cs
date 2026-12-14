using System.Diagnostics;
using Offscreen.Extensions.Runtime;

namespace Offscreen.Extensions.Tests;

public sealed class SandboxTests
{
    private static CancellationToken Cancellation => TestContext.Current.CancellationToken;

    [Fact]
    public async Task Call_ReturnsTheOutput()
    {
        using var host = new ExtensionHost();
        using var extension = host.Load(TestExtensions.Package("echo"), []);

        Assert.Equal("héllo", await extension.CallAsync("run", "héllo", Cancellation));
        Assert.False(extension.IsStopped);
    }

    [Theory]
    [InlineData("loop", "timeout")]
    [InlineData("trap", "trap")]
    [InlineData("memory", "memory limit")]
    public async Task Call_StopsAFaultyExtension(string fixture, string reason)
    {
        using var host = new ExtensionHost(TestExtensions.ShortLimits);
        using var faulty = host.Load(TestExtensions.Package(fixture), []);
        using var healthy = host.Load(TestExtensions.Package("echo"), []);

        var exception = await Assert.ThrowsAsync<ExtensionException>(() => faulty.CallAsync("run", "", Cancellation));

        Assert.Equal(ExtensionError.Stopped, exception.Error);
        Assert.Contains(reason, exception.Message);
        Assert.True(faulty.IsStopped);
        var again = await Assert.ThrowsAsync<ExtensionException>(() => faulty.CallAsync("run", "", Cancellation));
        Assert.Equal(ExtensionError.Stopped, again.Error);
        Assert.Equal("still here", await healthy.CallAsync("run", "still here", Cancellation));
    }

    [Fact]
    public async Task Call_AbandonsAModuleThatSleepsInWasi()
    {
        using var host = new ExtensionHost(TestExtensions.ShortLimits);
        using var sleeping = host.Load(TestExtensions.Package("sleep"), []);
        using var healthy = host.Load(TestExtensions.Package("echo"), []);
        var elapsed = Stopwatch.StartNew();

        var call = sleeping.CallAsync("run", "", Cancellation);

        Assert.Equal("meanwhile", await healthy.CallAsync("run", "meanwhile", Cancellation));
        var exception = await Assert.ThrowsAsync<ExtensionException>(() => call);
        Assert.Equal(ExtensionError.Stopped, exception.Error);
        Assert.True(sleeping.IsStopped);
        Assert.True(elapsed.Elapsed < TimeSpan.FromSeconds(20), $"The call returned after {elapsed.Elapsed}.");
    }

    [Fact]
    public async Task Call_KeepsAnExtensionThatReportsAnError()
    {
        using var host = new ExtensionHost();
        using var extension = host.Load(TestExtensions.Package("error"), []);

        var exception = await Assert.ThrowsAsync<ExtensionException>(
            () => extension.CallAsync("run", "", Cancellation));

        Assert.Equal(ExtensionError.Failed, exception.Error);
        Assert.Equal("no", exception.Message);
        Assert.False(extension.IsStopped);
        Assert.Equal("", await extension.CallAsync("ping", "", Cancellation));
    }

    [Fact]
    public async Task Call_RefusesAnInputThatDoesNotFitUnderTheCeiling()
    {
        // Room for the module, but not for a megabyte of input.
        using var host = new ExtensionHost(new ExtensionLimits { MemoryBytes = 4 * 64 * 1024 });
        using var extension = host.Load(TestExtensions.Package("echo"), []);

        var exception = await Assert.ThrowsAsync<ExtensionException>(
            () => extension.CallAsync("run", new string('a', 1024 * 1024), Cancellation));

        Assert.Equal(ExtensionError.Failed, exception.Error);
        Assert.Equal("small", await extension.CallAsync("run", "small", Cancellation));
    }

    [Fact]
    public async Task Call_AnswersTheHttpFunctionOfExtismWithARefusal()
    {
        var transport = new FakeTransport(_ => FakeTransport.Ok("{}"));
        var logger = new RecordingLogger();
        using var host = new ExtensionHost(transport: transport, logger: logger);
        using var extension = host.Load(
            TestExtensions.Package(
                "extism_http", TestExtensions.Manifest(permissions: ["network"], hosts: ["example.org"])),
            ["network"]);

        var body = await extension.CallAsync("run", "", Cancellation);

        Assert.Contains("http_get", body);
        Assert.False(extension.IsStopped);
        Assert.Empty(transport.Requests);
        Assert.Contains("is refused", Assert.Single(logger.Entries).Text);
    }

    [Fact]
    public async Task Call_FailsWhenAnExtensionSetsAVariable()
    {
        using var host = new ExtensionHost();
        using var extension = host.Load(TestExtensions.Package("extism_var"), []);

        var exception = await Assert.ThrowsAsync<ExtensionException>(
            () => extension.CallAsync("run", "", Cancellation));

        Assert.Equal(ExtensionError.Failed, exception.Error);
        Assert.Contains("Var.set is refused", exception.Message);
        Assert.False(extension.IsStopped);
        Assert.Equal("", await extension.CallAsync("ping", "", Cancellation));
    }
}
