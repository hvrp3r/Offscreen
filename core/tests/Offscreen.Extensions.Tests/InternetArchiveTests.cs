using System.Net;
using Offscreen.Application.Content;
using Offscreen.Extensions.Content;
using Offscreen.Extensions.Packaging;

namespace Offscreen.Extensions.Tests;

// Runs the package that scripts/extensions.sh builds, against a fake Internet Archive.
public sealed class InternetArchiveTests
{
    private const string Search = """
        {"response":{"numFound":120,"docs":[
          {"identifier":"silent_one","title":"A Silent One","year":1922,"creator":["A Director","Another"],
           "description":"<p>Restored.</p>","licenseurl":"http://creativecommons.org/licenses/publicdomain/"},
          {"identifier":"too_recent","title":"Too Recent","year":1931,
           "licenseurl":"http://creativecommons.org/publicdomain/mark/1.0/"},
          {"identifier":"undated","title":"Undated","licenseurl":"http://creativecommons.org/publicdomain/mark/1.0/"},
          {"identifier":"restricted","title":"Restricted","year":1920,
           "licenseurl":"https://creativecommons.org/licenses/by-nc-nd/4.0/"},
          {"identifier":"unlicensed","title":"Unlicensed","year":1920}
        ]}}
        """;

    private const string Silent = """
        {"metadata":{"year":"1922","collection":["silent_films","moviesandfilms"],
          "licenseurl":"http://creativecommons.org/licenses/publicdomain/"},
         "files":[
          {"name":"cover.jpg","format":"JPEG"},
          {"name":"film_512kb.mp4","format":"512Kb MPEG4","size":"900"},
          {"name":"small.mp4","format":"h.264","size":"100"},
          {"name":"folder/the film.mp4","format":"h.264","size":"500"},
          {"name":"locked.mp4","format":"h.264","size":"9000","private":"true"}
        ]}
        """;

    private static CancellationToken Cancellation => TestContext.Current.CancellationToken;

    [Fact]
    public async Task ListCollections_OffersEveryCatalog()
    {
        using var catalog = Catalog.Load(_ => throw new InvalidOperationException("No request expected."));

        var collections = await catalog.Source.ListCollectionsAsync(Cancellation);

        Assert.Equal(["blender", "classics", "silent_films", "prelinger"], collections.Select(c => c.Id));
    }

    [Theory]
    [InlineData("blender", 7)]
    [InlineData("classics", 4)]
    public async Task ListItems_GivesEveryCuratedFilmALicense(string collection, int count)
    {
        using var catalog = Catalog.Load(_ => throw new InvalidOperationException("No request expected."));

        var page = await catalog.Source.ListItemsAsync(collection, cancellationToken: Cancellation);

        Assert.Equal(count, page.Items.Count);
        Assert.All(page.Items, item =>
        {
            Assert.Equal("creativecommons.org", item.License.Url.Host);
            Assert.NotNull(item.PosterUrl);
            Assert.NotNull(item.Credit);
        });
    }

    [Fact]
    public async Task ListItems_KeepsSearchedFilmsThatAreFreeToShow()
    {
        using var catalog = Catalog.Load(_ => FakeTransport.Ok(Search));

        var page = await catalog.Source.ListItemsAsync("silent_films", cancellationToken: Cancellation);

        var film = Assert.Single(page.Items);
        Assert.Equal("silent_one", film.Id);
        Assert.Equal("Public domain", film.License.Name);
        Assert.Equal(1922, film.Year);
        Assert.Equal("A Director", film.Credit);
        Assert.Equal("Restored.", film.Overview);
        Assert.Equal("2", page.NextCursor);
        var request = Assert.Single(catalog.Transport.Requests);
        Assert.Equal("archive.org", request.Host);
        Assert.Contains("collection:silent_films", Uri.UnescapeDataString(request.Query));
    }

    [Fact]
    public async Task ListItems_AsksForTheRequestedPage()
    {
        using var catalog = Catalog.Load(_ => FakeTransport.Ok("""{"response":{"numFound":60,"docs":[]}}"""));

        var page = await catalog.Source.ListItemsAsync("prelinger", "2", Cancellation);

        Assert.Null(page.NextCursor);
        Assert.Contains("page=2", catalog.Transport.Requests[0].Query);
    }

