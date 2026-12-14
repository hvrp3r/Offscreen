namespace Offscreen.Host;

public sealed class ExtensionOptions
{
    public const string Section = "Extensions";

    /// <summary>Where the bundled packages are, beside the core by default.</summary>
    public string? Directory { get; set; }

    /// <summary>Whether the items of the content sources are listed in the library.</summary>
    public bool Index { get; set; } = true;

    /// <summary>How many items of one source the library keeps.</summary>
    public int EntriesPerSource { get; set; } = 500;

    /// <summary>The permissions granted to each extension, by id.</summary>
    public Dictionary<string, string[]> Grants { get; set; } = [];
}
