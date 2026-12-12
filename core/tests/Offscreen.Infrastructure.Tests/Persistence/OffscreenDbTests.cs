using Microsoft.Data.Sqlite;
using Offscreen.Infrastructure.Persistence;

namespace Offscreen.Infrastructure.Tests.Persistence;

public sealed class OffscreenDbTests : IDisposable
{
    private readonly string _path = Path.Combine(
        Path.GetTempPath(), $"offscreen-test-{Guid.NewGuid():N}.db");

    [Fact]
    public void Constructor_EnablesWalMode()
    {
        using var db = new OffscreenDb(_path);
        using var connection = db.OpenConnection();
        using var command = connection.CreateCommand();
        command.CommandText = "PRAGMA journal_mode;";
        Assert.Equal("wal", (string)command.ExecuteScalar()!);
    }

    [Fact]
    public void OpenConnection_ReturnsOpenConnection()
    {
        using var db = new OffscreenDb(_path);
        using var connection = db.OpenConnection();
        Assert.Equal(System.Data.ConnectionState.Open, connection.State);
    }

    [Fact]
    public void OpenConnection_EnablesForeignKeys()
    {
        using var db = new OffscreenDb(_path);
        using var connection = db.OpenConnection();
        using var command = connection.CreateCommand();
        command.CommandText = "PRAGMA foreign_keys;";
        Assert.Equal(1L, (long)command.ExecuteScalar()!);
    }

    [Fact]
    public void OpenConnection_ThrowsAfterDispose()
    {
        var db = new OffscreenDb(_path);
        db.Dispose();
        Assert.Throws<ObjectDisposedException>(() => db.OpenConnection());
    }

    public void Dispose()
    {
        SqliteConnection.ClearAllPools();

        foreach (var suffix in new[] { "", "-wal", "-shm" })
        {
            var file = _path + suffix;
            if (File.Exists(file))
            {
                File.Delete(file);
            }
        }
    }
}
