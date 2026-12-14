using System.Globalization;
using Microsoft.Data.Sqlite;
using Offscreen.Application.Pairing;
using Offscreen.Domain;

namespace Offscreen.Infrastructure.Persistence;

public sealed class DeviceStore(OffscreenDb db) : IDeviceStore
{
    private const string Columns = "id, name, platform, paired_at, last_seen_at";

    public void Add(Device device, string tokenHash)
    {
        using var connection = db.OpenConnection();
        using var command = connection.CreateCommand();
        command.CommandText = """
            INSERT INTO devices (id, name, platform, token_hash, paired_at)
            VALUES ($id, $name, $platform, $hash, $paired);
            """;
        command.Parameters.AddWithValue("$id", device.Id);
        command.Parameters.AddWithValue("$name", device.Name);
        command.Parameters.AddWithValue("$platform", device.Platform);
        command.Parameters.AddWithValue("$hash", tokenHash);
        command.Parameters.AddWithValue("$paired", Format(device.PairedAt));
        command.ExecuteNonQuery();
    }

    public Device? FindByTokenHash(string tokenHash)
    {
        using var connection = db.OpenConnection();
        using var command = connection.CreateCommand();
        command.CommandText = $"SELECT {Columns} FROM devices WHERE token_hash = $hash;";
        command.Parameters.AddWithValue("$hash", tokenHash);
        var devices = Read(command);
        return devices.Count > 0 ? devices[0] : null;
    }

    public IReadOnlyList<Device> GetAll()
    {
        using var connection = db.OpenConnection();
        using var command = connection.CreateCommand();
        command.CommandText = $"SELECT {Columns} FROM devices ORDER BY paired_at, id;";
        return Read(command);
    }

    public bool Remove(string id)
    {
        using var connection = db.OpenConnection();
        using var command = connection.CreateCommand();
        command.CommandText = "DELETE FROM devices WHERE id = $id;";
        command.Parameters.AddWithValue("$id", id);
        return command.ExecuteNonQuery() > 0;
    }

    public void SetLastSeen(string id, DateTime at)
    {
        using var connection = db.OpenConnection();
        using var command = connection.CreateCommand();
        command.CommandText = "UPDATE devices SET last_seen_at = $at WHERE id = $id;";
        command.Parameters.AddWithValue("$id", id);
        command.Parameters.AddWithValue("$at", Format(at));
        command.ExecuteNonQuery();
    }

    private static List<Device> Read(SqliteCommand command)
    {
        var devices = new List<Device>();
        using var reader = command.ExecuteReader();
        while (reader.Read())
        {
            devices.Add(new Device(
                reader.GetString(0),
                reader.GetString(1),
                reader.GetString(2),
                Parse(reader.GetString(3)),
                reader.IsDBNull(4) ? null : Parse(reader.GetString(4))));
        }
        return devices;
    }

    private static string Format(DateTime value) => value.ToString("O", CultureInfo.InvariantCulture);

    private static DateTime Parse(string value) =>
        DateTime.Parse(value, CultureInfo.InvariantCulture, DateTimeStyles.RoundtripKind);
}
