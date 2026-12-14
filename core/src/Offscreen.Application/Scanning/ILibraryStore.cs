using Offscreen.Domain;

namespace Offscreen.Application.Scanning;

public interface ILibraryStore
{
    IReadOnlyList<Source> GetSources();
    Source? GetSource(long id);
    Source AddSource(string name, string kind, string uri);
    void RemoveSource(long id);

    IReadOnlyList<StoredFile> GetFiles(long sourceId);
    FileLocation? GetFile(long fileId);
    long InsertFile(long sourceId, FileSnapshot snapshot);
    void UpdateFile(long fileId, FileSnapshot snapshot);
    void MoveFile(long fileId, string newPath);
    void RemoveFile(long fileId);
    void SetFileHash(long fileId, byte[]? hash);

    void InsertMovie(long fileId, string title, int? year);
    void InsertEpisode(long fileId, string seriesTitle, int season, int episode, string? episodeTitle);
    void InsertTrack(
        long fileId, string title, string? artist, string? album, int? trackNumber, int discNumber = 1);

    IReadOnlyList<Movie> GetMovies();
    MovieDetail? GetMovieDetail(long id);
    // Records which version of a film was last played. False when the film has no such version.
    bool MarkVersionUsed(long movieId, long versionId, DateTimeOffset at);
    IReadOnlyList<Series> GetAllSeries();
    IReadOnlyList<Album> GetAlbums();
    IReadOnlyList<RecentItem> GetRecentlyAdded(int limit);
}

public sealed record FileLocation(long SourceId, string Path, DateTime ModifiedAt);

public sealed record StoredFile(long Id, string Path, long Size, DateTime ModifiedAt, byte[]? QuickHash);

public sealed record RecentItem(string Kind, long Id, string Title, int? Year, DateTime AddedAt);
