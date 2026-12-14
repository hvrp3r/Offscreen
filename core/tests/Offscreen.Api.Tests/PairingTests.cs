using System.Net;
using System.Net.Http.Json;
using System.Text;
using System.Text.Json;
using Microsoft.AspNetCore.Http;
using Offscreen.Application.Pairing;

namespace Offscreen.Api.Tests;

public sealed class PairingTests : SharedCoreTest
{
    private static CancellationToken Cancellation => TestContext.Current.CancellationToken;

    [Theory]
    [InlineData("GET", "/api/v1/library/movies")]
    [InlineData("GET", "/api/v1/library/recent")]
    [InlineData("GET", "/api/v1/stream/1")]
    [InlineData("GET", "/api/v1/sources")]
    [InlineData("GET", "/api/v1/devices")]
    [InlineData("DELETE", "/api/v1/devices/1")]
    [InlineData("GET", "/api/v1/pairing")]
    [InlineData("POST", "/api/v1/pairing/code")]
    [InlineData("GET", "/api/v1/unknown")]
    public async Task UnpairedMachine_IsRefused(string method, string path)
    {
        var context = await Factory.SendFromAnotherMachine(method, path);

        Assert.Equal(401, context.Response.StatusCode);
        Assert.Equal("unpaired", (await Json(context)).GetProperty("error").GetString());
    }

    [Fact]
    public async Task UnpairedMachine_CanAskWhoTheServerIs()
    {
        var health = await Json(await Factory.SendFromAnotherMachine("GET", "/api/v1/health"));

        Assert.False(health.GetProperty("local").GetBoolean());
        Assert.False(health.GetProperty("authorized").GetBoolean());
        Assert.Equal("Living room", health.GetProperty("name").GetString());
        Assert.NotEmpty(health.GetProperty("id").GetString()!);
    }

    [Fact]
    public async Task Code_IsShownWithWhatADeviceNeeds()
    {
        var status = await NewCode();

        var code = status.Code!;
        var fingerprint = ((ServerInfo)Factory.Services.GetService(typeof(ServerInfo))!).Fingerprint!;
        Assert.Matches("^[0-9]{6}$", code.Code);
        Assert.Equal(120, code.ExpiresInSeconds);
        Assert.StartsWith("offscreen://pair?name=Living%20room&port=8421&fp=" + fingerprint, code.Link, StringComparison.Ordinal);
        Assert.Contains("&code=" + code.Code, code.Link, StringComparison.Ordinal);
        Assert.All(code.Qr, row => Assert.Equal(code.Qr.Count, row.Length));
        Assert.Equal(19, status.SecurityCode!.Length);
        Assert.Equal(fingerprint[..4].ToUpperInvariant(), status.SecurityCode[..4]);
    }

    [Fact]
    public async Task PairedDevice_UsesTheLibraryUntilItIsRevoked()
    {
        var code = (await NewCode()).Code!.Code;

        var paired = await Pair(code);
        Assert.Equal(201, paired.Response.StatusCode);
        var token = (await Json(paired)).GetProperty("token").GetString()!;

        var library = await Factory.SendFromAnotherMachine("GET", "/api/v1/library/movies", token: token);
        var health = await Json(await Factory.SendFromAnotherMachine("GET", "/api/v1/health", token: token));
        var devices = await Factory.SendFromAnotherMachine("GET", "/api/v1/devices", token: token);
        var newCode = await Factory.SendFromAnotherMachine("POST", "/api/v1/pairing/code", token: token);
        Assert.Equal(200, library.Response.StatusCode);
        Assert.True(health.GetProperty("authorized").GetBoolean());
        Assert.False(health.GetProperty("local").GetBoolean());
        Assert.Equal(403, devices.Response.StatusCode);
        Assert.Equal(403, newCode.Response.StatusCode);

        using var local = Factory.CreateClient();
        var device = Assert.Single((await local.GetFromJsonAsync<DeviceResponse[]>("/api/v1/devices", Cancellation))!);
        Assert.Equal(("Phone", "android"), (device.Name, device.Platform));
        Assert.NotNull(device.LastSeenAt);

        using var revoked = await local.DeleteAsync(new Uri($"/api/v1/devices/{device.Id}", UriKind.Relative), Cancellation);
        var after = await Factory.SendFromAnotherMachine("GET", "/api/v1/library/movies", token: token);
        Assert.Equal(HttpStatusCode.NoContent, revoked.StatusCode);
        Assert.Equal(401, after.Response.StatusCode);
    }