    [Fact]
    public async Task Resolve_GivesACuratedFilmWithoutAnyRequest()
    {
        using var catalog = Catalog.Load(_ => throw new InvalidOperationException("No request expected."));

        var media = await catalog.Source.ResolveAsync("BigBuckBunny_124", Cancellation);

        Assert.Equal(
            "https://archive.org/download/BigBuckBunny_124/Content/big_buck_bunny_720p_surround.mp4",
            media.Url.AbsoluteUri);
        Assert.Equal("video/mp4", media.MimeType);
    }

    [Fact]
    public async Task Resolve_PicksTheBestPublicVideoFile()
    {
        using var catalog = Catalog.Load(_ => FakeTransport.Ok(Silent));

        var media = await catalog.Source.ResolveAsync("silent_one", Cancellation);

        Assert.Equal("https://archive.org/download/silent_one/folder/the%20film.mp4", media.Url.AbsoluteUri);
        Assert.Equal("https://archive.org/metadata/silent_one", catalog.Transport.Requests[0].AbsoluteUri);
    }

    [Theory]
    [InlineData("\"1922\"", "\"1960\"")]
    [InlineData("\"silent_films\"", "\"opensource_movies\"")]
    [InlineData("licenses/publicdomain/", "licenses/by-nc/4.0/")]
    public async Task Resolve_RefusesAFilmOutsideTheCatalog(string field, string replacement)
    {
        using var catalog = Catalog.Load(_ => FakeTransport.Ok(Silent.Replace(field, replacement)));

        var exception = await Assert.ThrowsAsync<ContentSourceException>(
            () => catalog.Source.ResolveAsync("silent_one", Cancellation));

        Assert.Equal(ContentSourceError.Failed, exception.Error);
        Assert.Contains("not part of the catalog", exception.Message);
    }

    [Theory]
    [InlineData("../metadata")]
    [InlineData("a?b")]
    public async Task Resolve_RefusesAnIdentifierThatIsNotOne(string id)
    {
        using var catalog = Catalog.Load(_ => FakeTransport.Ok(Silent));

        await Assert.ThrowsAsync<ContentSourceException>(() => catalog.Source.ResolveAsync(id, Cancellation));

        Assert.Empty(catalog.Transport.Requests);
    }

    [Fact]
    public async Task ListItems_ReportsAnOutageAndKeepsWorking()
    {
        using var catalog = Catalog.Load(_ => new HttpResponseMessage(HttpStatusCode.ServiceUnavailable));

        var exception = await Assert.ThrowsAsync<ContentSourceException>(
            () => catalog.Source.ListItemsAsync("prelinger", cancellationToken: Cancellation));

        Assert.Equal(ContentSourceError.Failed, exception.Error);
        Assert.Contains("503", exception.Message);
        Assert.NotEmpty(await catalog.Source.ListCollectionsAsync(Cancellation));
    }

    private sealed class Catalog : IDisposable
    {
        private readonly ExtensionHost _host;

        private Catalog(FakeTransport transport, ExtensionPackage package)
        {
            Transport = transport;
            _host = new ExtensionHost(transport: transport);
            Source = new ContentSourceExtension(_host.Load(package, ["network"]));
        }

        public FakeTransport Transport { get; }

        public ContentSourceExtension Source { get; }

        public static Catalog Load(Func<Uri, HttpResponseMessage> answer)
        {
            var path = Path.Combine(Repository.Root, "extensions", "internet-archive", "dist", "internet-archive.offx");
            if (!File.Exists(path))
            {
                const string reason = "Build the package first: scripts/extensions.sh build";
                Assert.False(Environment.GetEnvironmentVariable("CI") is not null, reason);
                Assert.Skip(reason);
            }

            return new Catalog(new FakeTransport(answer), ExtensionPackage.Read(path));
        }

        public void Dispose()
        {
            Source.Dispose();
            _host.Dispose();
        }
    }
}
