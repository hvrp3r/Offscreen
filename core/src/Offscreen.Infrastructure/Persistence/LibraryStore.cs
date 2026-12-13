using System.Globalization;
using Microsoft.Data.Sqlite;
using Offscreen.Application.Scanning;
using Offscreen.Domain;

namespace Offscreen.Infrastructure.Persistence;

public sealed class LibraryStore : ILibraryStore
{
    // Items outlive their files to keep their history, but are not listed without one.
    private const string SeriesHasFile = """
        EXISTS (SELECT 1 FROM seasons JOIN episodes ON episodes.season_id = seasons.id
                WHERE seasons.series_id = series.id AND episodes.file_id IS NOT NULL)
        """;
    private const string AlbumHasFile =
        "EXISTS (SELECT 1 FROM tracks WHERE tracks.album_id = albums.id AND tracks.file_id IS NOT NULL)";

    private readonly OffscreenDb _db;

    public LibraryStore(OffscreenDb db) => _db = db;

    public IReadOnlyList<Source> GetSources()
    {
        using var connection = _db.OpenConnection();
        using var cmd = connection.CreateCommand();
        cmd.CommandText = "SELECT id, name, kind, uri, added_at FROM sources ORDER BY name;";
        return ReadSources(cmd);
    }

    public Source? GetSource(long id)
    {
        using var connection = _db.OpenConnection();
        using var cmd = connection.CreateCommand();
        cmd.CommandText = "SELECT id, name, kind, uri, added_at FROM sources WHERE id = $id;";
        cmd.Parameters.AddWithValue("$id", id);
        var list = ReadSources(cmd);
        return list.Count > 0 ? list[0] : null;
    }

    public Source AddSource(string name, string kind, string uri)
    {
        using var connection = _db.OpenConnection();
        using var cmd = connection.CreateCommand();
        cmd.CommandText = """
            INSERT INTO sources (name, kind, uri) VALUES ($name, $kind, $uri)
            RETURNING id, name, kind, uri, added_at;
            """;
        cmd.Parameters.AddWithValue("$name", name);
        cmd.Parameters.AddWithValue("$kind", kind);
        cmd.Parameters.AddWithValue("$uri", uri);
        return ReadSources(cmd)[0];
    }

    public void RemoveSource(long id)
    {
        using var connection = _db.OpenConnection();
        using var cmd = connection.CreateCommand();
        cmd.CommandText = "DELETE FROM sources WHERE id = $id;";
        cmd.Parameters.AddWithValue("$id", id);
        cmd.ExecuteNonQuery();
    }

    public IReadOnlyList<StoredFile> GetFiles(long sourceId)
    {
        using var connection = _db.OpenConnection();
        using var cmd = connection.CreateCommand();
        cmd.CommandText = "SELECT id, path, size, modified_at, quick_hash FROM media_files WHERE source_id = $sid;";
        cmd.Parameters.AddWithValue("$sid", sourceId);

        var files = new List<StoredFile>();
        using var reader = cmd.ExecuteReader();
        while (reader.Read())
        {
            files.Add(new StoredFile(
                reader.GetInt64(0),
                reader.GetString(1),
                reader.GetInt64(2),
                DateTime.Parse(reader.GetString(3), CultureInfo.InvariantCulture, DateTimeStyles.RoundtripKind),
                reader.IsDBNull(4) ? null : reader.GetFieldValue<byte[]>(4)));
        }
        return files;
    }

    public FileLocation? GetFile(long fileId)
    {
        using var connection = _db.OpenConnection();
        using var cmd = connection.CreateCommand();
        cmd.CommandText = "SELECT source_id, path, modified_at FROM media_files WHERE id = $id;";
        cmd.Parameters.AddWithValue("$id", fileId);

        using var reader = cmd.ExecuteReader();
        return reader.Read()
            ? new FileLocation(
                reader.GetInt64(0),
                reader.GetString(1),
                DateTime.Parse(reader.GetString(2), CultureInfo.InvariantCulture, DateTimeStyles.RoundtripKind))
            : null;
    }

