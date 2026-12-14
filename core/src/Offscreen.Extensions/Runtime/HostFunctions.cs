using Extism.Sdk;
using Extism.Sdk.Native;
using Offscreen.Extensions.Network;

namespace Offscreen.Extensions.Runtime;

// Every host function belongs to a permission. Without it the function is not linked, and a module
// that imports it does not load.
internal static class HostFunctions
{
    private const int MaxRequestBytes = 8 * 1024;

    private static readonly Dictionary<string, string> PermissionByName = new(StringComparer.Ordinal)
    {
        ["http_get"] = ExtensionPermissions.Network,
    };

    public static HostFunction[] Link(IReadOnlySet<string> permissions, HttpGateway gateway) =>
        permissions.Contains(ExtensionPermissions.Network) ? [HttpGet(gateway)] : [];

    public static string? PermissionFor(string name) => PermissionByName.GetValueOrDefault(name);

    // Takes and returns the offset of a JSON block in the extension memory.
    private static HostFunction HttpGet(HttpGateway gateway) => new(
        "http_get",
        [ExtismValType.I64],
        [ExtismValType.I64],
        null,
        (plugin, inputs, outputs) =>
        {
            outputs[0].t = ExtismValType.I64;
            try
            {
                var offset = inputs[0].v.i64;
                var request = plugin.BlockLength(offset) is > 0 and <= MaxRequestBytes
                    ? plugin.ReadString(offset)
                    : "{}";
                outputs[0].v.i64 = plugin.WriteString(gateway.Get(request));
            }
            catch (Exception)
            {
                // No memory left for the answer. Thrown into native code, this would end the process.
                outputs[0].v.i64 = 0;
            }
        });
}
