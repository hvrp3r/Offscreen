namespace Offscreen.Application.Content;

public sealed record ContentSourceRegistration(string Id, string Name, IContentSource Source);

// The content sources the core offers. It owns them.
public sealed class ContentSources(IReadOnlyList<ContentSourceRegistration> all) : IDisposable
{
    public IReadOnlyList<ContentSourceRegistration> All { get; } = all;

    public IContentSource? Find(string id) => All.FirstOrDefault(registration => registration.Id == id)?.Source;

    public void Dispose()
    {
        foreach (var registration in All)
        {
            (registration.Source as IDisposable)?.Dispose();
        }
    }
}
