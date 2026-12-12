using Microsoft.Data.Sqlite;

namespace Offscreen.Infrastructure.Persistence;

public sealed class OffscreenDb : IDisposable
{
    private readonly string _connectionString;
    private bool _disposed;

    public OffscreenDb(string path)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(path);

        _connectionString = new SqliteConnectionStringBuilder
        {
            DataSource = path,
            Mode = SqliteOpenMode.ReadWriteCreate,
        }.ToString();

        using var connection = OpenConnection();
        using var pragma = connection.CreateCommand();
        pragma.CommandText = "PRAGMA journal_mode=WAL;";
        pragma.ExecuteNonQuery();
    }

    public SqliteConnection OpenConnection()
    {
        ObjectDisposedException.ThrowIf(_disposed, this);

        var connection = new SqliteConnection(_connectionString);
        connection.Open();
        return connection;
    }

    public void Dispose()
    {
        _disposed = true;
    }
}
