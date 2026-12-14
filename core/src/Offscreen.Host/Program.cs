using Offscreen.Api;
using Offscreen.Application.Scanning;
using Offscreen.Application.Secrets;
using Offscreen.Application.Sources;
using Offscreen.Host;
using Offscreen.Infrastructure.Configuration;
using Offscreen.Infrastructure.Persistence;
using Offscreen.Infrastructure.Secrets;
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
if (server.Port is < 1 or > 65535)
{
    throw new InvalidOperationException($"Server:Port must be between 1 and 65535, got {server.Port}.");
}

builder.WebHost.ConfigureKestrel(kestrel =>
{
    if (server.Listen == ListenMode.Network)
    {
        kestrel.ListenAnyIP(server.Port);
    }
    else
    {
        kestrel.ListenLocalhost(server.Port);
    }
});
var dataDir = builder.Configuration["DataDir"]
    ?? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "offscreen");
Directory.CreateDirectory(dataDir);

var db = new OffscreenDb(Path.Combine(dataDir, "offscreen.db"));
using (var migration = db.OpenConnection())
{
    Migrator.Apply(migration);
}

builder.Services.AddSingleton(db);
builder.Services.AddSingleton<ILibraryStore>(sp => new LibraryStore(sp.GetRequiredService<OffscreenDb>()));
builder.Services.AddSingleton<ISecretStore>(new EncryptedSecretStore(dataDir));
builder.Services.AddSingleton<ISourceProvider, LocalSourceProvider>();
builder.Services.AddSingleton<ISourceProvider, SmbSourceProvider>();
builder.Services.AddSingleton<IShareBrowser, SmbSourceProvider>();
builder.Services.AddSingleton<SourceProviders>();
builder.Services.AddSingleton<Scanner>();
builder.Services.AddOffscreenApi();

var app = builder.Build();

if (!app.Environment.IsDevelopment())
{
    app.UseExceptionHandler();
}

app.UseStatusCodePages();
app.MapOffscreenApi();

if (server.StopOnInputClose)
{
    app.Lifetime.ApplicationStarted.Register(() =>
        _ = Task.Run(() => InputWatcher.StopWhenClosed(Console.OpenStandardInput(), app.Lifetime.StopApplication)));
}

app.Run();

public partial class Program;
