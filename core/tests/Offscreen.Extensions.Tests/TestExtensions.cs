using System.IO.Compression;
using System.Net;
using System.Text;
using System.Text.Json;
using Microsoft.Extensions.Logging;
using Offscreen.Extensions.Packaging;
using Offscreen.Extensions.Runtime;

namespace Offscreen.Extensions.Tests;

internal static class TestExtensions
{
    public static readonly ExtensionLimits ShortLimits = new() { CallTimeout = TimeSpan.FromMilliseconds(500) };

    public static byte[] Fixture(string name) =>
        File.ReadAllBytes(Path.Combine(AppContext.BaseDirectory, "Fixtures", $"{name}.wasm"));

    public static string Manifest(string[]? permissions = null, string[]? hosts = null, string type = "service") =>
        JsonSerializer.Serialize(new Dictionary<string, object?>
        {
            ["id"] = "org.example.test",
            ["name"] = "Test",
            ["version"] = "1.0.0",
            ["apiVersion"] = "^1.0",
            ["author"] = "Tests",
            ["description"] = "A test extension.",
            ["types"] = new[] { type },
            ["permissions"] = permissions ?? [],
            ["hosts"] = hosts,
        }.Where(field => field.Value is not null).ToDictionary());

    public static MemoryStream Zip(params (string Name, byte[] Content)[] entries)
    {
        var stream = new MemoryStream();
        using (var zip = new ZipArchive(stream, ZipArchiveMode.Create, leaveOpen: true))
        {
            foreach (var (name, content) in entries)
            {
                using var entry = zip.CreateEntry(name).Open();
                entry.Write(content);
            }
        }

        stream.Position = 0;
        return stream;
    }

    public static ExtensionPackage Package(string fixture, string? manifest = null) => ExtensionPackage.Read(
        Zip(("manifest.json", Encoding.UTF8.GetBytes(manifest ?? Manifest())), ("plugin.wasm", Fixture(fixture))));
}

internal sealed class RecordingLogger : ILogger<ExtensionHost>
{
    public List<(LogLevel Level, string Text)> Entries { get; } = [];

    public IDisposable? BeginScope<TState>(TState state)
        where TState : notnull => null;

    public bool IsEnabled(LogLevel logLevel) => true;

    public void Log<TState>(
        LogLevel logLevel,
        EventId eventId,
        TState state,
        Exception? exception,
        Func<TState, Exception?, string> formatter) => Entries.Add((logLevel, formatter(state, exception)));
}

// Answers from memory: no test reaches the network.
internal sealed class FakeTransport(Func<Uri, HttpResponseMessage> answer) : HttpMessageHandler
{
    public List<Uri> Requests { get; } = [];

    public static HttpResponseMessage Ok(string body) =>
        new(HttpStatusCode.OK) { Content = new StringContent(body) };

    public static HttpResponseMessage Redirect(string location) =>
        new(HttpStatusCode.Found) { Headers = { Location = new Uri(location, UriKind.RelativeOrAbsolute) } };

    protected override Task<HttpResponseMessage> SendAsync(
        HttpRequestMessage request, CancellationToken cancellationToken)
    {
        Requests.Add(request.RequestUri!);
        return Task.FromResult(answer(request.RequestUri!));
    }
}
