using System.Net;
using System.Net.Sockets;
using Offscreen.Application.Sources;
using SMBLibrary;
using SMBLibrary.Client;

namespace Offscreen.Infrastructure.Sources;

internal sealed class SmbSession : IDisposable
{
    private readonly PortSmbClient _client;

    private SmbSession(PortSmbClient client, ISMBFileStore store)
    {
        _client = client;
        Store = store;
    }

    public ISMBFileStore Store { get; }

    public int MaxReadSize => (int)Math.Min(_client.MaxReadSize, int.MaxValue);

    public static SmbSession Open(SmbLocation location, SourceCredentials? credentials)
    {
        var client = new PortSmbClient();
        try
        {
            if (!client.Connect(Resolve(location.Host), location.Port))
            {
                throw new SourceException(SourceError.Unreachable, $"Cannot reach {location.Host}.");
            }

            var status = client.Login(
                credentials?.Domain ?? "",
                credentials?.Username ?? "guest",
                credentials?.Password ?? "");
            if (status != NTStatus.STATUS_SUCCESS)
            {
                throw new SourceException(SourceError.AccessDenied, $"{location.Host} refused the credentials ({status}).");
            }

            var store = client.TreeConnect(location.Share, out status);
            if (status != NTStatus.STATUS_SUCCESS)
            {
                throw Failure(status, $"Cannot open share '{location.Share}'");
            }

            return new SmbSession(client, store);
        }
        catch (Exception exception) when (exception is SocketException or IOException or InvalidOperationException)
        {
            client.Disconnect();
            throw new SourceException(SourceError.Unreachable, $"Cannot reach {location.Host}.", exception);
        }
        catch
        {
            client.Disconnect();
            throw;
        }
    }

    public static SourceException Failure(NTStatus status, string message)
    {
        var error = status switch
        {
            NTStatus.STATUS_ACCESS_DENIED => SourceError.AccessDenied,
            NTStatus.STATUS_BAD_NETWORK_NAME
                or NTStatus.STATUS_OBJECT_NAME_NOT_FOUND
                or NTStatus.STATUS_OBJECT_PATH_NOT_FOUND => SourceError.NotFound,
            _ => SourceError.Unreachable,
        };
        return new SourceException(error, $"{message} ({status}).");
    }

    public void Dispose()
    {
        try
        {
            if (_client.IsConnected)
            {
                Store.Disconnect();
                _client.Logoff();
            }
        }
        catch (Exception exception) when (exception is SocketException or IOException or InvalidOperationException)
        {
            // The server is gone, there is nothing left to close.
        }
        _client.Disconnect();
    }

    private static IPAddress Resolve(string host)
    {
        if (IPAddress.TryParse(host.Trim('[', ']'), out var address)) return address;

        var addresses = Dns.GetHostAddresses(host);
        return addresses.FirstOrDefault(a => a.AddressFamily == AddressFamily.InterNetwork)
            ?? addresses.FirstOrDefault()
            ?? throw new SourceException(SourceError.Unreachable, $"Unknown host {host}.");
    }

    private sealed class PortSmbClient : SMB2Client
    {
        public bool Connect(IPAddress address, int port) =>
            Connect(address, SMBTransportType.DirectTCPTransport, port);
    }
}
