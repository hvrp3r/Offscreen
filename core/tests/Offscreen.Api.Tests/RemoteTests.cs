using System.Net;
using System.Net.Http.Json;
using System.Net.WebSockets;
using System.Text;
using System.Text.Json;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.AspNetCore.TestHost;
using Microsoft.Extensions.Hosting;
using Offscreen.Application.Pairing;

namespace Offscreen.Api.Tests;

public sealed class RemoteTests : SharedCoreTest
{
    private static CancellationToken Cancellation => TestContext.Current.CancellationToken;

    [Fact]
    public async Task A_renderer_appears_to_controllers_until_it_leaves()
    {
        using var controller = await ConnectAsync();
        Assert.Empty((await controller.NextAsync("renderers")).GetProperty("renderers").EnumerateArray());

        using var tv = await ConnectAsync();
        var id = await tv.RegisterAsync("Living room TV");

        var renderer = Assert.Single(
            (await controller.NextAsync("renderers")).GetProperty("renderers").EnumerateArray().ToArray());
        Assert.Equal(id, renderer.GetProperty("id").GetString());
        Assert.Equal("Living room TV", renderer.GetProperty("name").GetString());
        Assert.Equal("idle", renderer.GetProperty("state").GetProperty("status").GetString());

        await tv.CloseAsync();

        Assert.Empty((await controller.NextAsync("renderers")).GetProperty("renderers").EnumerateArray());
    }

    [Fact]
    public async Task The_state_of_a_renderer_reaches_controllers_and_stays_listed()
    {
        using var tv = await ConnectAsync();
        var id = await tv.RegisterAsync("TV");
        using var controller = await ConnectAsync();
        await controller.NextAsync("renderers");

        await tv.SendAsync("renderer.state",
            new { status = "playing", title = "Sintel", positionMs = 61_000, durationMs = 888_000, volume = 80 });

        var changed = await controller.NextAsync("playback.state");
        Assert.Equal(id, changed.GetProperty("rendererId").GetString());
        var state = changed.GetProperty("state");
        Assert.Equal("playing", state.GetProperty("status").GetString());
        Assert.Equal("Sintel", state.GetProperty("title").GetString());
        Assert.Equal(61_000, state.GetProperty("positionMs").GetInt64());

        var listed = await Factory.CreateClient().GetFromJsonAsync<JsonElement>("/api/v1/renderers", Cancellation);
        Assert.Equal("Sintel",
            Assert.Single(listed.EnumerateArray().ToArray()).GetProperty("state").GetProperty("title").GetString());
    }

    [Fact]
    public async Task A_state_out_of_range_is_brought_back_into_it()
    {
        using var tv = await ConnectAsync();
        await tv.RegisterAsync("TV");
        using var controller = await ConnectAsync();
        await controller.NextAsync("renderers");

        await tv.SendAsync("renderer.state", new { status = "dancing", volume = 50 });
        await tv.SendAsync("renderer.state", new { status = "paused", positionMs = -5, volume = 250 });

        var state = (await controller.NextAsync("playback.state")).GetProperty("state");
        Assert.Equal("paused", state.GetProperty("status").GetString());
        Assert.Equal(0, state.GetProperty("positionMs").GetInt64());
        Assert.Equal(100, state.GetProperty("volume").GetDouble());
    }

    [Theory]
    [InlineData("""{"command":"play"}""")]
    [InlineData("""{"command":"pause"}""")]
    [InlineData("""{"command":"playPause"}""")]
    [InlineData("""{"command":"stop"}""")]
    [InlineData("""{"command":"seek","positionMs":90000}""")]
    [InlineData("""{"command":"seekBy","offsetMs":-10000}""")]
    [InlineData("""{"command":"volume","volume":40}""")]
    [InlineData("""{"command":"volumeBy","volume":-10}""")]
    [InlineData("""{"command":"navigate","key":"up"}""")]
    [InlineData("""{"command":"navigate","key":"back"}""")]
    public async Task A_command_reaches_the_renderer_as_it_was_sent(string command)
    {
        using var tv = await ConnectAsync();
        var id = await tv.RegisterAsync("TV");

        var response = await CommandAsync(id, command);

        Assert.Equal(HttpStatusCode.Accepted, response.StatusCode);
        var received = await tv.NextAsync("command");
        Assert.Equal(command, received.GetRawText());
    }

