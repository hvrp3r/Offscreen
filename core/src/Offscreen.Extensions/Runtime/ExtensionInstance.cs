using Extism.Sdk;
using Microsoft.Extensions.Logging;
using LogLevel = Microsoft.Extensions.Logging.LogLevel;
using Offscreen.Extensions.Manifests;
using Offscreen.Extensions.Network;

namespace Offscreen.Extensions.Runtime;

// One loaded extension. Calls run one at a time, and a call that traps or exceeds a limit
// unloads the module for good.
public sealed partial class ExtensionInstance : IDisposable
{
    private const string VariableRefusal = "Var.set is refused: an extension keeps no variables.";

    private static readonly TimeSpan WatchdogDelay = TimeSpan.FromSeconds(1);

    private readonly SemaphoreSlim _gate = new(1, 1);
    private readonly ExtensionLimits _limits;
    private readonly HttpGateway _gateway;
    private readonly SandboxImports _imports;
    private readonly ILogger _logger;
    private Plugin? _plugin;
    private HostFunction[] _functions;

    internal ExtensionInstance(
        ExtensionManifest manifest,
        Plugin plugin,
        HostFunction[] functions,
        HttpGateway gateway,
        SandboxImports imports,
        ExtensionLimits limits,
        ILogger logger)
    {
        Manifest = manifest;
        _plugin = plugin;
        _functions = functions;
        _gateway = gateway;
        _imports = imports;
        _limits = limits;
        _logger = logger;
    }

    public ExtensionManifest Manifest { get; }

    public bool IsStopped => _plugin is null;

    public bool Exports(string function)
    {
        _gate.Wait();
        try
        {
            return _plugin?.FunctionExists(function) ?? false;
        }
        finally
        {
            _gate.Release();
        }
    }

    // The token cancels the wait for earlier calls. A running call is bounded by its timeout.
    public async Task<string> CallAsync(string function, string input, CancellationToken cancellationToken = default)
    {
        await _gate.WaitAsync(cancellationToken);
        try
        {
            var plugin = _plugin
                ?? throw new ExtensionException(ExtensionError.Stopped, $"{Manifest.Id} is stopped.");
            if (!plugin.FunctionExists(function))
            {
                throw new ExtensionException(ExtensionError.Failed, $"{Manifest.Id} has no {function} function.");
            }

            return await RunAsync(plugin, function, input);
        }
        finally
        {
            _gate.Release();
        }
    }

    public void Dispose()
    {
        _gate.Wait();
        try
        {
            Unload();
        }
        finally
        {
            _gate.Release();
        }
    }

    // The Extism timeout only interrupts WebAssembly code: a module blocked inside a WASI call, such
    // as a sleep, ignores it. The call therefore runs on its own thread, which can be abandoned.
    private async Task<string> RunAsync(Plugin plugin, string function, string input)
    {
        var call = new TaskCompletionSource<string>(TaskCreationOptions.RunContinuationsAsynchronously);
        var thread = new Thread(() =>
        {
            try
            {
                _gateway.BeginCall();
                _imports.BeginCall();
                call.SetResult(plugin.Call(function, input));
            }
            catch (Exception exception)
            {
                call.SetException(exception);
            }
        })
        {
            IsBackground = true,
            Name = $"extension {Manifest.Id}",
        };
        thread.Start();

        using var watchdog = new CancellationTokenSource();
        var expired = Task.Delay(_limits.CallTimeout + WatchdogDelay, watchdog.Token);
        if (await Task.WhenAny(call.Task, expired) == expired)
        {
            var functions = _functions;
            _plugin = null;
            _functions = [];
            _ = call.Task.ContinueWith(
                finished =>
                {
                    _ = finished.Exception;
                    Free(plugin, functions);
                },
                TaskScheduler.Default);
            LogStopped(Manifest.Id, function, "timeout");
            throw new ExtensionException(ExtensionError.Stopped, $"{Manifest.Id} was stopped: timeout.");
        }

        await watchdog.CancelAsync();
        string output;
        try
        {
            output = await call.Task;
        }
        catch (ExtismException exception) when (IsFault(exception.Message))
        {
            Unload();
            LogStopped(Manifest.Id, function, exception.Message);
            throw new ExtensionException(
                ExtensionError.Stopped, $"{Manifest.Id} was stopped: {Reason(exception.Message)}.", exception);
        }
        catch (ExtismException exception)
        {
            LogFailed(Manifest.Id, function, exception.Message);
            throw new ExtensionException(ExtensionError.Failed, Reason(exception.Message), exception);
        }

        if (_imports.VariableRefused)
        {
            LogFailed(Manifest.Id, function, VariableRefusal);
            throw new ExtensionException(ExtensionError.Failed, VariableRefusal);
        }

        return output;
    }

    // Extism reports traps and exceeded limits in these words. Anything else is an error that the
    // extension raised itself, and it can be called again.
    private static bool IsFault(string message) =>
        message.StartsWith("timeout", StringComparison.Ordinal)
        || message.StartsWith("oom", StringComparison.Ordinal)
        || message.StartsWith("error while executing", StringComparison.Ordinal);

    private static string Reason(string message)
    {
        if (message.StartsWith("oom", StringComparison.Ordinal))
        {
            return "memory limit exceeded";
        }

        if (message.StartsWith("error while executing", StringComparison.Ordinal))
        {
            return "trap";
        }

        var exitCode = message.LastIndexOf(". Exit Code:", StringComparison.Ordinal);
        return exitCode < 0 ? message : message[..exitCode];
    }

    private void Unload()
    {
        if (_plugin is { } plugin)
        {
            Free(plugin, _functions);
            _plugin = null;
            _functions = [];
        }
    }

    private static void Free(Plugin plugin, HostFunction[] functions)
    {
        plugin.Dispose();
        foreach (var function in functions)
        {
            function.Dispose();
        }
    }

    [LoggerMessage(LogLevel.Error, "Extension {Extension} was stopped in {Function}: {Reason}")]
    private partial void LogStopped(string extension, string function, string reason);

    [LoggerMessage(LogLevel.Warning, "Extension {Extension} failed in {Function}: {Reason}")]
    private partial void LogFailed(string extension, string function, string reason);
}
