using Offscreen.Domain;

namespace Offscreen.Application.Pairing;

public interface IDeviceStore
{
    void Add(Device device, string tokenHash);
    Device? FindByTokenHash(string tokenHash);
    IReadOnlyList<Device> GetAll();
    bool Remove(string id);
    void SetLastSeen(string id, DateTime at);
}
