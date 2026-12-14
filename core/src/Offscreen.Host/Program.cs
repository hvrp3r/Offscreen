using System.Net.Sockets;
using Offscreen.Api;
using Offscreen.Application.Catalog;
using Offscreen.Application.Content;
using Offscreen.Application.Pairing;
using Offscreen.Application.Remote;
using Offscreen.Application.Scanning;
using Offscreen.Application.Secrets;
using Offscreen.Application.Sources;
using Offscreen.Extensions;
using Offscreen.Host;
using Offscreen.Infrastructure.Configuration;
using Offscreen.Infrastructure.Discovery;
using Offscreen.Infrastructure.Persistence;
using Offscreen.Infrastructure.Secrets;
using Offscreen.Infrastructure.Security;
using Offscreen.Infrastructure.Sources;

// Left to the runtime, a crash opens a Windows error dialog, even for the core a client runs hidden.
AppDomain.CurrentDomain.UnhandledException += (_, crash) =>
{
    Console.Error.WriteLine(crash.ExceptionObject);
    Environment.Exit(1);
};

if (DotEnv.Find(Directory.GetCurrentDirectory()) is { } dotEnv)
{
    DotEnv.Load(dotEnv);
}

var builder = WebApplication.CreateSlimBuilder(args);
builder.Configuration.AddEnvironmentVariables("OFFSCREEN_");

builder.Logging.ClearProviders();
if (builder.Environment.IsDevelopment())
{
    builder.Logging.AddSimpleConsole(options =>
    {
        options.SingleLine = true;
        options.TimestampFormat = "HH:mm:ss ";
    });
}
else
{
    builder.Logging.AddJsonConsole(options => options.TimestampFormat = "O");
}

var server = builder.Configuration.GetSection(ServerOptions.Section).Get<ServerOptions>() ?? new ServerOptions();
foreach (var (name, port) in new[] { (nameof(server.Port), server.Port), (nameof(server.SecurePort), server.SecurePort) })
{
    if (port is < 1 or > 65535)
    {
        throw new InvalidOperationException($"Server:{name} must be between 1 and 65535, got {port}.");
    }
}

var dataDir = builder.Configuration["DataDir"]
    ?? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "offscreen");
Directory.CreateDirectory(dataDir);

var db = new OffscreenDb(Path.Combine(dataDir, "offscreen.db"));
using (var migration = db.OpenConnection())
{
    Migrator.Apply(migration);
}

var secrets = new EncryptedSecretStore(dataDir);
var certificate = server.Listen == ListenMode.Network ? ServerCertificate.LoadOrCreate(secrets) : null;

builder.WebHost.ConfigureKestrel(kestrel =>
{
    // No request of the API or of the web page comes close.
    kestrel.Limits.MaxRequestBodySize = 64 * 1024;

    // Plain HTTP never leaves this machine.
    kestrel.ListenLocalhost(server.Port);
    if (certificate is not null)
    {
        kestrel.ListenAnyIP(server.SecurePort, listener => listener.UseHttps(certificate));
    }
});

var info = new ServerInfo(
    ServerIdentity.LoadOrCreate(db),
    string.IsNullOrWhiteSpace(server.Name) ? Environment.MachineName : server.Name.Trim(),
    server.SecurePort,
    certificate is null ? null : ServerCertificate.Fingerprint(certificate),
    server.WebAdmin,
    NetworkAddresses.Local);
builder.Services.AddSingleton(info);
builder.Services.AddSingleton<IDeviceStore>(new DeviceStore(db));
builder.Services.AddSingleton<IAdminPasswordStore>(new AdminPasswordFile(dataDir));
builder.Services.AddSingleton(db);
builder.Services.AddSingleton(sp => new LibraryStore(sp.GetRequiredService<OffscreenDb>()));
builder.Services.AddSingleton<ILibraryStore>(sp => sp.GetRequiredService<LibraryStore>());
builder.Services.AddSingleton<IContentEntryStore>(sp => sp.GetRequiredService<LibraryStore>());
builder.Services.AddSingleton<ICatalogStore>(new CatalogStore(db));
builder.Services.AddSingleton<ISecretStore>(secrets);
builder.Services.AddSingleton<ISourceProvider, LocalSourceProvider>();
builder.Services.AddSingleton<ISourceProvider, SmbSourceProvider>();
builder.Services.AddSingleton<IShareBrowser, SmbSourceProvider>();
builder.Services.AddSingleton<SourceProviders>();
builder.Services.AddSingleton<Scanner>();
var extensions = builder.Configuration.GetSection(ExtensionOptions.Section).Get<ExtensionOptions>()
    ?? new ExtensionOptions();
builder.Services.AddSingleton(sp => new ExtensionHost(logger: sp.GetRequiredService<ILogger<ExtensionHost>>()));
builder.Services.AddSingleton(sp => BundledExtensions.LoadContentSources(
    extensions, sp.GetRequiredService<ExtensionHost>(), sp.GetRequiredService<ILoggerFactory>()));
builder.Services.AddSingleton(new ContentIndexerOptions { EntriesPerSource = extensions.EntriesPerSource });
builder.Services.AddSingleton<ContentIndexer>();
if (extensions.Index)
{
    builder.Services.AddHostedService<ContentIndexingService>();
}

builder.Services.AddSingleton(new SharedMediaStore(Path.Combine(dataDir, "shared")));
builder.Services.AddOffscreenApi();

var app = builder.Build();

if (!app.Environment.IsDevelopment())
{
    app.UseExceptionHandler();
}

app.UseStatusCodePages();
app.UseOffscreenAccess();
app.UseWebSockets(new WebSocketOptions
{
    // Notices a phone or a TV that left the network without closing.
    KeepAliveInterval = TimeSpan.FromSeconds(10),
    KeepAliveTimeout = TimeSpan.FromSeconds(10),
});
app.MapOffscreenApi();

// Loaded now rather than on the first request.
app.Services.GetRequiredService<ContentSources>();
// Started now, so that the time to set the administrator password counts from the start.
app.Services.GetRequiredService<AdminAccess>();
// Open connections would otherwise hold the shutdown back.
app.Lifetime.ApplicationStopping.Register(app.Services.GetRequiredService<RemoteHub>().CloseAll);
if (certificate is not null)
{
    app.Lifetime.ApplicationStopped.Register(certificate.Dispose);
}

if (info.Shared && server.Discovery)
{
    var announcement = new ServerAnnouncement(new MdnsService(info, ApiEndpoints.Version), info.Addresses);
    app.Lifetime.ApplicationStarted.Register(() =>
    {
        try
        {
            announcement.Start();
        }
        catch (SocketException exception)
        {
            // Clients can still type the address.
            app.Logger.AnnouncementFailed(exception);
        }
    });
    app.Lifetime.ApplicationStopping.Register(announcement.Dispose);
}

if (server.StopOnInputClose)
{
    app.Lifetime.ApplicationStarted.Register(() =>
        _ = Task.Run(() => InputWatcher.StopWhenClosed(Console.OpenStandardInput(), app.Lifetime.StopApplication)));
}

app.Run();

public partial class Program;