    public long InsertFile(long sourceId, FileSnapshot snapshot)
    {
        using var connection = _db.OpenConnection();
        using var cmd = connection.CreateCommand();
        cmd.CommandText = """
            INSERT INTO media_files (source_id, path, size, modified_at)
            VALUES ($sid, $path, $size, $mtime)
            RETURNING id;
            """;
        cmd.Parameters.AddWithValue("$sid", sourceId);
        cmd.Parameters.AddWithValue("$path", snapshot.Path);
        cmd.Parameters.AddWithValue("$size", snapshot.Size);
        cmd.Parameters.AddWithValue("$mtime", snapshot.ModifiedAt.ToString("O"));
        return (long)cmd.ExecuteScalar()!;
    }

    public void UpdateFile(long fileId, FileSnapshot snapshot)
    {
        using var connection = _db.OpenConnection();
        using var cmd = connection.CreateCommand();
        cmd.CommandText = "UPDATE media_files SET size = $size, modified_at = $mtime, scanned_at = datetime('now') WHERE id = $id;";
        cmd.Parameters.AddWithValue("$id", fileId);
        cmd.Parameters.AddWithValue("$size", snapshot.Size);
        cmd.Parameters.AddWithValue("$mtime", snapshot.ModifiedAt.ToString("O"));
        cmd.ExecuteNonQuery();
    }

    public void MoveFile(long fileId, string newPath)
    {
        using var connection = _db.OpenConnection();
        using var cmd = connection.CreateCommand();
        cmd.CommandText = "UPDATE media_files SET path = $path WHERE id = $id;";
        cmd.Parameters.AddWithValue("$id", fileId);
        cmd.Parameters.AddWithValue("$path", newPath);
        cmd.ExecuteNonQuery();
    }

    public void RemoveFile(long fileId)
    {
        using var connection = _db.OpenConnection();
        using var cmd = connection.CreateCommand();
        cmd.CommandText = "DELETE FROM media_files WHERE id = $id;";
        cmd.Parameters.AddWithValue("$id", fileId);
        cmd.ExecuteNonQuery();
    }

    public void SetFileHash(long fileId, byte[]? hash)
    {
        using var connection = _db.OpenConnection();
        using var cmd = connection.CreateCommand();
        cmd.CommandText = "UPDATE media_files SET quick_hash = $hash WHERE id = $id;";
        cmd.Parameters.AddWithValue("$id", fileId);
        cmd.Parameters.AddWithValue("$hash", (object?)hash ?? DBNull.Value);
        cmd.ExecuteNonQuery();
    }

    public void InsertMovie(long fileId, string title, int? year)
    {
        using var connection = _db.OpenConnection();
        using var cmd = connection.CreateCommand();
        cmd.CommandText = "INSERT INTO movies (file_id, title, year) VALUES ($fid, $title, $year);";
        cmd.Parameters.AddWithValue("$fid", fileId);
        cmd.Parameters.AddWithValue("$title", title);
        cmd.Parameters.AddWithValue("$year", year.HasValue ? year.Value : DBNull.Value);
        cmd.ExecuteNonQuery();
    }

    public void InsertEpisode(long fileId, string seriesTitle, int season, int episode, string? episodeTitle)
    {
        using var connection = _db.OpenConnection();

        using var findSeries = connection.CreateCommand();
        findSeries.CommandText = "INSERT OR IGNORE INTO series (title) VALUES ($t); SELECT id FROM series WHERE title = $t;";
        findSeries.Parameters.AddWithValue("$t", seriesTitle);
        var seriesId = (long)findSeries.ExecuteScalar()!;

        using var findSeason = connection.CreateCommand();
        findSeason.CommandText = "INSERT OR IGNORE INTO seasons (series_id, season_number) VALUES ($sid, $sn); SELECT id FROM seasons WHERE series_id = $sid AND season_number = $sn;";
        findSeason.Parameters.AddWithValue("$sid", seriesId);
        findSeason.Parameters.AddWithValue("$sn", season);
        var seasonId = (long)findSeason.ExecuteScalar()!;

        using var cmd = connection.CreateCommand();
        cmd.CommandText = """
            INSERT INTO episodes (season_id, file_id, episode_number, title) VALUES ($sid, $fid, $ep, $title)
            ON CONFLICT (season_id, episode_number)
            DO UPDATE SET file_id = excluded.file_id, title = excluded.title WHERE file_id IS NULL;
            """;
        cmd.Parameters.AddWithValue("$sid", seasonId);
        cmd.Parameters.AddWithValue("$fid", fileId);
        cmd.Parameters.AddWithValue("$ep", episode);
        cmd.Parameters.AddWithValue("$title", episodeTitle is not null ? episodeTitle : DBNull.Value);
        cmd.ExecuteNonQuery();
    }

