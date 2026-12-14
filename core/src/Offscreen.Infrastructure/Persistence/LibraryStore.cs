using System.Globalization;
using Microsoft.Data.Sqlite;
using Offscreen.Application.Content;
using Offscreen.Application.Scanning;
using Offscreen.Domain;

namespace Offscreen.Infrastructure.Persistence;

public sealed class LibraryStore : ILibraryStore, IContentEntryStore
{
    // Items outlive their files to keep their history, but are not listed without one.
    private const string SeriesHasFile = """
        EXISTS (SELECT 1 FROM seasons JOIN episodes ON episodes.season_id = seasons.id
                WHERE seasons.series_id = series.id AND episodes.file_id IS NOT NULL)
        """;
    private const string AlbumHasFile =
        "EXISTS (SELECT 1 FROM tracks WHERE tracks.album_id = albums.id AND tracks.file_id IS NOT NULL)";
    private const string MovieHasVersion =
        "EXISTS (SELECT 1 FROM movie_versions WHERE movie_versions.movie_id = movies.id)";
    private const string MovieHasFile = """
        EXISTS (SELECT 1 FROM movie_versions
                WHERE movie_versions.movie_id = movies.id AND movie_versions.file_id IS NOT NULL)
        """;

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
        using var transaction = connection.BeginTransaction();

        using var movie = connection.CreateCommand();
        movie.Transaction = transaction;
        movie.CommandText = "INSERT INTO movies (title, year) VALUES ($title, $year) RETURNING id;";
        movie.Parameters.AddWithValue("$title", title);
        movie.Parameters.AddWithValue("$year", year.HasValue ? year.Value : DBNull.Value);
        var movieId = (long)movie.ExecuteScalar()!;

        using var version = connection.CreateCommand();
        version.Transaction = transaction;
        version.CommandText = "INSERT INTO movie_versions (movie_id, file_id) VALUES ($mid, $fid);";
        version.Parameters.AddWithValue("$mid", movieId);
        version.Parameters.AddWithValue("$fid", fileId);
        version.ExecuteNonQuery();

