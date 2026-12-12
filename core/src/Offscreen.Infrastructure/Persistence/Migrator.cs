using Microsoft.Data.Sqlite;

namespace Offscreen.Infrastructure.Persistence;

public static class Migrator
{
    public static void Apply(SqliteConnection connection)
    {
        EnsureTable(connection);

        var applied = GetApplied(connection);

        foreach (var (name, sql) in GetEmbedded())
        {
            if (applied.Contains(name))
            {
                continue;
            }

            using var transaction = connection.BeginTransaction();

            using var migrate = connection.CreateCommand();
            migrate.Transaction = transaction;
            migrate.CommandText = sql;
            migrate.ExecuteNonQuery();

            using var record = connection.CreateCommand();
            record.Transaction = transaction;
            record.CommandText = "INSERT INTO __migrations (name, applied_at) VALUES ($name, datetime('now'));";
            record.Parameters.AddWithValue("$name", name);
            record.ExecuteNonQuery();

            transaction.Commit();
        }
    }

    private static void EnsureTable(SqliteConnection connection)
    {
        using var command = connection.CreateCommand();
        command.CommandText = """
            CREATE TABLE IF NOT EXISTS __migrations (
                name TEXT PRIMARY KEY,
                applied_at TEXT NOT NULL
            );
            """;
        command.ExecuteNonQuery();
    }

    private static HashSet<string> GetApplied(SqliteConnection connection)
    {
        using var command = connection.CreateCommand();
        command.CommandText = "SELECT name FROM __migrations;";

        var names = new HashSet<string>(StringComparer.Ordinal);
        using var reader = command.ExecuteReader();
        while (reader.Read())
        {
            names.Add(reader.GetString(0));
        }

        return names;
    }

    private static SortedList<string, string> GetEmbedded()
    {
        var assembly = typeof(Migrator).Assembly;
        var prefix = "Offscreen.Infrastructure.Persistence.Migrations.";
        var migrations = new SortedList<string, string>(StringComparer.Ordinal);

        foreach (var resource in assembly.GetManifestResourceNames())
        {
            if (!resource.StartsWith(prefix, StringComparison.Ordinal) ||
                !resource.EndsWith(".sql", StringComparison.Ordinal))
            {
                continue;
            }

            var name = resource[prefix.Length..^4];
            using var stream = assembly.GetManifestResourceStream(resource)!;
            using var reader = new StreamReader(stream);
            migrations.Add(name, reader.ReadToEnd());
        }

        return migrations;
    }
}