    [Theory]
    [InlineData("""{}""")]
    [InlineData("""{"command":"explode"}""")]
    [InlineData("""{"command":"seek"}""")]
    [InlineData("""{"command":"seek","positionMs":-1}""")]
    [InlineData("""{"command":"seekBy"}""")]
    [InlineData("""{"command":"volume","volume":101}""")]
    [InlineData("""{"command":"volumeBy"}""")]
    [InlineData("""{"command":"navigate","key":"home"}""")]
    public async Task A_command_that_makes_no_sense_is_refused(string command)
    {
        using var tv = await ConnectAsync();
        var id = await tv.RegisterAsync("TV");

        var response = await CommandAsync(id, command);

        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
        Assert.Equal("invalidCommand",
            (await response.Content.ReadFromJsonAsync<JsonElement>(Cancellation)).GetProperty("error").GetString());
    }

    [Fact]
    public async Task A_command_for_a_renderer_that_left_is_refused()
    {
        var response = await CommandAsync("nobody", """{"command":"play"}""");

        Assert.Equal(HttpStatusCode.NotFound, response.StatusCode);
    }

    [Theory]
    [InlineData("/api/v1/events", "GET")]
    [InlineData("/api/v1/renderers", "GET")]
    [InlineData("/api/v1/renderers/x/commands", "POST")]
    public async Task Another_machine_must_be_paired(string path, string method)
    {
        var refused = await Factory.SendFromAnotherMachine(method, path, """{"command":"play"}""");

        Assert.Equal(StatusCodes.Status401Unauthorized, refused.Response.StatusCode);
    }

    [Fact]
    public async Task A_paired_device_drives_the_renderer_over_the_network()
    {
        var token = Factory.PairedToken();
        using var tv = await ConnectAsync(token);
        var id = await tv.RegisterAsync("TV");

        var response = await Factory.SendFromAnotherMachine(
            "POST", $"/api/v1/renderers/{id}/commands", """{"command":"pause"}""", token);

        Assert.Equal(StatusCodes.Status202Accepted, response.Response.StatusCode);
        Assert.Equal("pause", (await tv.NextAsync("command")).GetProperty("command").GetString());
    }

    [Fact]
    public async Task An_unpaired_device_cannot_open_the_socket()
    {
        var client = FromAnotherMachine(token: null);

        var failure = await Assert.ThrowsAsync<InvalidOperationException>(
            () => client.ConnectAsync(EventsUri, Cancellation));

        Assert.Contains("401", failure.Message);
    }

    [Fact]
    public async Task A_web_page_of_another_site_cannot_open_the_socket()
    {
        var client = Factory.Server.CreateWebSocketClient();
        client.ConfigureRequest = request => request.Headers.Origin = "http://evil.example";

        var failure = await Assert.ThrowsAsync<InvalidOperationException>(
            () => client.ConnectAsync(EventsUri, Cancellation));

        Assert.Contains("403", failure.Message);
    }

    [Fact]
    public async Task Revoking_a_device_closes_its_connection()
    {
        var devices = (DeviceRegistry)Factory.Services.GetService(typeof(DeviceRegistry))!;
        var paired = devices.Add("Phone", "android");
        using var phone = await ConnectAsync(paired.Token);
        await phone.NextAsync("renderers");

        devices.Remove(paired.Device.Id);

        await phone.ClosedAsync();
    }

