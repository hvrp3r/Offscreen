using System.Net;
using System.Text.RegularExpressions;
using Microsoft.AspNetCore.Mvc.Testing;
using Offscreen.Application.Pairing;

namespace Offscreen.Api.Tests;

public sealed partial class AdminPageTests : SharedCoreTest
{
    private const string Password = "correct horse";

    private static CancellationToken Cancellation => TestContext.Current.CancellationToken;

    [Theory]
    [InlineData("http://localhost", "Network", true)]
    [InlineData("https://localhost", "Network", false)]
    [InlineData("https://localhost", "Loopback", true)]
    public async Task Page_ExistsOnlyOverHttpsOnAServerWithoutScreen(string address, string listen, bool webAdmin)
    {
        using var factory = Create(listen, webAdmin);
        using var client = factory.CreateClient(new() { BaseAddress = new Uri(address), AllowAutoRedirect = false });

        using var response = await client.GetAsync(new Uri("/admin", UriKind.Relative), Cancellation);

        Assert.Equal(HttpStatusCode.NotFound, response.StatusCode);
    }

    [Fact]
    public async Task FirstVisit_SetsThePasswordThenPairsAndRevokes()
    {
        using var browser = Browser();
        Assert.Contains("action=\"/admin/setup\"", await Get(browser), StringComparison.Ordinal);

        await SetPassword(browser, Password);
        Assert.Contains("action=\"/admin/code\"", await Get(browser), StringComparison.Ordinal);

        await Post(browser, "/admin/code");
        var page = await Get(browser);
        var code = ShownCode().Match(page).Groups[1].Value;
        Assert.Matches("^[0-9]{6}$", code);
        Assert.Contains("<svg", page, StringComparison.Ordinal);

        var devices = (DeviceRegistry)Factory.Services.GetService(typeof(DeviceRegistry))!;
        var codes = (PairingCodes)Factory.Services.GetService(typeof(PairingCodes))!;
        Assert.Equal(Redemption.Accepted, codes.Redeem(code));
        var device = devices.Add("<script>", "android").Device;

        page = await Get(browser);
        Assert.Contains("&lt;script&gt;", page, StringComparison.Ordinal);
        Assert.DoesNotContain("<script>", page, StringComparison.Ordinal);

        await Post(browser, $"/admin/devices/{device.Id}/revoke");
        Assert.Empty(devices.GetAll());
    }

    [Fact]
    public async Task Password_CanOnlyBeSetRightAfterTheStart()
    {
        using var browser = Browser();
        await Get(browser);

        Time.Advance(AdminAccess.SetupWindow);
        await SetPassword(browser, Password);

        var page = await Get(browser);
        Assert.DoesNotContain("<form", page, StringComparison.Ordinal);
        Assert.False(File.Exists(Path.Combine(Data, "admin.password")));
    }

    [Fact]
    public async Task Password_IsChosenOnceAndStoredHashed()
    {
        using var first = Browser();
        await SetPassword(first, Password);

        using var intruder = Browser();
        await SetPassword(intruder, "another password");

        Assert.Contains("action=\"/admin/login\"", await Get(intruder), StringComparison.Ordinal);
        Assert.DoesNotContain(Password, await File.ReadAllTextAsync(Path.Combine(Data, "admin.password"), Cancellation), StringComparison.Ordinal);
    }

    [Fact]
    public async Task TooShortPassword_IsRefused()
    {
        using var browser = Browser();

        await SetPassword(browser, "short");

        Assert.False(File.Exists(Path.Combine(Data, "admin.password")));
    }

    [Fact]
    public async Task Login_IsLockedAfterTooManyWrongPasswords()
    {
        using var owner = Browser();
        await SetPassword(owner, Password);
        using var browser = Browser();

        for (var attempt = 0; attempt < AdminAccess.MaxFailures; attempt++)
        {
            await Post(browser, "/admin/login", ("password", "wrong password"));
        }
        await Post(browser, "/admin/login", ("password", Password));
        Assert.Contains("action=\"/admin/login\"", await Get(browser), StringComparison.Ordinal);

        Time.Advance(AdminAccess.LockDuration);
        await Post(browser, "/admin/login", ("password", Password));
        Assert.Contains("action=\"/admin/logout\"", await Get(browser), StringComparison.Ordinal);
    }

    [Fact]
    public async Task Session_EndsWhenUnused()
    {
        using var browser = Browser();
        await SetPassword(browser, Password);

        Time.Advance(AdminAccess.SessionLifetime);
        await Post(browser, "/admin/code");

        Assert.Contains("action=\"/admin/login\"", await Get(browser), StringComparison.Ordinal);
        Assert.Null(((PairingCodes)Factory.Services.GetService(typeof(PairingCodes))!).Current());
    }

    [Fact]
    public async Task FormFromAnotherSite_IsRefused()
    {
        using var browser = Browser();
        using var request = new HttpRequestMessage(HttpMethod.Post, "/admin/setup")
        {
            Content = new FormUrlEncodedContent([new("password", Password), new("confirmation", Password)]),
        };
        request.Headers.Add("Origin", "https://evil.example");

        using var response = await browser.SendAsync(request, Cancellation);

        Assert.Equal(HttpStatusCode.Forbidden, response.StatusCode);
        Assert.False(File.Exists(Path.Combine(Data, "admin.password")));
    }

    [Fact]
    public async Task Page_FollowsTheLanguageOfTheBrowser()
    {
        using var browser = Browser();
        browser.DefaultRequestHeaders.Add("Accept-Language", "fr-FR,fr;q=0.9,en;q=0.8");

        Assert.Contains("lang=\"fr\"", await Get(browser), StringComparison.Ordinal);
    }

    private HttpClient Browser() => Factory.CreateClient(new WebApplicationFactoryClientOptions
    {
        BaseAddress = new Uri("https://localhost"),
        AllowAutoRedirect = false,
    });

    private static Task<string> Get(HttpClient browser) =>
        browser.GetStringAsync(new Uri("/admin", UriKind.Relative), Cancellation);

    private static async Task Post(HttpClient browser, string path, params (string Name, string Value)[] fields)
    {
        using var content = new FormUrlEncodedContent(fields.Select(f => KeyValuePair.Create(f.Name, f.Value)));
        using var response = await browser.PostAsync(new Uri(path, UriKind.Relative), content, Cancellation);
    }

    private static Task SetPassword(HttpClient browser, string password) =>
        Post(browser, "/admin/setup", ("password", password), ("confirmation", password));

    [GeneratedRegex("<p class=\"code\">([0-9]+)</p>")]
    private static partial Regex ShownCode();
}
