using System.Globalization;
using System.Text;
using Microsoft.Extensions.Logging.Abstractions;
using Offscreen.Application.Scanning;
using Offscreen.Application.Sources;
using Offscreen.Domain;
using Offscreen.Infrastructure.Persistence;
using Offscreen.Infrastructure.Secrets;
using Offscreen.Infrastructure.Sources;

namespace Offscreen.Infrastructure.Tests.Sources;

public sealed class SmbSourceProviderTests : IClassFixture<SambaFixture>, IDisposable
{
    private static readonly SourceCredentials Credentials = new("tester", "sample-password");

    private readonly SambaFixture _samba;
    private readonly string _directory = Directory.CreateTempSubdirectory("offscreen-smb-").FullName;
    private readonly EncryptedSecretStore _secrets;
    private readonly SmbSourceProvider _provider;

    public SmbSourceProviderTests(SambaFixture samba)
    {
        _samba = samba;
        _secrets = new EncryptedSecretStore(_directory);
        _provider = new SmbSourceProvider(_secrets);
    }

    public void Dispose()
    {
        Microsoft.Data.Sqlite.SqliteConnection.ClearAllPools();
        Directory.Delete(_directory, recursive: true);
    }

    [Fact]
    public void Probe_AcceptsValidCredentials()
    {
        Assert.SkipWhen(_samba.Unavailable is not null, _samba.Unavailable ?? "");

        _provider.Probe(_samba.Uri, Credentials);
    }

    [Theory]
    [InlineData("", "tester", "wrong", SourceError.AccessDenied)]
    [InlineData("/Missing", "tester", "sample-password", SourceError.NotFound)]
    public void Probe_ReportsFailure(string suffix, string username, string password, SourceError expected)
    {
        Assert.SkipWhen(_samba.Unavailable is not null, _samba.Unavailable ?? "");

        var exception = Assert.Throws<SourceException>(
            () => _provider.Probe(_samba.Uri + suffix, new SourceCredentials(username, password)));

        Assert.Equal(expected, exception.Error);
    }

    [Fact]
    public void Probe_ReportsUnreachableHost()
    {
        var exception = Assert.Throws<SourceException>(() => _provider.Probe("smb://127.0.0.1:1/media", null));

        Assert.Equal(SourceError.Unreachable, exception.Error);
    }