    [Fact]
    public async Task Stopping_the_server_closes_the_connections()
    {
        using var phone = await ConnectAsync();
        await phone.NextAsync("renderers");

        ((IHostApplicationLifetime)Factory.Services.GetService(typeof(IHostApplicationLifetime))!).StopApplication();

        await phone.ClosedAsync();
    }

    [Fact]
    public async Task A_message_it_does_not_know_is_ignored()
    {
        using var tv = await ConnectAsync();
        await tv.SendRawAsync("not json");
        await tv.SendRawAsync("""{"type":"later","payload":{}}""");
        await tv.SendRawAsync("""{"type":"renderer.state","payload":5}""");

        Assert.NotEmpty(await tv.RegisterAsync("TV"));
    }

    private Uri EventsUri => new(Factory.Server.BaseAddress, "/api/v1/events");

    private WebSocketClient FromAnotherMachine(string? token)
    {
        var client = Factory.Server.CreateWebSocketClient();
        client.ConfigureRequest = request =>
        {
            request.HttpContext.Connection.RemoteIpAddress = IPAddress.Parse("192.168.1.20");
            if (token is not null) request.Headers.Authorization = $"Bearer {token}";
        };
        return client;
    }

    private async Task<Peer> ConnectAsync(string? token = null)
    {
        var client = token is null ? Factory.Server.CreateWebSocketClient() : FromAnotherMachine(token);
        return new Peer(await client.ConnectAsync(EventsUri, Cancellation));
    }

    private Task<HttpResponseMessage> CommandAsync(string rendererId, string command) =>
        Factory.CreateClient().PostAsync(
            $"/api/v1/renderers/{rendererId}/commands",
            new StringContent(command, Encoding.UTF8, "application/json"),
            Cancellation);

    private sealed class Peer(WebSocket socket) : IDisposable
    {
        private static readonly TimeSpan Patience = TimeSpan.FromSeconds(10);
        private readonly byte[] _buffer = new byte[64 * 1024];

        public Task SendAsync(string type, object payload) =>
            SendRawAsync(JsonSerializer.Serialize(new { type, id = Guid.NewGuid(), payload }));

        public Task SendRawAsync(string message) =>
            socket.SendAsync(Encoding.UTF8.GetBytes(message), WebSocketMessageType.Text, true, Cancellation);

        public async Task<string> RegisterAsync(string name)
        {
            await SendAsync("renderer.register", new { name });
            return (await NextAsync("renderer.registered")).GetProperty("rendererId").GetString()!;
        }

        /// <summary>The payload of the next message of a type, skipping the others.</summary>
        public async Task<JsonElement> NextAsync(string type)
        {
            using var timeout = CancellationTokenSource.CreateLinkedTokenSource(Cancellation);
            timeout.CancelAfter(Patience);
            while (true)
            {
                var message = await ReceiveAsync(timeout.Token)
                    ?? throw new InvalidOperationException($"Closed while waiting for '{type}'.");
                if (message.GetProperty("type").GetString() == type) return message.GetProperty("payload");
            }
        }

        public async Task ClosedAsync()
        {
            using var timeout = CancellationTokenSource.CreateLinkedTokenSource(Cancellation);
            timeout.CancelAfter(Patience);
            while (await ReceiveAsync(timeout.Token) is not null)
            {
            }
        }

        public Task CloseAsync() =>
            socket.CloseOutputAsync(WebSocketCloseStatus.NormalClosure, null, Cancellation);

        private async Task<JsonElement?> ReceiveAsync(CancellationToken cancellation)
        {
            var length = 0;
            WebSocketReceiveResult result;
            do
            {
                result = await socket.ReceiveAsync(
                    new ArraySegment<byte>(_buffer, length, _buffer.Length - length), cancellation);
                if (result.MessageType == WebSocketMessageType.Close) return null;
                length += result.Count;
            }
            while (!result.EndOfMessage);

            using var document = JsonDocument.Parse(_buffer.AsMemory(0, length));
            return document.RootElement.Clone();
        }

        public void Dispose() => socket.Dispose();
    }
}
