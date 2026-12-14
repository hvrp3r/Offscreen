using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;

namespace Offscreen.Infrastructure.Discovery;

/// <summary>Announces a shared server on the local network, so that clients find it without an address.</summary>
public sealed class ServerAnnouncement(MdnsService service, Func<IReadOnlyList<string>> addresses) : IDisposable
{
    private const int Port = 5353;
    private static readonly IPAddress Group = IPAddress.Parse("224.0.0.251");

    private readonly Socket _socket = new(AddressFamily.InterNetwork, SocketType.Dgram, ProtocolType.Udp);
    private readonly CancellationTokenSource _stopping = new();
    private readonly Lock _sending = new();

    public void Start()
    {
        // The port is shared with the other responders of the machine.
        _socket.SetSocketOption(SocketOptionLevel.Socket, SocketOptionName.ReuseAddress, true);
        _socket.Bind(new IPEndPoint(IPAddress.Any, Port));
        _socket.SetSocketOption(SocketOptionLevel.IP, SocketOptionName.MulticastTimeToLive, 255);

        NetworkChange.NetworkAddressChanged += OnAddressesChanged;
        Join();
        SendToNetwork(service.Announcement);
        _ = AnswerAsync(_stopping.Token);
    }

    public void Dispose()
    {
        if (_stopping.IsCancellationRequested) return;
        NetworkChange.NetworkAddressChanged -= OnAddressesChanged;
        if (_socket.IsBound) SendToNetwork(service.Goodbye);
        _stopping.Cancel();
        _socket.Dispose();
    }

    private async Task AnswerAsync(CancellationToken cancellationToken)
    {
        var buffer = new byte[9000];
        var anyone = new IPEndPoint(IPAddress.Any, 0);
        while (!cancellationToken.IsCancellationRequested)
        {
            try
            {
                var query = await _socket.ReceiveFromAsync(buffer, SocketFlags.None, anyone, cancellationToken);
                var sender = (IPEndPoint)query.RemoteEndPoint;
                var legacy = sender.Port != Port;
                var known = Known();
                if (service.Answer(buffer.AsSpan(0, query.ReceivedBytes), legacy, known) is not { } answer) continue;

                if (legacy)
                {
                    lock (_sending) _socket.SendTo(answer, sender);
                }
                else
                {
                    SendToNetwork(_ => answer);
                }
            }
            catch (SocketException)
            {
                // A sender that went away, or a datagram too large to be a query.
            }
            catch (Exception exception) when (exception is OperationCanceledException or ObjectDisposedException)
            {
                return;
            }
        }
    }

    private List<IPAddress> Known() => [.. addresses().Select(IPAddress.Parse)];

    private void OnAddressesChanged(object? sender, EventArgs e)
    {
        // The network may come up after the server, or change its address.
        Join();
        SendToNetwork(service.Announcement);
    }

    private void Join()
    {
        foreach (var address in Known())
        {
            try
            {
                _socket.SetSocketOption(
                    SocketOptionLevel.IP, SocketOptionName.AddMembership, new MulticastOption(Group, address));
            }
            catch (Exception exception) when (exception is SocketException or ObjectDisposedException)
            {
                // Already joined there, or the interface is gone.
            }
        }
    }

    private void SendToNetwork(Func<IReadOnlyList<IPAddress>, byte[]> message)
    {
        var known = Known();
        var datagram = message(known);
        var group = new IPEndPoint(Group, Port);
        lock (_sending)
        {
            foreach (var address in known)
            {
                try
                {
                    _socket.SetSocketOption(
                        SocketOptionLevel.IP, SocketOptionName.MulticastInterface, address.GetAddressBytes());
                    _socket.SendTo(datagram, group);
                }
                catch (Exception exception) when (exception is SocketException or ObjectDisposedException)
                {
                    // Nothing can be said on this interface.
                }
            }
        }
    }
}