        transaction.Commit();
    }

    public void InsertEpisode(long fileId, string seriesTitle, int season, int episode, string? episodeTitle)
    {
        using var connection = _db.OpenConnection();

        using var findSeries = connection.CreateCommand();
        // Titles are not unique in the table, so there is no conflict to ignore.
        findSeries.CommandText = """
            INSERT INTO series (title) SELECT $t WHERE NOT EXISTS (SELECT 1 FROM series WHERE title = $t);
            SELECT id FROM series WHERE title = $t;
            """;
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

    public void InsertTrack(
        long fileId, string title, string? artist, string? album, int? trackNumber, int discNumber = 1)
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
            findAlbum.CommandText = """
                INSERT INTO albums (artist_id, title) SELECT $aid, $t
                    WHERE NOT EXISTS (SELECT 1 FROM albums WHERE title = $t AND artist_id IS $aid);
                SELECT id FROM albums WHERE title = $t AND artist_id IS $aid;
                """;
            findAlbum.Parameters.AddWithValue("$aid", artistId.HasValue ? artistId.Value : DBNull.Value);
            findAlbum.Parameters.AddWithValue("$t", album);
            albumId = (long)findAlbum.ExecuteScalar()!;
        }

        using var cmd = connection.CreateCommand();
        cmd.CommandText = """
            INSERT INTO tracks (album_id, file_id, artist_id, title, track_number, disc_number)
            VALUES ($alid, $fid, $arid, $title, $tn, $disc);
            """;
        cmd.Parameters.AddWithValue("$disc", discNumber);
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
        cmd.CommandText = $"""
            SELECT id, title, sort_title, year, overview, poster_path, backdrop_path, runtime_minutes, added_at,
                (SELECT content_entries.poster_url FROM movie_versions
                 JOIN content_entries ON content_entries.id = movie_versions.content_entry_id
                 WHERE movie_versions.movie_id = movies.id AND content_entries.poster_url IS NOT NULL
                 ORDER BY movie_versions.id LIMIT 1),
                CASE WHEN {MovieHasFile} THEN NULL ELSE
                    (SELECT content_entries.license_name FROM movie_versions
                     JOIN content_entries ON content_entries.id = movie_versions.content_entry_id
                     WHERE movie_versions.movie_id = movies.id
                     ORDER BY movie_versions.id LIMIT 1)
                END
            FROM movies
            WHERE {MovieHasVersion}
            ORDER BY COALESCE(sort_title, title) COLLATE NOCASE;
            """;

        var items = new List<Movie>();
        using var reader = cmd.ExecuteReader();
        while (reader.Read())
        {
            items.Add(new Movie(
                reader.GetInt64(0),
                reader.GetString(1),
                Text(reader, 2),
                reader.IsDBNull(3) ? null : reader.GetInt32(3),
                Text(reader, 4),
                Text(reader, 5),
                Text(reader, 6),
                reader.IsDBNull(7) ? null : reader.GetInt32(7),
                DateTime.Parse(reader.GetString(8), CultureInfo.InvariantCulture),
                Text(reader, 9),
                Text(reader, 10)));
        }
        return items;
    }

    public MovieDetail? GetMovieDetail(long id)
    {
        using var connection = _db.OpenConnection();
        var versions = GetVersions(connection, id);
        if (versions.Count == 0)
        {
            return null;
        }

        using var cmd = connection.CreateCommand();
        cmd.CommandText = "SELECT id, title, year, runtime_minutes, poster_path FROM movies WHERE id = $id;";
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
            Text(reader, 4),
            versions);
    }

    public bool MarkVersionUsed(long movieId, long versionId, DateTimeOffset at)
    {
        using var connection = _db.OpenConnection();
        using var cmd = connection.CreateCommand();
        cmd.CommandText = "UPDATE movie_versions SET used_at = $at WHERE id = $id AND movie_id = $mid;";
        cmd.Parameters.AddWithValue("$id", versionId);
        cmd.Parameters.AddWithValue("$mid", movieId);
        cmd.Parameters.AddWithValue("$at", Timestamp(at));
        return cmd.ExecuteNonQuery() > 0;
    }

    public void SaveContentEntries(string extensionId, IReadOnlyList<ContentItem> items, DateTimeOffset seenAt)
    {
        using var connection = _db.OpenConnection();
        using var transaction = connection.BeginTransaction();
        foreach (var item in items)
        {
            var entryId = SaveEntry(connection, transaction, extensionId, item, seenAt);
            SaveEntryFilm(connection, transaction, entryId, item);
        }
        transaction.Commit();
    }

    public void PruneContentEntries(string extensionId, DateTimeOffset seenBefore, int keep)
    {
        using var connection = _db.OpenConnection();
        using var cmd = connection.CreateCommand();
        cmd.CommandText = """
            DELETE FROM content_entries
            WHERE extension_id = $extension AND (last_seen_at < $before OR id NOT IN (
                SELECT id FROM content_entries WHERE extension_id = $extension
                ORDER BY last_seen_at DESC, id LIMIT $keep));
            """;
        cmd.Parameters.AddWithValue("$extension", extensionId);
        cmd.Parameters.AddWithValue("$before", Timestamp(seenBefore));
        cmd.Parameters.AddWithValue("$keep", keep);
        cmd.ExecuteNonQuery();
    }

    private static long SaveEntry(
        SqliteConnection connection, SqliteTransaction transaction,
        string extensionId, ContentItem item, DateTimeOffset seenAt)
    {
        using var cmd = connection.CreateCommand();
        cmd.Transaction = transaction;
        cmd.CommandText = """
            INSERT INTO content_entries (extension_id, item_id, title, year, duration_seconds,
                license_name, license_url, credit, poster_url, page_url, last_seen_at)
            VALUES ($extension, $item, $title, $year, $duration,
                $license, $licenseUrl, $credit, $poster, $page, $seen)
            ON CONFLICT (extension_id, item_id) DO UPDATE SET
                title = excluded.title, year = excluded.year, duration_seconds = excluded.duration_seconds,
                license_name = excluded.license_name, license_url = excluded.license_url,
                credit = excluded.credit, poster_url = excluded.poster_url, page_url = excluded.page_url,
                last_seen_at = excluded.last_seen_at
            RETURNING id;
            """;
        cmd.Parameters.AddWithValue("$extension", extensionId);
        cmd.Parameters.AddWithValue("$item", item.Id);
        cmd.Parameters.AddWithValue("$title", item.Title);
        cmd.Parameters.AddWithValue("$year", (object?)item.Year ?? DBNull.Value);
        cmd.Parameters.AddWithValue("$duration", (object?)item.DurationSeconds ?? DBNull.Value);
        cmd.Parameters.AddWithValue("$license", item.License.Name);
        cmd.Parameters.AddWithValue("$licenseUrl", item.License.Url.AbsoluteUri);
        cmd.Parameters.AddWithValue("$credit", (object?)item.Credit ?? DBNull.Value);
        cmd.Parameters.AddWithValue("$poster", (object?)item.PosterUrl?.AbsoluteUri ?? DBNull.Value);
        cmd.Parameters.AddWithValue("$page", (object?)item.PageUrl?.AbsoluteUri ?? DBNull.Value);
        cmd.Parameters.AddWithValue("$seen", Timestamp(seenAt));
        return (long)cmd.ExecuteScalar()!;
    }

    // Nothing identifies films yet, so a new entry is a film of its own.
    private static void SaveEntryFilm(
        SqliteConnection connection, SqliteTransaction transaction, long entryId, ContentItem item)
    {
        using var find = connection.CreateCommand();
        find.Transaction = transaction;
        find.CommandText = "SELECT movie_id FROM movie_versions WHERE content_entry_id = $eid;";
        find.Parameters.AddWithValue("$eid", entryId);
        var movieId = (long?)find.ExecuteScalar();

        using var movie = connection.CreateCommand();
        movie.Transaction = transaction;
        movie.CommandText = movieId is null
            ? "INSERT INTO movies (title, year, runtime_minutes) VALUES ($title, $year, $runtime) RETURNING id;"
            // A file names its film better than a catalog does.
            : $"UPDATE movies SET title = $title, year = $year, runtime_minutes = $runtime WHERE id = $id AND NOT {MovieHasFile};";
        movie.Parameters.AddWithValue("$id", (object?)movieId ?? DBNull.Value);
        movie.Parameters.AddWithValue("$title", item.Title);
        movie.Parameters.AddWithValue("$year", (object?)item.Year ?? DBNull.Value);
        movie.Parameters.AddWithValue(
            "$runtime", item.DurationSeconds is > 0 and var seconds ? Math.Max(1, (seconds + 30) / 60) : DBNull.Value);

        if (movieId is not null)
        {
            movie.ExecuteNonQuery();
            return;
        }

        var newId = (long)movie.ExecuteScalar()!;
        using var version = connection.CreateCommand();
        version.Transaction = transaction;
        version.CommandText = "INSERT INTO movie_versions (movie_id, content_entry_id) VALUES ($mid, $eid);";
        version.Parameters.AddWithValue("$mid", newId);
        version.Parameters.AddWithValue("$eid", entryId);
        version.ExecuteNonQuery();
    }

    // A local file, then a network file, then a content source.
    private static List<MovieVersion> GetVersions(SqliteConnection connection, long movieId)
    {
        using var cmd = connection.CreateCommand();
        cmd.CommandText = """
            SELECT v.id, v.used_at, f.id, f.path, f.size, s.name,
                e.extension_id, e.item_id, e.license_name, e.license_url, e.credit, e.poster_url, e.page_url
            FROM movie_versions v
            LEFT JOIN media_files f ON f.id = v.file_id
            LEFT JOIN sources s ON s.id = f.source_id
            LEFT JOIN content_entries e ON e.id = v.content_entry_id
            WHERE v.movie_id = $id
            ORDER BY CASE WHEN s.kind = 'local' THEN 0 WHEN s.kind IS NOT NULL THEN 1 ELSE 2 END, v.id;
            """;
        cmd.Parameters.AddWithValue("$id", movieId);

        var versions = new List<MovieVersion>();
        using var reader = cmd.ExecuteReader();
        while (reader.Read())
        {
            var file = reader.IsDBNull(2)
                ? null
                : new FileVersion(
                    reader.GetInt64(2),
                    reader.GetString(3),
                    reader.IsDBNull(4) ? null : reader.GetInt64(4),
                    reader.GetString(5));
            var content = reader.IsDBNull(6)
                ? null
                : new ContentVersion(
                    reader.GetString(6),
                    reader.GetString(7),
                    reader.GetString(8),
                    reader.GetString(9),
                    Text(reader, 10),
                    Text(reader, 11),
                    Text(reader, 12));
            versions.Add(new MovieVersion(
                reader.GetInt64(0),
                reader.IsDBNull(1)
                    ? null
                    : DateTime.Parse(reader.GetString(1), CultureInfo.InvariantCulture, DateTimeStyles.RoundtripKind),
                file,
                content));
        }
        return versions;
    }

    private static string? Text(SqliteDataReader reader, int column) =>
        reader.IsDBNull(column) ? null : reader.GetString(column);

    // Sorts as text in the order of the dates.
    private static string Timestamp(DateTimeOffset at) => at.UtcDateTime.ToString("O", CultureInfo.InvariantCulture);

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
                SELECT 'movie' AS kind, id, title, year, added_at FROM movies WHERE {MovieHasFile}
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
