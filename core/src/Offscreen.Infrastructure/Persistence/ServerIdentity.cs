namespace Offscreen.Infrastructure.Persistence;

public static class ServerIdentity
{
    /// <summary>The identifier of this server, chosen at its first start.</summary>
    public static string LoadOrCreate(OffscreenDb db)
    {
        using var connection = db.OpenConnection();
        using var command = connection.CreateCommand();
        command.CommandText = """
            INSERT OR IGNORE INTO settings (key, value) VALUES ('server.id', $id);
            SELECT value FROM settings WHERE key = 'server.id';
            """;
        command.Parameters.AddWithValue("$id", Guid.CreateVersion7().ToString());
        return (string)command.ExecuteScalar()!;
    }
}