    [Fact]
    public void ListShares_ReturnsDiskSharesAndTheHostAddress()
    {
        Assert.SkipWhen(_samba.Unavailable is not null, _samba.Unavailable ?? "");
        var host = new Uri(_samba.Uri).Authority;

        var list = _provider.ListShares($@"\\{host}\", Credentials);

        Assert.Equal($"smb://{host}", list.Address);
        Assert.Equal(["media"], list.Shares);
    }

    [Theory]
    [InlineData(null, "tester", "wrong", SourceError.AccessDenied)]
    [InlineData("127.0.0.1:1", "tester", "sample-password", SourceError.Unreachable)]
    [InlineData("nas/media", "tester", "sample-password", SourceError.InvalidUri)]
    public void ListShares_ReportsFailure(string? host, string username, string password, SourceError expected)
    {
        Assert.SkipWhen(_samba.Unavailable is not null, _samba.Unavailable ?? "");

        var exception = Assert.Throws<SourceException>(() => _provider.ListShares(
            host ?? new Uri(_samba.Uri).Authority, new SourceCredentials(username, password)));

        Assert.Equal(expected, exception.Error);
    }

    [Fact]
    public void Enumerate_ListsMediaInSubfolders()
    {
        Assert.SkipWhen(_samba.Unavailable is not null, _samba.Unavailable ?? "");
        var source = Source(_samba.Uri);

        var paths = _provider.Enumerate(source).Select(f => f.Path).Order(StringComparer.Ordinal).ToList();

        Assert.Equal(
            [$"{source.Uri}/Movies/Sintel (2010)/Sintel (2010).mkv", $"{source.Uri}/Music/Artist/Album/01 - Track #1.mp3"],
            paths);
    }

    [Fact]
    public void Open_ReadsAndSeeks()
    {
        Assert.SkipWhen(_samba.Unavailable is not null, _samba.Unavailable ?? "");
        var source = Source(_samba.Uri + "/Movies");
        var expected = Encoding.ASCII.GetBytes(
            string.Concat(Enumerable.Range(1, 40000).Select(i => i.ToString(CultureInfo.InvariantCulture) + "\n")));

        using var stream = _provider.Open(source, $"{source.Uri}/Sintel (2010)/Sintel (2010).mkv");
        using var content = new MemoryStream();
        stream.CopyTo(content);

        Assert.Equal(expected.Length, stream.Length);
        Assert.Equal(expected, content.ToArray());

        stream.Position = 150_000;
        var slice = new byte[100];
        stream.ReadExactly(slice);
        Assert.Equal(expected[150_000..150_100], slice);
    }

    [Fact]
    public void Scan_FillsTheLibrary()
    {
        Assert.SkipWhen(_samba.Unavailable is not null, _samba.Unavailable ?? "");
        using var db = new OffscreenDb(Path.Combine(_directory, "offscreen.db"));
        using (var connection = db.OpenConnection())
        {
            Migrator.Apply(connection);
        }
        var store = new LibraryStore(db);
        var source = store.AddSource("nas", "smb", _samba.Uri);
        Credentials.Save(_secrets, source.Id);
        var scanner = new Scanner(new SourceProviders([_provider]), store, NullLogger<Scanner>.Instance);

        var first = scanner.Scan(source.Id);
        var second = scanner.Scan(source.Id);

        Assert.Equal(2, first.Added);
        Assert.Equal(new ScanResult(0, 0, 0, 0), second);
        using var query = db.OpenConnection();
        using var command = query.CreateCommand();
        command.CommandText = "SELECT title FROM movies;";
        Assert.Equal("Sintel", command.ExecuteScalar());
    }

    [Fact]
    public void Scan_SharesOneConnectionBetweenFiles()
    {
        Assert.SkipWhen(_samba.Unavailable is not null, _samba.Unavailable ?? "");
        using var proxy = new TcpProxy(new Uri(_samba.Uri).Port);
        using var db = new OffscreenDb(Path.Combine(_directory, "offscreen.db"));
        using (var connection = db.OpenConnection())
        {
            Migrator.Apply(connection);
        }
        var store = new LibraryStore(db);
        var source = store.AddSource("nas", "smb", $"smb://127.0.0.1:{proxy.Port}/media");
        Credentials.Save(_secrets, source.Id);
        var scanner = new Scanner(new SourceProviders([_provider]), store, NullLogger<Scanner>.Instance);

        scanner.Scan(source.Id);
        var firstScan = proxy.Accepted;
        scanner.Scan(source.Id);

        Assert.All(store.GetFiles(source.Id), file => Assert.NotNull(file.QuickHash));
        Assert.Equal(2, firstScan);
        Assert.Equal(3, proxy.Accepted);
    }

    [Fact]
    public void Reader_ReconnectsAfterALostConnection()
    {
        Assert.SkipWhen(_samba.Unavailable is not null, _samba.Unavailable ?? "");
        using var proxy = new TcpProxy(new Uri(_samba.Uri).Port);
        var source = Source($"smb://127.0.0.1:{proxy.Port}/media");
        var path = $"{source.Uri}/Music/Artist/Album/01 - Track #1.mp3";
        using var reader = _provider.OpenReader(source);
        reader.Open(path).Dispose();

        proxy.Cut();
        var exception = Assert.Throws<SourceException>(() => reader.Open(path));
        using var stream = reader.Open(path);

        Assert.Equal(SourceError.Unreachable, exception.Error);
        Assert.Equal(6, stream.Length);
        Assert.Equal(2, proxy.Accepted);
    }

    private Source Source(string uri)
    {
        var source = new Source(1, "nas", "smb", uri, DateTime.UtcNow);
        Credentials.Save(_secrets, source.Id);
        return source;
    }
}