    public void InsertTrack(long fileId, string title, string? artist, string? album, int? trackNumber)
    {
        using var connection = _db.OpenConnection();
        long? artistId = null;

        if (artist is not null)
        {
            using var findArtist = connection.CreateCommand();
            findArtist.CommandText = "INSERT OR IGNORE INTO artists (name) VALUES ($n); SELECT id FROM artists WHERE name = $n;";
            findArtist.Parameters.AddWithValue("$n", artist);
            artistId = (long)findArtist.ExecuteScalar()!;
        }

        long? albumId = null;
        if (album is not null)
        {
            using var findAlbum = connection.CreateCommand();
            findAlbum.CommandText = "INSERT OR IGNORE INTO albums (artist_id, title) VALUES ($aid, $t); SELECT id FROM albums WHERE title = $t AND (artist_id = $aid OR ($aid IS NULL AND artist_id IS NULL));";
            findAlbum.Parameters.AddWithValue("$aid", artistId.HasValue ? artistId.Value : DBNull.Value);
            findAlbum.Parameters.AddWithValue("$t", album);
            albumId = (long)findAlbum.ExecuteScalar()!;
        }

        using var cmd = connection.CreateCommand();
        cmd.CommandText = "INSERT INTO tracks (album_id, file_id, artist_id, title, track_number) VALUES ($alid, $fid, $arid, $title, $tn);";
        cmd.Parameters.AddWithValue("$alid", albumId.HasValue ? albumId.Value : DBNull.Value);
        cmd.Parameters.AddWithValue("$fid", fileId);
        cmd.Parameters.AddWithValue("$arid", artistId.HasValue ? artistId.Value : DBNull.Value);
        cmd.Parameters.AddWithValue("$title", title);
        cmd.Parameters.AddWithValue("$tn", trackNumber.HasValue ? trackNumber.Value : DBNull.Value);
        cmd.ExecuteNonQuery();
    }

    public IReadOnlyList<Movie> GetMovies()
    {
        using var connection = _db.OpenConnection();
        using var cmd = connection.CreateCommand();
        cmd.CommandText = "SELECT id, file_id, title, sort_title, year, overview, poster_path, backdrop_path, runtime_minutes, added_at FROM movies WHERE file_id IS NOT NULL ORDER BY COALESCE(sort_title, title);";

        var items = new List<Movie>();
        using var reader = cmd.ExecuteReader();
        while (reader.Read())
        {
            items.Add(new Movie(
                reader.GetInt64(0),
                reader.IsDBNull(1) ? null : reader.GetInt64(1),
                reader.GetString(2),
                reader.IsDBNull(3) ? null : reader.GetString(3),
                reader.IsDBNull(4) ? null : reader.GetInt32(4),
                reader.IsDBNull(5) ? null : reader.GetString(5),
                reader.IsDBNull(6) ? null : reader.GetString(6),
                reader.IsDBNull(7) ? null : reader.GetString(7),
                reader.IsDBNull(8) ? null : reader.GetInt32(8),
                DateTime.Parse(reader.GetString(9), CultureInfo.InvariantCulture)));
        }
        return items;
    }