    [Fact]
    public async Task Token_IsNotStored()
    {
        var token = Factory.PairedToken();
        Microsoft.Data.Sqlite.SqliteConnection.ClearAllPools();

        foreach (var file in Directory.GetFiles(Data, "offscreen.db*"))
        {
            using var stream = new FileStream(file, FileMode.Open, FileAccess.Read, FileShare.ReadWrite);
            using var reader = new StreamReader(stream, Encoding.Latin1);
            Assert.DoesNotContain(token, await reader.ReadToEndAsync(Cancellation), StringComparison.Ordinal);
        }
    }

    [Fact]
    public async Task Code_PairsOneDevice()
    {
        var code = (await NewCode()).Code!.Code;

        var first = await Pair(code);
        var second = await Pair(code);

        Assert.Equal(201, first.Response.StatusCode);
        await AssertRefused(second, 409, "noCode");
    }

    [Fact]
    public async Task Code_IsDroppedAfterTooManyWrongAttempts()
    {
        var code = (await NewCode()).Code!.Code;
        var wrong = code == "000000" ? "000001" : "000000";

        for (var attempt = 0; attempt < PairingCodes.MaxAttempts; attempt++)
        {
            await AssertRefused(await Pair(wrong), 403, "wrongCode");
        }

        await AssertRefused(await Pair(code), 409, "noCode");
    }

    [Fact]
    public async Task Code_Expires()
    {
        var code = (await NewCode()).Code!.Code;

        Time.Advance(PairingCodes.Lifetime);

        await AssertRefused(await Pair(code), 409, "noCode");
        using var local = Factory.CreateClient();
        Assert.Null((await local.GetFromJsonAsync<PairingStatusResponse>("/api/v1/pairing", Cancellation))!.Code);
    }

    [Theory]
    [InlineData("""{"name":"Phone","platform":"android"}""")]
    [InlineData("""{"code":"123456","platform":"android"}""")]
    [InlineData("""{"code":"123456","name":"   ","platform":"android"}""")]
    public async Task Pairing_NeedsACodeAndAName(string body) =>
        await AssertRefused(
            await Factory.SendFromAnotherMachine("POST", "/api/v1/pairing", body), 400, "invalidRequest");

    [Fact]
    public async Task Code_NeedsAServerOnTheNetwork()
    {
        using var factory = Create("Loopback");
        using var client = factory.CreateClient();

        using var response = await client.PostAsync(new Uri("/api/v1/pairing/code", UriKind.Relative), null, Cancellation);

        Assert.Equal(HttpStatusCode.Conflict, response.StatusCode);
        var status = await client.GetFromJsonAsync<PairingStatusResponse>("/api/v1/pairing", Cancellation);
        Assert.False(status!.Shared);
        Assert.Null(status.SecurityCode);
    }

    [Theory]
    [InlineData("rebound.example", null, 401)]
    [InlineData("localhost", "https://evil.example", 403)]
    [InlineData("127.0.0.1", "null", 403)]
    [InlineData("localhost", "http://localhost", 200)]
    [InlineData("[::1]", null, 200)]
    public async Task ThisMachine_IsNotTrustedThroughAWebPage(string host, string? origin, int status)
    {
        var context = await Factory.Send("127.0.0.1", "GET", "/api/v1/devices", host: host, origin: origin);

        Assert.Equal(status, context.Response.StatusCode);
    }

    private async Task<PairingStatusResponse> NewCode()
    {
        using var local = Factory.CreateClient();
        using var response = await local.PostAsync(new Uri("/api/v1/pairing/code", UriKind.Relative), null, Cancellation);
        response.EnsureSuccessStatusCode();
        return (await response.Content.ReadFromJsonAsync<PairingStatusResponse>(Cancellation))!;
    }

    private Task<HttpContext> Pair(string code) =>
        Factory.SendFromAnotherMachine("POST", "/api/v1/pairing",
            JsonSerializer.Serialize(new PairRequest(code, "Phone", "android"), JsonSerializerOptions.Web));

    private static async Task<JsonElement> Json(HttpContext context) =>
        await JsonSerializer.DeserializeAsync<JsonElement>(context.Response.Body, cancellationToken: Cancellation);

    private static async Task AssertRefused(HttpContext context, int status, string error)
    {
        Assert.Equal(status, context.Response.StatusCode);
        Assert.Equal(error, (await Json(context)).GetProperty("error").GetString());
    }
}
