using System.Globalization;
using System.Text;
using System.Text.Encodings.Web;
using Microsoft.AspNetCore.Http;
using Offscreen.Application.Pairing;

namespace Offscreen.Api.Admin;

internal enum AdminError
{
    TooShort,
    Mismatch,
    WrongPassword,
    Locked,
}

internal sealed class AdminPage(ServerInfo server, PairingInvitations invitations, DeviceRegistry devices)
{
    private const int RefreshSeconds = 5;

    private const string Style = """
        body{font-family:system-ui,sans-serif;max-width:40rem;margin:2rem auto;padding:0 1rem;line-height:1.5}
        input,button{font:inherit;padding:.5rem .75rem;margin:.25rem 0}
        input{display:block;width:100%;box-sizing:border-box}
        .code{font-size:2.5rem;font-weight:700;letter-spacing:.3rem;margin:.5rem 0}
        .error{color:#b00020}
        svg{width:16rem;height:16rem;background:#fff}
        ul{padding:0}li{list-style:none;border-top:1px solid #8884;padding:.75rem 0}
        @media(prefers-color-scheme:dark){body{background:#111;color:#eee}.error{color:#ff8a80}}
        """;

    public IResult Setup(HttpContext context, AdminError? error)
    {
        var text = Texts.For(context);
        return Html(text, $"""
            <p>{text.SetupIntro}</p>
            {Error(text, error)}
            <form method="post" action="/admin/setup">
              <label>{text.Password}<input type="password" name="password" minlength="{AdminAccess.MinPasswordLength}" required autofocus autocomplete="new-password"></label>
              <label>{text.Confirmation}<input type="password" name="confirmation" required autocomplete="new-password"></label>
              <button>{text.Save}</button>
            </form>
            """);
    }

    public IResult SetupClosed(HttpContext context)
    {
        var text = Texts.For(context);
        return Html(text, $"<p>{text.SetupClosed}</p>");
    }

    public IResult Login(HttpContext context, AdminError? error)
    {
        var text = Texts.For(context);
        return Html(text, $"""
            {Error(text, error)}
            <form method="post" action="/admin/login">
              <label>{text.Password}<input type="password" name="password" required autofocus autocomplete="current-password"></label>
              <button>{text.SignIn}</button>
            </form>
            """);
    }

    public IResult Dashboard(HttpContext context)
    {
        var text = Texts.For(context);
        var status = invitations.Status();
        var body = new StringBuilder($"<h2>{text.PairDevice}</h2>");

        if (status.Code is { } code)
        {
            body.Append(CultureInfo.InvariantCulture, $"""
                <p>{text.ScanOrType}</p>
                <p class="code">{code.Code}</p>
                <p>{text.SecurityCode} <strong>{status.SecurityCode}</strong></p>
                <p>{text.Address} {Encode(string.Join(", ", status.Addresses.Select(a => $"{a}:{status.Port}")))}</p>
                {Svg(code.Qr)}
                <form method="post" action="/admin/code/cancel"><button>{text.Cancel}</button></form>
                """);
        }
        else
        {
            body.Append(CultureInfo.InvariantCulture,
                $"""<form method="post" action="/admin/code"><button>{text.ShowCode}</button></form>""");
        }

        body.Append(CultureInfo.InvariantCulture, $"<h2>{text.PairedDevices}</h2><ul>");
        var paired = devices.GetAll();
        if (paired.Count == 0) body.Append(CultureInfo.InvariantCulture, $"<li>{text.NoDevice}</li>");
        foreach (var device in paired)
        {
            body.Append(CultureInfo.InvariantCulture, $"""
                <li><strong>{Encode(device.Name)}</strong> ({Encode(device.Platform)})<br>
                {text.PairedOn} {Date(device.PairedAt)}{(device.LastSeenAt is { } seen ? $" · {text.LastSeen} {Date(seen)}" : "")}
                <form method="post" action="/admin/devices/{Encode(device.Id)}/revoke"><button>{text.Revoke}</button></form></li>
                """);
        }
        body.Append(CultureInfo.InvariantCulture,
            $"""</ul><form method="post" action="/admin/logout"><button>{text.SignOut}</button></form>""");

        // Reloads to show the device that just paired, without any script.
        return Html(text, body.ToString(), refresh: status.Code is not null);
    }

