using Microsoft.Data.Sqlite;
using Microsoft.Extensions.Logging.Abstractions;
using Offscreen.Application.Scanning;
using Offscreen.Application.Sources;
using Offscreen.Infrastructure.Persistence;
using Offscreen.Infrastructure.Sources;

namespace Offscreen.Infrastructure.Tests.Persistence;

public sealed class ScanMoveTests : IDisposable
{
    private readonly string _directory = Directory.CreateTempSubdirectory("offscreen-scan-").FullName;
    private readonly OffscreenDb _db;

    public ScanMoveTests()
    {
        _db = new OffscreenDb(Path.Combine(_directory, "library.db"));
        using var connection = _db.OpenConnection();
        Migrator.Apply(connection);
    }

    [Fact]
    public void Scan_RenamedFileOnDisk_IsAMove()
    {
        var media = Directory.CreateDirectory(Path.Combine(_directory, "media")).FullName;
        var oldPath = Path.Combine(media, "Sintel (2010).mkv");
        var newPath = Path.Combine(media, "Sintel.mkv");
        File.WriteAllBytes(oldPath, new byte[200_000]);

        var store = new LibraryStore(_db);
        var scanner = new Scanner(
            new SourceProviders([new LocalSourceProvider()]), store, NullLogger<Scanner>.Instance);
        var source = store.AddSource("test", "local", media);
        scanner.Scan(source.Id);
        var id = Assert.Single(store.GetFiles(source.Id)).Id;

        File.Move(oldPath, newPath);
        var result = scanner.Scan(source.Id);

        Assert.Equal(new ScanResult(0, 0, 1, 0), result);
        var file = Assert.Single(store.GetFiles(source.Id));
        Assert.Equal(id, file.Id);
        Assert.Equal(newPath, file.Path);
    }

    public void Dispose()
    {
        SqliteConnection.ClearAllPools();
        Directory.Delete(_directory, recursive: true);
    }
}
