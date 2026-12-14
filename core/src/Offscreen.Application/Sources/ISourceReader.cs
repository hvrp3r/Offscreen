using Offscreen.Domain;

namespace Offscreen.Application.Sources;

public interface ISourceReader : IDisposable
{
    Stream Open(string path);
}

internal sealed class PerFileReader(ISourceProvider provider, Source source) : ISourceReader
{
    public Stream Open(string path) => provider.Open(source, path);

    public void Dispose()
    {
    }
}
