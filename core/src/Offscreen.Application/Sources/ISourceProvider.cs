using Offscreen.Application.Scanning;
using Offscreen.Domain;

namespace Offscreen.Application.Sources;

public interface ISourceProvider
{
    string Kind { get; }

    string Normalize(string uri);

    void Probe(string uri, SourceCredentials? credentials);

    // Must throw rather than return a partial listing: missing entries are deleted from the library.
    IEnumerable<FileSnapshot> Enumerate(Source source);

    Stream Open(Source source, string path);

    // For reading many files in a row, one at a time. Remote providers share a connection between them.
    ISourceReader OpenReader(Source source) => new PerFileReader(this, source);
}
