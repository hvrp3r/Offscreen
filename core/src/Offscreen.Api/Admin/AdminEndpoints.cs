using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Routing;
using Offscreen.Application.Pairing;

namespace Offscreen.Api.Admin;

/// <summary>The web page that pairs devices with a server that has no screen.</summary>
public static class AdminEndpoints
{
    private const string SessionCookie = "offscreen_admin";

    public static IEndpointRouteBuilder MapAdminEndpoints(this IEndpointRouteBuilder endpoints)
    {
        // Its own password protects it, over HTTPS only.
        var web = endpoints.MapGroup("");
        web.Allow(Access.Anyone);
        web.AddEndpointFilter(async (context, next) =>
        {
            var http = context.HttpContext;
            var server = (ServerInfo)http.RequestServices.GetService(typeof(ServerInfo))!;
            if (!http.Request.IsHttps || !server.Shared || !server.WebAdmin) return Results.NotFound();

            var headers = http.Response.Headers;
            headers.CacheControl = "no-store";
            headers.XContentTypeOptions = "nosniff";
            headers.ContentSecurityPolicy =
                "default-src 'none'; style-src 'unsafe-inline'; form-action 'self'; frame-ancestors 'none'; base-uri 'none'";
            headers["Referrer-Policy"] = "same-origin";
            return await next(context);
        });

        web.MapGet("/", () => Results.Redirect("/admin"));

        web.MapGet("/admin", (HttpContext context, AdminAccess admin, AdminPage page) =>
        {
            if (IsSignedIn(context, admin)) return page.Dashboard(context);
            if (admin.HasPassword) return page.Login(context, null);
            return admin.SetupOpen ? page.Setup(context, null) : page.SetupClosed(context);
        });

        web.MapPost("/admin/setup", async (HttpContext context, AdminAccess admin, AdminPage page) =>
        {
            var form = await ReadForm(context);
            if (!admin.SetupOpen) return Home();

            var password = form["password"].ToString();
            if (password.Length < AdminAccess.MinPasswordLength) return page.Setup(context, AdminError.TooShort);
            if (password != form["confirmation"].ToString()) return page.Setup(context, AdminError.Mismatch);

            if (admin.SetPassword(password) is { } session) SignIn(context, session);
            return Home();
        });

        web.MapPost("/admin/login", async (HttpContext context, AdminAccess admin, AdminPage page) =>
        {
            var form = await ReadForm(context);
            switch (admin.Login(form["password"].ToString(), out var session))
            {
                case AdminLogin.Accepted:
                    SignIn(context, session!);
                    return Home();
                case AdminLogin.Locked:
                    return page.Login(context, AdminError.Locked);
                default:
                    return page.Login(context, AdminError.WrongPassword);
            }
        });

        web.MapPost("/admin/logout", (HttpContext context, AdminAccess admin) =>
        {
            admin.Logout(context.Request.Cookies[SessionCookie]);
            context.Response.Cookies.Delete(SessionCookie);
            return Home();
        });

        web.MapPost("/admin/code", (HttpContext context, AdminAccess admin, PairingCodes codes) =>
        {
            if (IsSignedIn(context, admin)) codes.Create();
            return Home();
        });

        web.MapPost("/admin/code/cancel", (HttpContext context, AdminAccess admin, PairingCodes codes) =>
        {
            if (IsSignedIn(context, admin)) codes.Cancel();
            return Home();
        });

        web.MapPost("/admin/devices/{id}/revoke",
            (string id, HttpContext context, AdminAccess admin, DeviceRegistry devices) =>
            {
                if (IsSignedIn(context, admin)) devices.Remove(id);
                return Home();
            });

        return endpoints;
    }

    private static IResult Home() => Results.Redirect("/admin");

    private static async Task<IFormCollection> ReadForm(HttpContext context) =>
        context.Request.HasFormContentType ? await context.Request.ReadFormAsync() : FormCollection.Empty;

    private static bool IsSignedIn(HttpContext context, AdminAccess admin) =>
        admin.IsSession(context.Request.Cookies[SessionCookie]);

    private static void SignIn(HttpContext context, string session) =>
        context.Response.Cookies.Append(SessionCookie, session,
            new CookieOptions { HttpOnly = true, Secure = true, SameSite = SameSiteMode.Strict });
}
