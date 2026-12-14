namespace Offscreen.Host;

public sealed class ExtensionOptions
{
    public const string Section = "Extensions";

    /// <summary>Where the bundled packages are, beside the core by default.</summary>
    public string? Directory { get; set; }

    /// <summary>The permissions granted to each extension, by id.</summary>
    public Dictionary<string, string[]> Grants { get; set; } = [];
}
