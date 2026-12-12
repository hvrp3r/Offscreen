using System.Globalization;
using Microsoft.Data.Sqlite;
using Offscreen.Application.Scanning;
using Offscreen.Domain;

namespace Offscreen.Infrastructure.Persistence;

public sealed class LibraryStore : ILibraryStore
{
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
        cmd.CommandText = "SELECT id, path, size, modified_at FROM media_files WHERE source_id = $sid;";
        cmd.Parameters.AddWithValue("$sid", sourceId);

        var files = new List<StoredFile>();
        using var reader = cmd.ExecuteReader();
        while (reader.Read())
        {
            files.Add(new StoredFile(
                reader.GetInt64(0),
                reader.GetString(1),
                reader.GetInt64(2),
                DateTime.Parse(reader.GetString(3), CultureInfo.InvariantCulture)));
        }
        return files;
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

    public void SetFileHash(long fileId, byte[] hash)
    {
        using var connection = _db.OpenConnection();
        using var cmd = connection.CreateCommand();
        cmd.CommandText = "UPDATE media_files SET quick_hash = $hash WHERE id = $id;";
        cmd.Parameters.AddWithValue("$id", fileId);
        cmd.Parameters.AddWithValue("$hash", hash);
        cmd.ExecuteNonQuery();
    }

    public byte[]? GetFileHash(long fileId)
    {
        using var connection = _db.OpenConnection();
        using var cmd = connection.CreateCommand();
        cmd.CommandText = "SELECT quick_hash FROM media_files WHERE id = $id;";
        cmd.Parameters.AddWithValue("$id", fileId);
        var result = cmd.ExecuteScalar();
        return result is byte[] bytes ? bytes : null;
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
        cmd.CommandText = "INSERT INTO episodes (season_id, file_id, episode_number, title) VALUES ($sid, $fid, $ep, $title);";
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
