using Offscreen.Application.Content;
using Offscreen.Extensions.Content;

namespace Offscreen.Extensions.Tests;

// The fixture answers with what a careless or hostile source would send.
public sealed class ContentSourceTests : IDisposable
{
    private readonly ExtensionHost _host = new();
    private readonly ContentSourceExtension _source;

    public ContentSourceTests()
    {
        var manifest = TestExtensions.Manifest(permissions: ["network"], hosts: ["example.org"], type: "source");
        _source = new ContentSourceExtension(
            _host.Load(TestExtensions.Package("careless_source", manifest), ["network"]));
    }

    private static CancellationToken Cancellation => TestContext.Current.CancellationToken;

    public void Dispose()
    {
        _source.Dispose();
        _host.Dispose();
    }

    [Fact]
    public async Task ListCollections_DropsCollectionsWithoutAnId() =>
        Assert.Equal(["all"], (await _source.ListCollectionsAsync(Cancellation)).Select(c => c.Id));

    [Fact]
    public async Task ListItems_OnlyKeepsItemsWithALicense()
    {
        var page = await _source.ListItemsAsync("all", cancellationToken: Cancellation);

        var item = Assert.Single(page.Items);
        Assert.Equal("licensed", item.Id);
        Assert.Equal("CC BY 4.0", item.License.Name);
        Assert.Equal(new Uri("https://example.org/licensed"), item.PageUrl);
        Assert.Null(item.PosterUrl);
        Assert.Null(page.NextCursor);
    }

    [Fact]
    public async Task Resolve_RefusesAUrlOutsideTheDeclaredHosts()
    {
        var exception = await Assert.ThrowsAsync<ContentSourceException>(
            () => _source.ResolveAsync("licensed", Cancellation));

        Assert.Equal(ContentSourceError.InvalidResponse, exception.Error);
    }

    [Fact]
    public async Task Calls_RejectAnAnswerThatBreaksTheContract()
    {
        var manifest = TestExtensions.Manifest(type: "source");
        using var source = new ContentSourceExtension(
            _host.Load(TestExtensions.Package("empty_source", manifest), []));

        Func<Task>[] calls =
        [
            () => source.ListCollectionsAsync(Cancellation),
            () => source.ListItemsAsync("all", cancellationToken: Cancellation),
            () => source.ResolveAsync("film", Cancellation),
        ];
        foreach (var call in calls)
        {
            var exception = await Assert.ThrowsAsync<ContentSourceException>(call);
            Assert.Equal(ContentSourceError.InvalidResponse, exception.Error);
        }
    }

    [Fact]
    public void Constructor_RefusesAnExtensionThatIsNotASource()
    {
        using var instance = _host.Load(TestExtensions.Package("echo"), []);

        Assert.Throws<ExtensionException>(() => new ContentSourceExtension(instance));
    }
}