    private IResult Html(Texts text, string body, bool refresh = false) => Results.Content($"""
        <!doctype html>
        <html lang="{text.Language}">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width,initial-scale=1">
        {(refresh ? $"""<meta http-equiv="refresh" content="{RefreshSeconds}">""" : "")}
        <title>Offscreen · {Encode(server.Name)}</title>
        <style>{Style}</style>
        </head>
        <body>
        <h1>Offscreen · {Encode(server.Name)}</h1>
        {body}
        </body>
        </html>
        """, "text/html; charset=utf-8");

    private static string Error(Texts text, AdminError? error) => error switch
    {
        null => "",
        AdminError.TooShort => $"""<p class="error">{text.TooShort}</p>""",
        AdminError.Mismatch => $"""<p class="error">{text.Mismatch}</p>""",
        AdminError.WrongPassword => $"""<p class="error">{text.WrongPassword}</p>""",
        _ => $"""<p class="error">{text.Locked}</p>""",
    };

    private static string Svg(IReadOnlyList<string> rows)
    {
        const int margin = 4;
        var size = rows.Count + 2 * margin;
        var path = new StringBuilder();
        for (var y = 0; y < rows.Count; y++)
        {
            for (var x = 0; x < rows[y].Length; x++)
            {
                if (rows[y][x] == '1') path.Append(CultureInfo.InvariantCulture, $"M{x + margin} {y + margin}h1v1h-1z");
            }
        }
        return $"""<svg viewBox="0 0 {size} {size}" shape-rendering="crispEdges" role="img" aria-label="QR"><path d="{path}"/></svg>""";
    }

    private static string Date(DateTime utc) => utc.ToLocalTime().ToString("yyyy-MM-dd HH:mm", CultureInfo.InvariantCulture);

    private static string Encode(string value) => HtmlEncoder.Default.Encode(value);

    private sealed record Texts(
        string Language, string SetupIntro, string Password, string Confirmation, string Save, string SetupClosed,
        string SignIn, string SignOut, string PairDevice, string ShowCode, string ScanOrType, string SecurityCode,
        string Address, string Cancel, string PairedDevices, string NoDevice, string PairedOn, string LastSeen,
        string Revoke, string TooShort, string Mismatch, string WrongPassword, string Locked)
    {
        private static readonly Texts English = new(
            "en",
            "Choose the administrator password of this server. It protects this page.",
            "Password", "Same password again", "Save",
            "No administrator password is set. It can only be chosen in the 15 minutes after the server starts: restart the server, then reload this page.",
            "Sign in", "Sign out", "Pair a device", "Show a pairing code",
            "Scan the QR code with the device, or type the address then this code in the app.",
            "Security code, to compare with the device:", "Address:", "Cancel",
            "Paired devices", "No device is paired.", "Paired on", "last seen", "Revoke",
            "The password needs at least 8 characters.", "The two passwords differ.", "Wrong password.",
            "Too many wrong passwords. Try again in a minute.");

        private static readonly Texts French = new(
            "fr",
            "Choisissez le mot de passe administrateur de ce serveur. Il protège cette page.",
            "Mot de passe", "Le même mot de passe", "Enregistrer",
            "Aucun mot de passe administrateur n'est défini. Il ne peut être choisi que dans les 15 minutes après le démarrage du serveur : redémarrez le serveur, puis rechargez cette page.",
            "Se connecter", "Se déconnecter", "Appairer un appareil", "Afficher un code d'appairage",
            "Scannez le QR code avec l'appareil, ou saisissez dans l'application l'adresse puis ce code.",
            "Code de sécurité, à comparer avec celui de l'appareil :", "Adresse :", "Annuler",
            "Appareils appairés", "Aucun appareil appairé.", "Appairé le", "vu le", "Révoquer",
            "Le mot de passe doit compter au moins 8 caractères.", "Les deux mots de passe diffèrent.",
            "Mot de passe incorrect.", "Trop de mots de passe erronés. Réessayez dans une minute.");

        public static Texts For(HttpContext context) =>
            context.Request.Headers.AcceptLanguage.ToString().TrimStart().StartsWith("fr", StringComparison.OrdinalIgnoreCase)
                ? French
                : English;
    }
}
