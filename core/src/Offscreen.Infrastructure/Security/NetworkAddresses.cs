using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;

namespace Offscreen.Infrastructure.Security;

public static class NetworkAddresses
{
    /// <summary>
    /// The IPv4 addresses another device can reach this machine at. Interfaces
    /// with a gateway come alone when there are some, which leaves virtual ones out.
    /// </summary>
    public static IReadOnlyList<string> Local()
    {
        var addresses = NetworkInterface.GetAllNetworkInterfaces()
            .Where(network => network.OperationalStatus == OperationalStatus.Up
                && network.NetworkInterfaceType is not (NetworkInterfaceType.Loopback or NetworkInterfaceType.Tunnel))
            .Select(network => network.GetIPProperties())
            .SelectMany(properties => properties.UnicastAddresses
                .Select(unicast => unicast.Address)
                .Where(IsReachable)
                .Select(address => (
                    Address: address.ToString(),
                    Routed: properties.GatewayAddresses.Any(gateway => IsReachable(gateway.Address)))))
            .ToList();

        var routed = addresses.Where(a => a.Routed).ToList();
        return (routed.Count > 0 ? routed : addresses).Select(a => a.Address).Distinct().ToList();
    }

    private static bool IsReachable(IPAddress address) =>
        address.AddressFamily == AddressFamily.InterNetwork
        && !IPAddress.IsLoopback(address)
        && !address.Equals(IPAddress.Any)
        && address.GetAddressBytes() is not [169, 254, ..];
}
