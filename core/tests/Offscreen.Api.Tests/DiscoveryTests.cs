using System.Buffers.Binary;
using System.Net;
using System.Text;
using Offscreen.Application.Pairing;
using Offscreen.Infrastructure.Discovery;

namespace Offscreen.Api.Tests;

public sealed class DiscoveryTests
{
    private static readonly IPAddress[] Addresses = [IPAddress.Parse("192.168.1.10")];

    private static MdnsService Service(string name = "Living room") =>
        new(new ServerInfo("id-1", name, 8421, new string('a', 64), true, () => []), "1.2.3");

    private static byte[] Query(string name, byte type, ushort id = 7)
    {
        var query = new List<byte> { (byte)(id >> 8), (byte)id, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0 };
        foreach (var label in name.Split('.'))
        {
            query.Add((byte)Encoding.UTF8.GetByteCount(label));
            query.AddRange(Encoding.UTF8.GetBytes(label));
        }
        query.AddRange([0, 0, type, 0, 1]);
        return [.. query];
    }

    [Theory]
    [InlineData("_offscreen._tcp.local", 12)]
    [InlineData("_OFFSCREEN._TCP.local", 255)]
    [InlineData("Living room._offscreen._tcp.local", 33)]
    [InlineData("Living room._offscreen._tcp.local", 16)]
    [InlineData("offscreen-id-1.local", 1)]
    public void Answer_DescribesTheServer(string name, byte type)
    {
        var answer = Service().Answer(Query(name, type), legacy: false, Addresses)!;

        var text = Encoding.UTF8.GetString(answer);
        Assert.Contains("id=id-1", text);
        Assert.Contains("name=Living room", text);
        Assert.Contains("version=1.2.3", text);
        Assert.Contains("fp=" + new string('a', 64), text);
        Assert.Equal(0, BinaryPrimitives.ReadUInt16BigEndian(answer));
    }

    [Fact]
    public void Answer_RepeatsTheQuestionOfALegacyQuery()
    {
        var query = Query("_offscreen._tcp.local", 12, id: 4242);

        var answer = Service().Answer(query, legacy: true, Addresses)!;

        Assert.Equal(4242, BinaryPrimitives.ReadUInt16BigEndian(answer));
        Assert.Equal(1, BinaryPrimitives.ReadUInt16BigEndian(answer.AsSpan(4)));
        Assert.Equal(query[12..], answer[12..query.Length]);
    }

    [Theory]
    [InlineData("_http._tcp.local", 12)]
    [InlineData("_offscreen._tcp.local", 1)]
    [InlineData("Other._offscreen._tcp.local", 33)]
    public void Answer_IgnoresOtherQuestions(string name, byte type) =>
        Assert.Null(Service().Answer(Query(name, type), legacy: false, Addresses));

    [Fact]
    public void Answer_IgnoresWhatIsNotAQuery()
    {
        var service = Service();
        var query = Query("_offscreen._tcp.local", 12);
        var loop = Query("a", 12);
        loop[12] = 0xc0;
        loop[13] = 12;

        for (var length = 0; length < query.Length - 1; length++)
        {
            Assert.Null(service.Answer(query.AsSpan(0, length), legacy: false, Addresses));
        }
        Assert.Null(service.Answer(loop, legacy: false, Addresses));
        Assert.Null(service.Answer(service.Announcement(Addresses), legacy: false, Addresses));
    }

    [Theory]
    [InlineData("nas.home.lan", "nas-home-lan")]
    [InlineData("é", "é")]
    public void InstanceName_IsOneLabel(string name, string label) =>
        Assert.NotNull(Service(name).Answer(Query($"{label}._offscreen._tcp.local", 33), legacy: false, Addresses));

    [Fact]
    public void InstanceName_IsShortened()
    {
        var label = new string('é', 31);

        var service = Service(new string('é', 80));

        Assert.NotNull(service.Answer(Query($"{label}._offscreen._tcp.local", 33), legacy: false, Addresses));
    }
}
