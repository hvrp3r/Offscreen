using Microsoft.Extensions.Logging;
using Offscreen.Extensions.Runtime;

namespace Offscreen.Extensions.Tests;

public sealed class LoggingTests
{
    private static CancellationToken Cancellation => TestContext.Current.CancellationToken;

    [Fact]
    public async Task Call_ForwardsTheLogOfTheExtension()
    {
        var logger = new RecordingLogger();

        await RunAsync("héllo", logger);

        Assert.Equal(
            [LogLevel.Trace, LogLevel.Debug, LogLevel.Information, LogLevel.Warning, LogLevel.Error],
            logger.Entries.Select(entry => entry.Level));
        Assert.All(logger.Entries, entry => Assert.Equal("Extension org.example.test: héllo", entry.Text));
    }

    [Theory]
    [InlineData("one\r\ntw\u001b", "one  tw ")]
    [InlineData("abcdefghij", "abcdefgh…")]
    [InlineData("abcdefgé", "abcdefg…")]
    public async Task Call_KeepsAMessageOnOneBoundedLine(string message, string expected)
    {
        var logger = new RecordingLogger();

        await RunAsync(message, logger, new ExtensionLimits { LogMessageBytes = 8 });

        Assert.Equal($"Extension org.example.test: {expected}", logger.Entries[0].Text);
    }

    [Fact]
    public async Task Call_BoundsTheMessagesOfEachCall()
    {
        var logger = new RecordingLogger();
        using var host = new ExtensionHost(new ExtensionLimits { LogMessagesPerCall = 3 }, logger: logger);
        using var extension = host.Load(TestExtensions.Package("log"), []);

        await extension.CallAsync("run", "first", Cancellation);
        await extension.CallAsync("run", "second", Cancellation);

        Assert.Equal(8, logger.Entries.Count);
        Assert.Equal("Extension org.example.test wrote more than 3 messages in one call", logger.Entries[3].Text);
        Assert.Equal("Extension org.example.test: second", logger.Entries[4].Text);
    }

    private static async Task RunAsync(string message, RecordingLogger logger, ExtensionLimits? limits = null)
    {
        using var host = new ExtensionHost(limits, logger: logger);
        using var extension = host.Load(TestExtensions.Package("log"), []);
        await extension.CallAsync("run", message, Cancellation);
    }
}
