using System.Security.Cryptography;
using System.Text;
using Offscreen.Domain;

namespace Offscreen.Application.Pairing;

public sealed record PairedDevice(Device Device, string Token);

public sealed class DeviceRegistry(IDeviceStore store, TimeProvider time)
{
    // Spares a write on every request of a device.
    private static readonly TimeSpan LastSeenPrecision = TimeSpan.FromMinutes(1);

    public PairedDevice Add(string name, string platform)
    {
        var token = Convert.ToHexStringLower(RandomNumberGenerator.GetBytes(32));
        var device = new Device(Guid.CreateVersion7().ToString(), name, platform, Now(), null);
        store.Add(device, Hash(token));
        return new PairedDevice(device, token);
    }

    public Device? Authenticate(string token)
    {
        if (store.FindByTokenHash(Hash(token)) is not { } device) return null;

        var now = Now();
        if (device.LastSeenAt is null || now - device.LastSeenAt >= LastSeenPrecision)
        {
            store.SetLastSeen(device.Id, now);
        }
        return device;
    }

    public IReadOnlyList<Device> GetAll() => store.GetAll();

    /// <summary>Raised with the id of a device that was revoked.</summary>
    public event Action<string>? Removed;

    public bool Remove(string id)
    {
        if (!store.Remove(id)) return false;
        Removed?.Invoke(id);
        return true;
    }

    private DateTime Now() => time.GetUtcNow().UtcDateTime;

    // A token is 256 random bits, so a fast hash is enough to keep a stolen database useless.
    private static string Hash(string token) => Convert.ToHexStringLower(SHA256.HashData(Encoding.UTF8.GetBytes(token)));
}
