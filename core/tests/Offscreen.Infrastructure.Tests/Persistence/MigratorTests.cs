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
    public void Apply_CreatesLibraryTables()
    {
        Migrator.Apply(_connection);

        using var command = _connection.CreateCommand();
        command.CommandText = "SELECT name FROM sqlite_master WHERE type='table' ORDER BY name;";
        var tables = new List<string>();
        using var reader = command.ExecuteReader();
        while (reader.Read()) tables.Add(reader.GetString(0));

        Assert.Contains("sources", tables);
        Assert.Contains("media_files", tables);
        Assert.Contains("movies", tables);
        Assert.Contains("series", tables);
        Assert.Contains("seasons", tables);
        Assert.Contains("episodes", tables);
        Assert.Contains("artists", tables);
        Assert.Contains("albums", tables);
        Assert.Contains("tracks", tables);
        Assert.Contains("podcasts", tables);
        Assert.Contains("podcast_episodes", tables);
        Assert.Contains("profiles", tables);
        Assert.Contains("progress", tables);
        Assert.Contains("extensions", tables);
    }

    [Fact]
    public void Apply_RecordsAppliedMigrations()
    {
        Migrator.Apply(_connection);

        using var command = _connection.CreateCommand();
        command.CommandText = "SELECT COUNT(*) FROM __migrations;";
        Assert.Equal(2L, (long)command.ExecuteScalar()!);
    }

    [Fact]
    public void Apply_IsIdempotent()
    {
        Migrator.Apply(_connection);
        Migrator.Apply(_connection);

        using var command = _connection.CreateCommand();
        command.CommandText = "SELECT COUNT(*) FROM __migrations;";
        Assert.Equal(2L, (long)command.ExecuteScalar()!);
    }

    public void Dispose() => _connection.Dispose();
}