    public MovieDetail? GetMovieDetail(long id)
    {
        using var connection = _db.OpenConnection();
        using var cmd = connection.CreateCommand();
        cmd.CommandText = """
            SELECT id, title, year, runtime_minutes, poster_path, file_id
            FROM movies
            WHERE id = $id AND file_id IS NOT NULL;
            """;
        cmd.Parameters.AddWithValue("$id", id);

        using var reader = cmd.ExecuteReader();
        if (!reader.Read())
        {
            return null;
        }

        return new MovieDetail(
            reader.GetInt64(0),
            reader.GetString(1),
            reader.IsDBNull(2) ? null : reader.GetInt32(2),
            reader.IsDBNull(3) ? null : reader.GetInt32(3),
            reader.IsDBNull(4) ? null : reader.GetString(4),
            reader.IsDBNull(5) ? null : reader.GetInt64(5));
    }

    public IReadOnlyList<Series> GetAllSeries()
    {
        using var connection = _db.OpenConnection();
        using var cmd = connection.CreateCommand();
        cmd.CommandText = $"SELECT id, title, sort_title, year, overview, poster_path, backdrop_path, added_at FROM series WHERE {SeriesHasFile} ORDER BY COALESCE(sort_title, title);";

        var items = new List<Series>();
        using var reader = cmd.ExecuteReader();
        while (reader.Read())
        {
            items.Add(new Series(
                reader.GetInt64(0),
                reader.GetString(1),
                reader.IsDBNull(2) ? null : reader.GetString(2),
                reader.IsDBNull(3) ? null : reader.GetInt32(3),
                reader.IsDBNull(4) ? null : reader.GetString(4),
                reader.IsDBNull(5) ? null : reader.GetString(5),
                reader.IsDBNull(6) ? null : reader.GetString(6),
                DateTime.Parse(reader.GetString(7), CultureInfo.InvariantCulture)));
        }
        return items;
    }

    public IReadOnlyList<Album> GetAlbums()
    {
        using var connection = _db.OpenConnection();
        using var cmd = connection.CreateCommand();
        cmd.CommandText = $"""
            SELECT id, artist_id, title, sort_title, year, cover_path, added_at
            FROM albums
            WHERE {AlbumHasFile}
            ORDER BY COALESCE(sort_title, title);
            """;

        var items = new List<Album>();
        using var reader = cmd.ExecuteReader();
        while (reader.Read())
        {
            items.Add(new Album(
                reader.GetInt64(0),
                reader.IsDBNull(1) ? null : reader.GetInt64(1),
                reader.GetString(2),
                reader.IsDBNull(3) ? null : reader.GetString(3),
                reader.IsDBNull(4) ? null : reader.GetInt32(4),
                reader.IsDBNull(5) ? null : reader.GetString(5),
                DateTime.Parse(reader.GetString(6), CultureInfo.InvariantCulture)));
        }
        return items;
    }

    public IReadOnlyList<RecentItem> GetRecentlyAdded(int limit)
    {
        using var connection = _db.OpenConnection();
        using var cmd = connection.CreateCommand();
        cmd.CommandText = $"""
            SELECT kind, id, title, year, added_at FROM (
                SELECT 'movie' AS kind, id, title, year, added_at FROM movies WHERE file_id IS NOT NULL
                UNION ALL
                SELECT 'series' AS kind, id, title, year, added_at FROM series WHERE {SeriesHasFile}
                UNION ALL
                SELECT 'album' AS kind, id, title, year, added_at FROM albums WHERE {AlbumHasFile}
            )
            ORDER BY added_at DESC
            LIMIT $limit;
            """;
        cmd.Parameters.AddWithValue("$limit", limit);

        var items = new List<RecentItem>();
        using var reader = cmd.ExecuteReader();
        while (reader.Read())
        {
            items.Add(new RecentItem(
                reader.GetString(0),
                reader.GetInt64(1),
                reader.GetString(2),
                reader.IsDBNull(3) ? null : reader.GetInt32(3),
                DateTime.Parse(reader.GetString(4), CultureInfo.InvariantCulture)));
        }
        return items;
    }

    private static List<Source> ReadSources(SqliteCommand cmd)
    {
        var sources = new List<Source>();
        using var reader = cmd.ExecuteReader();
        while (reader.Read())
        {
            sources.Add(new Source(
                reader.GetInt64(0),
                reader.GetString(1),
                reader.GetString(2),
                reader.GetString(3),
                DateTime.Parse(reader.GetString(4), CultureInfo.InvariantCulture)));
        }
        return sources;
    }
}
