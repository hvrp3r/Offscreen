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
        Assert.Equal(5L, (long)command.ExecuteScalar()!);
    }

    [Fact]
    public void Apply_IsIdempotent()
    {
        Migrator.Apply(_connection);
        Migrator.Apply(_connection);

        using var command = _connection.CreateCommand();
        command.CommandText = "SELECT COUNT(*) FROM __migrations;";
        Assert.Equal(5L, (long)command.ExecuteScalar()!);
    }

    [Fact]
    public void Apply_ToAnExistingLibrary_KeepsItsFilms()
    {
        ApplyUpTo("004_devices");
        Run("""
            INSERT INTO sources (id, name, kind, uri) VALUES (1, 'Films', 'local', 'C:/films');
            INSERT INTO media_files (id, source_id, path) VALUES (7, 1, 'C:/films/Sintel.mkv');
            INSERT INTO movies (id, file_id, title, year) VALUES (3, 7, 'Sintel', 2010);
            INSERT INTO movies (id, file_id, title) VALUES (4, NULL, 'Gone');
            """);

        Migrator.Apply(_connection);

        Assert.Equal("3:Sintel,4:Gone", Value("SELECT group_concat(id || ':' || title) FROM movies ORDER BY id;"));
        Assert.Equal("3:7", Value("SELECT group_concat(movie_id || ':' || file_id) FROM movie_versions;"));
        Assert.Equal(0L, Value("SELECT COUNT(*) FROM pragma_table_info('movies') WHERE name = 'file_id';"));
        Assert.Equal(1L, Value("SELECT COUNT(*) FROM pragma_table_info('progress') WHERE name = 'movie_id';"));
    }

    private void ApplyUpTo(string last)
    {
        const string Prefix = "Offscreen.Infrastructure.Persistence.Migrations.";
        var assembly = typeof(Migrator).Assembly;
        Run("CREATE TABLE __migrations (name TEXT PRIMARY KEY, applied_at TEXT NOT NULL);");
        foreach (var resource in assembly.GetManifestResourceNames().Order(StringComparer.Ordinal))
        {
            var name = resource[Prefix.Length..^4];
            using var reader = new StreamReader(assembly.GetManifestResourceStream(resource)!);
            Run(reader.ReadToEnd());
            Run($"INSERT INTO __migrations VALUES ('{name}', datetime('now'));");
            if (name == last)
            {
                return;
            }
        }
    }

    private void Run(string sql)
    {
        using var command = _connection.CreateCommand();
        command.CommandText = sql;
        command.ExecuteNonQuery();
    }

    private object? Value(string sql)
    {
        using var command = _connection.CreateCommand();
        command.CommandText = sql;
        return command.ExecuteScalar();
    }

    public void Dispose() => _connection.Dispose();
}
