using Microsoft.Data.Sqlite;
using Offscreen.Infrastructure.Persistence;

namespace Offscreen.Infrastructure.Tests.Persistence;

public sealed class MigratorTests : IDisposable
{
    private readonly SqliteConnection _connection;

    public MigratorTests()
    {
        _connection = new SqliteConnection("Data Source=:memory:");
        _connection.Open();
    }

    [Fact]
    public void Apply_CreatesMigrationsTable()
    {
        Migrator.Apply(_connection);

        using var command = _connection.CreateCommand();
        command.CommandText = "SELECT name FROM sqlite_master WHERE type='table' AND name='__migrations';";
        Assert.Equal("__migrations", command.ExecuteScalar());
    }

    [Fact]
    public void Apply_RunsEmbeddedMigrations()
    {
        Migrator.Apply(_connection);

        using var command = _connection.CreateCommand();
        command.CommandText = "SELECT name FROM sqlite_master WHERE type='table' AND name='settings';";
        Assert.Equal("settings", command.ExecuteScalar());
    }

    [Fact]
    public void Apply_RecordsAppliedMigration()
    {
        Migrator.Apply(_connection);

        using var command = _connection.CreateCommand();
        command.CommandText = "SELECT COUNT(*) FROM __migrations;";
        Assert.Equal(1L, (long)command.ExecuteScalar()!);
    }

    [Fact]
    public void Apply_IsIdempotent()
    {
        Migrator.Apply(_connection);
        Migrator.Apply(_connection);

        using var command = _connection.CreateCommand();
        command.CommandText = "SELECT COUNT(*) FROM __migrations;";
        Assert.Equal(1L, (long)command.ExecuteScalar()!);
    }

    public void Dispose() => _connection.Dispose();
}
