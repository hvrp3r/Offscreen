using System.Text;
using Extism.Sdk;
using Extism.Sdk.Native;
using Microsoft.Extensions.Logging;
using LogLevel = Microsoft.Extensions.Logging.LogLevel;

namespace Offscreen.Extensions.Runtime;

// Replaces functions that Extism links for every module, under their own names: Extism drops the log
// of an extension, and answers a request or a variable with a trap, which stops the extension.
internal sealed partial class SandboxImports(string extension, ExtensionLimits limits, ILogger logger)
{
    private const string Namespace = "extism:host/env";
    private const int Forbidden = 403;

    private const string RequestRefusal =
        "Offscreen refuses the HTTP requests of Extism. Call the http_get host function instead.";

    private int _messages;
    private bool _requestRefused;

    public bool VariableRefused { get; private set; }

    public void BeginCall()
    {
        _messages = 0;
        _requestRefused = false;
        VariableRefused = false;
    }

    public HostFunction[] Link() =>
    [
        Log("log_trace", LogLevel.Trace),
        Log("log_debug", LogLevel.Debug),
        Log("log_info", LogLevel.Information),
        Log("log_warn", LogLevel.Warning),
        Log("log_error", LogLevel.Error),

        // Every level is received, and the logger of the core filters them.
        Function("get_log_level", [], [ExtismValType.I32], (_, _, outputs) =>
        {
            outputs[0].t = ExtismValType.I32;
            outputs[0].v.i32 = 0;
        }),

        // A variable cannot be refused with a result, so the call fails once it has returned.
        Function("var_set", [ExtismValType.I64, ExtismValType.I64], [], (_, _, _) => VariableRefused = true),

        Function("http_request", [ExtismValType.I64, ExtismValType.I64], [ExtismValType.I64], (plugin, _, outputs) =>
        {
            if (!_requestRefused)
            {
                _requestRefused = true;
                LogRequestRefused(extension);
            }

            outputs[0].t = ExtismValType.I64;
            outputs[0].v.i64 = plugin.WriteString(RequestRefusal);
        }),
        Function("http_status_code", [], [ExtismValType.I32], (_, _, outputs) =>
        {
            outputs[0].t = ExtismValType.I32;
            outputs[0].v.i32 = Forbidden;
        }),
    ];

    private HostFunction Log(string name, LogLevel level) =>
        Function(name, [ExtismValType.I64], [], (plugin, inputs, _) =>
        {
            if (!logger.IsEnabled(level) || _messages > limits.LogMessagesPerCall)
            {
                return;
            }

            if (++_messages > limits.LogMessagesPerCall)
            {
                LogSilenced(extension, limits.LogMessagesPerCall);
                return;
            }

            var text = Line(plugin.ReadBytes(inputs[0].v.i64), limits.LogMessageBytes);
            LogMessage(level, extension, text);
        });

    private static HostFunction Function(
        string name, ExtismValType[] parameters, ExtismValType[] results, ExtismFunction body) =>
        new HostFunction(name, parameters, results, null, (plugin, inputs, outputs) =>
        {
            try
            {
                body(plugin, inputs, outputs);
            }
            catch (Exception)
            {
                // Thrown into native code, this would end the process.
            }
        }).WithNamespace(Namespace);

    // An extension cannot forge lines of the core log, nor fill it with one message.
    private static string Line(ReadOnlySpan<byte> message, int limit)
    {
        var end = Math.Min(message.Length, limit);

        // The following bytes of a UTF-8 character start with the bits 10: it is not cut in two.
        while (end > 0 && end < message.Length && (message[end] & 0xC0) == 0x80)
        {
            end--;
        }

        var line = string.Concat(Encoding.UTF8.GetString(message[..end])
            .Select(character => char.IsControl(character) ? ' ' : character));
        return end < message.Length ? $"{line}…" : line;
    }

    [LoggerMessage(Message = "Extension {Extension}: {Text}")]
    private partial void LogMessage(LogLevel level, string extension, string text);

    [LoggerMessage(LogLevel.Warning, "Extension {Extension} wrote more than {Count} messages in one call")]
    private partial void LogSilenced(string extension, int count);

    [LoggerMessage(LogLevel.Warning, "Extension {Extension} tried a request with Extism HTTP, which is refused")]
    private partial void LogRequestRefused(string extension);
}
