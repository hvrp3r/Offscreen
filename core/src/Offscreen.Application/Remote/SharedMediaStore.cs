namespace Offscreen.Application.Remote;

public sealed record SharedMedia(string Id, string Name, long Size, string Path);

public sealed class SharedMediaTooLargeException : Exception;

/// <summary>Music a device sent for a player to play. Kept until the next start, the latest ones only.</summary>
public sealed class SharedMediaStore
{
    public const long DefaultMaxSize = 200L * 1024 * 1024;
    public const int Kept = 10;

    private readonly string _directory;
    private readonly Lock _lock = new();
    private readonly List<SharedMedia> _media = [];

    public SharedMediaStore(string directory, long maxSize = DefaultMaxSize)
    {
        _directory = directory;
        MaxSize = maxSize;
        if (Directory.Exists(directory)) Directory.Delete(directory, recursive: true);
    }

    public long MaxSize { get; }

    public async Task<SharedMedia> Add(string name, Stream content, CancellationToken cancellation)
    {
        Directory.CreateDirectory(_directory);
        var id = Guid.CreateVersion7().ToString("N");
        // The name is only shown: the file is named after its id.
        var path = System.IO.Path.Combine(_directory, id + System.IO.Path.GetExtension(name).ToLowerInvariant());
        long size = 0;
        try
        {
            await using var file = File.Create(path);
            var buffer = new byte[81920];
            int read;
            while ((read = await content.ReadAsync(buffer, cancellation)) > 0)
            {
                if ((size += read) > MaxSize) throw new SharedMediaTooLargeException();
                await file.WriteAsync(buffer.AsMemory(0, read), cancellation);
            }
        }
        catch
        {
            File.Delete(path);
            throw;
        }

        var media = new SharedMedia(id, name, size, path);
        lock (_lock)
        {
            _media.Add(media);
            while (_media.Count > Kept)
            {
                TryDelete(_media[0].Path);
                _media.RemoveAt(0);
            }
        }
        return media;
    }

    public SharedMedia? Find(string id)
    {
        lock (_lock) return _media.FirstOrDefault(media => media.Id == id);
    }

    // One being played cannot be deleted on every system: the next start does.
    private static void TryDelete(string path)
    {
        try
        {
            File.Delete(path);
        }
        catch (IOException)
        {
        }
    }
}
