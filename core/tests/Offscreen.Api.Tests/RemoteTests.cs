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
using Offscreen.Application.Remote;
using Offscreen.Application.Scanning;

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
    [InlineData("""{"command":"audioTrack","trackId":"2"}""")]
    [InlineData("""{"command":"subtitleTrack","trackId":"no"}""")]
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
    [InlineData("""{"command":"audioTrack"}""")]
    [InlineData("""{"command":"subtitleTrack","trackId":""}""")]
    [InlineData("""{"command":"open"}""")]
    [InlineData("""{"command":"open","item":{}}""")]
    [InlineData("""{"command":"open","item":{"movieId":1,"url":"https://example.org/a.mp4"}}""")]
    [InlineData("""{"command":"open","item":{"url":"http://example.org/a.mp4"}}""")]
    [InlineData("""{"command":"open","item":{"url":"file:///etc/passwd"}}""")]
    [InlineData("""{"command":"open","item":{"url":"a.mp4"}}""")]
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

    [Fact]
    public async Task The_tracks_of_what_plays_reach_controllers()
    {
        using var tv = await ConnectAsync();
        await tv.RegisterAsync("TV");
        using var controller = await ConnectAsync();
        await controller.NextAsync("renderers");

        await tv.SendAsync("renderer.state", new
        {
            status = "playing",
            audioTracks = new object[] { new { id = "1", language = "eng" }, new { id = "2", title = "Commentary" } },
            subtitleTracks = new object[] { new { id = "1", language = "fre" }, new { id = "" } },
            audioTrack = "1",
            subtitleTrack = "no",
        });

        var state = (await controller.NextAsync("playback.state")).GetProperty("state");
        Assert.Equal(2, state.GetProperty("audioTracks").GetArrayLength());
        Assert.Equal("Commentary", state.GetProperty("audioTracks")[1].GetProperty("title").GetString());
        Assert.Equal("fre",
            Assert.Single(state.GetProperty("subtitleTracks").EnumerateArray().ToArray())
                .GetProperty("language").GetString());
        Assert.Equal("no", state.GetProperty("subtitleTrack").GetString());
    }

    [Fact]
    public async Task A_film_of_the_library_is_started_under_its_own_title()
    {
        var movie = AddMovie("Sintel.2010.mp4");
        using var tv = await ConnectAsync();
        var id = await tv.RegisterAsync("TV");

        var response = await CommandAsync(id,
            $$$"""{"command":"open","item":{"movieId":{{{movie}}},"title":"Something else"}}""");

        Assert.Equal(HttpStatusCode.Accepted, response.StatusCode);
        var item = (await tv.NextAsync("command")).GetProperty("item");
        Assert.Equal(movie, item.GetProperty("movieId").GetInt64());
        Assert.Equal("Sintel", item.GetProperty("title").GetString());
    }

    [Theory]
    [InlineData("""{"movieId":999}""")]
    [InlineData("""{"movieId":1,"versionId":999}""")]
    [InlineData("""{"mediaId":"missing"}""")]
    public async Task What_does_not_exist_is_not_started(string item)
    {
        AddMovie("Sintel.2010.mp4");
        using var tv = await ConnectAsync();
        var id = await tv.RegisterAsync("TV");

        var response = await CommandAsync(id, $$"""{"command":"open","item":{{item}}}""");

        Assert.Equal(HttpStatusCode.NotFound, response.StatusCode);
    }

    [Theory]
    [InlineData("""{"url":"https://example.org/films/Big%20Buck%20Bunny.mp4"}""", "Big Buck Bunny.mp4")]
    [InlineData("""{"url":"https://example.org/"}""", "example.org")]
    [InlineData("""{"url":"https://example.org/a.mp4","title":" A film "}""", "A film")]
    public async Task A_link_is_titled_after_what_it_names(string item, string title)
    {
        using var tv = await ConnectAsync();
        var id = await tv.RegisterAsync("TV");

        await CommandAsync(id, $$"""{"command":"open","item":{{item}}}""");

        var opened = (await tv.NextAsync("command")).GetProperty("item");
        Assert.Equal(title, opened.GetProperty("title").GetString());
    }

    [Fact]
    public async Task The_queue_is_edited_and_watched()
    {
        using var tv = await ConnectAsync();
        var id = await tv.RegisterAsync("TV");
        using var controller = await ConnectAsync();
        await controller.NextAsync("renderers");
        var client = Factory.CreateClient();

        var first = await EnqueueAsync(id, "first");
        var second = await EnqueueAsync(id, "second");
        var third = await EnqueueAsync(id, "third");
        await client.PostAsJsonAsync($"/api/v1/renderers/{id}/queue/{third}/move", new { position = 0 }, Cancellation);
        await client.DeleteAsync($"/api/v1/renderers/{id}/queue/{second}", Cancellation);

        Assert.Equal(["first"], await QueueAsync(controller));
        Assert.Equal(["first", "second"], await QueueAsync(controller));
        Assert.Equal(["first", "second", "third"], await QueueAsync(controller));
        Assert.Equal(["third", "first", "second"], await QueueAsync(controller));
        Assert.Equal(["third", "first"], await QueueAsync(controller));
        using var late = await ConnectAsync();
        var listed = (await late.NextAsync("renderers")).GetProperty("renderers")[0].GetProperty("queue");
        Assert.Equal(first, listed[1].GetProperty("id").GetString());

        await client.DeleteAsync($"/api/v1/renderers/{id}/queue", Cancellation);

        Assert.Empty(await QueueAsync(controller));
    }

    [Fact]
    public async Task Next_starts_the_first_of_the_queue()
    {
        using var tv = await ConnectAsync();
        var id = await tv.RegisterAsync("TV");
        var empty = await CommandAsync(id, """{"command":"next"}""");
        await EnqueueAsync(id, "first");
        await EnqueueAsync(id, "second");

        var next = await CommandAsync(id, """{"command":"next"}""");

        Assert.Equal(HttpStatusCode.Conflict, empty.StatusCode);
        Assert.Equal(HttpStatusCode.Accepted, next.StatusCode);
        var command = await tv.NextAsync("command");
        Assert.Equal("open", command.GetProperty("command").GetString());
        Assert.Equal("first", command.GetProperty("item").GetProperty("title").GetString());
    }

    [Fact]
    public async Task The_end_of_a_media_starts_the_next_one_once()
    {
        using var tv = await ConnectAsync();
        var id = await tv.RegisterAsync("TV");
        await EnqueueAsync(id, "first");
        await EnqueueAsync(id, "second");

        await tv.SendAsync("renderer.state", new { status = "playing" });
        await tv.SendAsync("renderer.state", new { status = "ended" });
        await tv.SendAsync("renderer.state", new { status = "ended", positionMs = 10 });

        var command = await tv.NextAsync("command");
        Assert.Equal("first", command.GetProperty("item").GetProperty("title").GetString());
        var queue = await Factory.CreateClient().GetFromJsonAsync<JsonElement>("/api/v1/renderers", Cancellation);
        Assert.Equal("second", queue[0].GetProperty("queue")[0].GetProperty("item").GetProperty("title").GetString());
    }

    [Fact]
    public async Task The_queue_has_a_limit_and_knows_its_entries()
    {
        using var tv = await ConnectAsync();
        var id = await tv.RegisterAsync("TV");
        for (var i = 0; i < RemoteHub.MaxQueueLength; i++) await EnqueueAsync(id, $"{i}");
        var client = Factory.CreateClient();
        var item = new { url = "https://example.org/a.mp4" };

        var full = await client.PostAsJsonAsync($"/api/v1/renderers/{id}/queue", item, Cancellation);
        var unknown = await client.DeleteAsync($"/api/v1/renderers/{id}/queue/nothing", Cancellation);
        var absent = await client.PostAsJsonAsync("/api/v1/renderers/nobody/queue", item, Cancellation);

        Assert.Equal(HttpStatusCode.Conflict, full.StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, unknown.StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, absent.StatusCode);
    }

    [Fact]
    public async Task Music_sent_by_a_device_can_be_played()
    {
        var client = Factory.CreateClient();
        using var tv = await ConnectAsync();
        var id = await tv.RegisterAsync("TV");

        var sent = await client.PostAsync(
            "/api/v1/shared-media?name=My%20song.mp3", new ByteArrayContent([1, 2, 3, 4]), Cancellation);
        Assert.Equal(HttpStatusCode.Created, sent.StatusCode);
        var mediaId = (await sent.Content.ReadFromJsonAsync<JsonElement>(Cancellation)).GetProperty("id").GetString();
        await CommandAsync(id, $$$"""{"command":"open","item":{"mediaId":"{{{mediaId}}}"}}""");
        var request = new HttpRequestMessage(HttpMethod.Get, $"/api/v1/shared-media/{mediaId}");
        request.Headers.Range = new(1, 2);
        var read = await client.SendAsync(request, Cancellation);

        var item = (await tv.NextAsync("command")).GetProperty("item");
        Assert.Equal("My song", item.GetProperty("title").GetString());
        Assert.Equal(HttpStatusCode.PartialContent, read.StatusCode);
        Assert.Equal("audio/mpeg", read.Content.Headers.ContentType?.MediaType);
        Assert.Equal([2, 3], await read.Content.ReadAsByteArrayAsync(Cancellation));
    }

    [Theory]
    [InlineData("film.mp4")]
    [InlineData("page.html")]
    [InlineData("")]
    public async Task Only_music_is_taken(string name)
    {
        var response = await Factory.CreateClient().PostAsync(
            $"/api/v1/shared-media?name={name}", new ByteArrayContent([1]), Cancellation);

        Assert.Equal(HttpStatusCode.UnsupportedMediaType, response.StatusCode);
    }

    [Fact]
    public async Task Sent_music_is_limited_in_size_and_number()
    {
        var directory = Path.Combine(Data, "sent");
        var store = new SharedMediaStore(directory, maxSize: 4);

        await Assert.ThrowsAsync<SharedMediaTooLargeException>(
            () => store.Add("a.mp3", new MemoryStream(new byte[5]), Cancellation));
        Assert.Empty(Directory.GetFiles(directory));

        var first = await store.Add("../../a.mp3", new MemoryStream(new byte[4]), Cancellation);
        for (var i = 0; i < SharedMediaStore.Kept; i++)
        {
            await store.Add("b.mp3", new MemoryStream(new byte[1]), Cancellation);
        }

        Assert.Equal(directory, Path.GetDirectoryName(first.Path));
        Assert.Null(store.Find(first.Id));
        Assert.Equal(SharedMediaStore.Kept, Directory.GetFiles(directory).Length);
    }

    [Theory]
    [InlineData("/api/v1/shared-media?name=a.mp3", "POST")]
    [InlineData("/api/v1/shared-media/x", "GET")]
    [InlineData("/api/v1/renderers/x/queue", "POST")]
    [InlineData("/api/v1/renderers/x/queue", "DELETE")]
    public async Task Sending_and_queuing_need_pairing(string path, string method)
    {
        var parts = path.Split('?');

        var refused = await Factory.Server.SendAsync(
            context =>
            {
                context.Request.Method = method;
                context.Request.Path = parts[0];
                context.Request.Host = new HostString("localhost");
                context.Connection.RemoteIpAddress = IPAddress.Parse("192.168.1.20");
            },
            Cancellation);

        Assert.Equal(StatusCodes.Status401Unauthorized, refused.Response.StatusCode);
    }

    private long AddMovie(string file)
    {
        var library = (ILibraryStore)Factory.Services.GetService(typeof(ILibraryStore))!;
        var source = library.AddSource("Films", "local", Data);
        var fileId = library.InsertFile(source.Id, new FileSnapshot(file, 1, DateTime.UnixEpoch));
        library.InsertMovie(fileId, "Sintel", 2010);
        return Assert.Single(library.GetMovies()).Id;
    }

    private async Task<string> EnqueueAsync(string rendererId, string title)
    {
        var response = await Factory.CreateClient().PostAsJsonAsync(
            $"/api/v1/renderers/{rendererId}/queue", new { url = "https://example.org/a.mp4", title }, Cancellation);
        Assert.Equal(HttpStatusCode.Created, response.StatusCode);
        return (await response.Content.ReadFromJsonAsync<JsonElement>(Cancellation)).GetProperty("id").GetString()!;
    }

    private static async Task<string?[]> QueueAsync(Peer peer) =>
        [.. (await peer.NextAsync("queue.changed")).GetProperty("items").EnumerateArray()
            .Select(entry => entry.GetProperty("item").GetProperty("title").GetString())];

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
