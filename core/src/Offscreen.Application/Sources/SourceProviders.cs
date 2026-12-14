namespace Offscreen.Application.Sources;

public sealed class SourceProviders
{
    private readonly Dictionary<string, ISourceProvider> _providers;

    public SourceProviders(IEnumerable<ISourceProvider> providers) =>
        _providers = providers.ToDictionary(p => p.Kind, StringComparer.Ordinal);

    public ISourceProvider? Find(string kind) => _providers.GetValueOrDefault(kind);

    public ISourceProvider Get(string kind) =>
        Find(kind) ?? throw new InvalidOperationException($"No source provider for kind '{kind}'.");
}
