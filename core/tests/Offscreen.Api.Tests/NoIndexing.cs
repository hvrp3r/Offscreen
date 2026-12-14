using System.Runtime.CompilerServices;

namespace Offscreen.Api.Tests;

internal static class NoIndexing
{
    // The cores under test load the bundled extensions, which must not reach the Internet.
    [ModuleInitializer]
    internal static void Disable() => Environment.SetEnvironmentVariable("OFFSCREEN_Extensions__Index", "false");
}
