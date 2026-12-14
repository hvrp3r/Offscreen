using System.Buffers.Binary;
using System.Net;
using System.Text;
using Offscreen.Application.Pairing;

namespace Offscreen.Infrastructure.Discovery;

/// <summary>
/// The DNS messages that describe the server (RFC 6762 and 6763). Queries come
/// from anyone on the network, so reading one never goes out of its bounds.
/// </summary>
public sealed class MdnsService
{
    public const string ServiceType = "_offscreen._tcp";

    private const ushort TypeA = 1;
    private const ushort TypePtr = 12;
    private const ushort TypeTxt = 16;
    private const ushort TypeSrv = 33;
    private const ushort TypeAny = 255;
    private const ushort Internet = 1;
    private const ushort CacheFlush = 0x8000;

    // A DNS label holds 63 bytes.
    private const int MaxLabel = 63;

    private readonly string[] _service;
    private readonly string[] _instance;
    private readonly string[] _host;
    private readonly ushort _port;
    private readonly string[] _text;

    public MdnsService(ServerInfo server, string version)
    {
        _service = [.. ServiceType.Split('.'), "local"];
        _instance = [Label(server.Name), .. _service];
        _host = [$"offscreen-{server.Id}", "local"];
        _port = (ushort)server.SecurePort;
        _text = [$"id={server.Id}", $"name={server.Name}", $"version={version}", $"fp={server.Fingerprint}"];
    }

    /// <summary>
    /// The answer to a query, or null when it asks about something else.
    /// A legacy query does not come from the mDNS port: its answer goes to the
    /// sender alone, and repeats its identifier and question.
    /// </summary>
    public byte[]? Answer(ReadOnlySpan<byte> query, bool legacy, IReadOnlyList<IPAddress> addresses)
    {
        // Neither a response nor another kind of operation.
        if (query.Length < 12 || (query[2] & 0xf8) != 0) return null;

        var offset = 12;
        for (var question = BinaryPrimitives.ReadUInt16BigEndian(query[4..]); question > 0; question--)
        {
            var start = offset;
            if (ReadName(query, ref offset) is not { } name || offset + 4 > query.Length) return null;
            var type = BinaryPrimitives.ReadUInt16BigEndian(query[offset..]);
            offset += 4;
            if (!Matches(name, type)) continue;

            return Describe(
                addresses,
                legacy ? BinaryPrimitives.ReadUInt16BigEndian(query) : (ushort)0,
                legacy ? (name, type) : null,
                start);
        }
        return null;
    }

    /// <summary>Tells the network about the server, unasked.</summary>
    public byte[] Announcement(IReadOnlyList<IPAddress> addresses) => Describe(addresses, 0, null, 0);

    /// <summary>Tells the network to forget the server at once.</summary>
    public byte[] Goodbye(IReadOnlyList<IPAddress> addresses) => Describe(addresses, 0, null, 0, goodbye: true);

    private bool Matches(string[] name, ushort type) =>
        Same(name, _service) ? type is TypePtr or TypeAny
        : Same(name, _instance) ? type is TypeSrv or TypeTxt or TypeAny
        : Same(name, _host) && type is TypeA or TypeAny;

    private static bool Same(string[] left, string[] right) =>
        left.SequenceEqual(right, StringComparer.OrdinalIgnoreCase);

    private byte[] Describe(
        IReadOnlyList<IPAddress> addresses,
        ushort id,
        (string[] Name, ushort Type)? question,
        int questionOffset,
        bool goodbye = false)
    {
        var message = new List<byte>(512);
        var legacy = question is not null;
        // Answers to a legacy query are cached for a few seconds at most, and
        // without the cache flush bit it would not understand.
        var unique = legacy ? Internet : (ushort)(Internet | CacheFlush);
        uint Lifetime(uint seconds) => goodbye ? 0 : legacy ? 10 : seconds;

        Write(message, id);
        Write(message, 0x8400);
        Write(message, (ushort)(legacy ? 1 : 0));
        Write(message, 1);
        Write(message, 0);
        Write(message, (ushort)(2 + addresses.Count));
        if (question is var (name, type))
        {
            WriteName(message, name);
            Write(message, type);
            Write(message, Internet);
        }

        var target = new List<byte>();
        WriteName(target, _instance);
        Record(message, _service, TypePtr, Internet, Lifetime(4500), target);

        var service = new List<byte>();
        Write(service, 0);
        Write(service, 0);
        Write(service, _port);
        WriteName(service, _host);
        Record(message, _instance, TypeSrv, unique, Lifetime(120), service);

        var text = new List<byte>();
        foreach (var line in _text)
        {
            var bytes = Encoding.UTF8.GetBytes(line);
            var length = Math.Min(bytes.Length, byte.MaxValue);
            text.Add((byte)length);
            text.AddRange(bytes.AsSpan(0, length));
        }
        Record(message, _instance, TypeTxt, unique, Lifetime(4500), text);

        foreach (var address in addresses)
        {
            Record(message, _host, TypeA, unique, Lifetime(120), [.. address.GetAddressBytes()]);
        }
        return [.. message];
    }

    // A name may end with a pointer to an earlier one. Only backward pointers
    // are followed, so that they cannot loop.
    private static string[]? ReadName(ReadOnlySpan<byte> message, ref int offset)
    {
        var labels = new List<string>();
        var at = offset;
        var limit = offset;
        var followed = false;
        while (at < message.Length)
        {
            int length = message[at];
            if (length == 0)
            {
                if (!followed) offset = at + 1;
                return [.. labels];
            }
            if (length >= 0xc0)
            {
                if (at + 1 >= message.Length) return null;
                var target = (length & 0x3f) << 8 | message[at + 1];
                if (target >= limit) return null;
                if (!followed) offset = at + 2;
                followed = true;
                at = limit = target;
                continue;
            }
            if (length > MaxLabel || at + 1 + length > message.Length) return null;
            labels.Add(Encoding.UTF8.GetString(message.Slice(at + 1, length)));
            at += 1 + length;
        }
        return null;
    }

    private static void Record(
        List<byte> message, string[] name, ushort type, ushort kind, uint lifetime, List<byte> data)
    {
        WriteName(message, name);
        Write(message, type);
        Write(message, kind);
        Write(message, (ushort)(lifetime >> 16));
        Write(message, (ushort)lifetime);
        Write(message, (ushort)data.Count);
        message.AddRange(data);
    }

    private static void WriteName(List<byte> message, string[] labels)
    {
        foreach (var label in labels)
        {
            var bytes = Encoding.UTF8.GetBytes(label);
            message.Add((byte)bytes.Length);
            message.AddRange(bytes);
        }
        message.Add(0);
    }

    private static void Write(List<byte> message, ushort value)
    {
        message.Add((byte)(value >> 8));
        message.Add((byte)value);
    }

    private static string Label(string name)
    {
        var label = new StringBuilder();
        var length = 0;
        foreach (var rune in name.EnumerateRunes())
        {
            // Tools that show the name would read a dot as two labels.
            var character = rune.Value == '.' ? new Rune('-') : rune;
            length += character.Utf8SequenceLength;
            if (length > MaxLabel) break;
            label.Append(character.ToString());
        }
        return label.ToString();
    }
}
