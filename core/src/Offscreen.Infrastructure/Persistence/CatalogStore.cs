using Microsoft.Data.Sqlite;
using Offscreen.Application.Catalog;

namespace Offscreen.Infrastructure.Persistence;

public sealed class CatalogStore : ICatalogStore
{
    private readonly OffscreenDb _db;

    public CatalogStore(OffscreenDb db) => _db = db;

    public SeriesDetail? GetSeries(long id)
    {
        using var connection = _db.OpenConnection();
        var episodes = Read(
            connection,
            """
            SELECT seasons.season_number, seasons.title, episodes.id, episodes.episode_number,
                episodes.title, episodes.overview, episodes.runtime_minutes, episodes.file_id
            FROM seasons
            JOIN episodes ON episodes.season_id = seasons.id
            WHERE seasons.series_id = $id AND episodes.file_id IS NOT NULL
            ORDER BY seasons.season_number = 0, seasons.season_number, episodes.episode_number;
            """,
            id,
            reader => (
                Season: reader.GetInt32(0),
                SeasonTitle: Text(reader, 1),
                Episode: new EpisodeItem(
                    reader.GetInt64(2),
                    reader.GetInt32(3),
                    Text(reader, 4),
                    Text(reader, 5),
                    Number(reader, 6),
                    reader.GetInt64(7))));
        if (episodes.Count == 0)
        {
            return null;
        }

        var seasons = episodes
            .GroupBy(row => (row.Season, row.SeasonTitle))
            .Select(season => new SeasonDetail(
                season.Key.Season, season.Key.SeasonTitle, season.Select(row => row.Episode).ToArray()))
            .ToArray();

        return Read(
            connection,
            "SELECT title, year, overview, poster_path FROM series WHERE id = $id;",
            id,
            reader => new SeriesDetail(
                id, reader.GetString(0), Number(reader, 1), Text(reader, 2), Text(reader, 3), seasons))[0];
    }

    public AlbumDetail? GetAlbum(long id)
    {
        using var connection = _db.OpenConnection();
        var tracks = ReadTracks(connection, "tracks.album_id = $id", id);
        if (tracks.Count == 0)
        {
            return null;
        }

        return Read(
            connection,
            """
            SELECT albums.title, albums.year, albums.cover_path, artists.id, artists.name
            FROM albums
            LEFT JOIN artists ON artists.id = albums.artist_id
            WHERE albums.id = $id;
            """,
            id,
            reader => new AlbumDetail(
                id,
                reader.GetString(0),
                Number(reader, 1),
                Text(reader, 2),
                reader.IsDBNull(3) ? null : reader.GetInt64(3),
                Text(reader, 4),
                InAlbumOrder(tracks).ToArray()))[0];
    }

    public IReadOnlyList<ArtistSummary> GetArtists()
    {
        using var connection = _db.OpenConnection();
        return Read(
            connection,
            """
            SELECT id, name FROM artists
            WHERE EXISTS (SELECT 1 FROM tracks WHERE tracks.artist_id = artists.id AND tracks.file_id IS NOT NULL)
            ORDER BY COALESCE(sort_name, name) COLLATE NOCASE;
            """,
            null,
            reader => new ArtistSummary(reader.GetInt64(0), reader.GetString(1)));
    }

    public ArtistDetail? GetArtist(long id)
    {
        using var connection = _db.OpenConnection();
        var tracks = ReadTracks(connection, "tracks.artist_id = $id", id);
        if (tracks.Count == 0)
        {
            return null;
        }

        var albums = Read(
            connection,
            """
            SELECT id, title, year, cover_path FROM albums
            WHERE id IN (SELECT album_id FROM tracks WHERE artist_id = $id AND file_id IS NOT NULL)
            ORDER BY year, COALESCE(sort_title, title) COLLATE NOCASE;
            """,
            id,
            reader => new ArtistAlbum(reader.GetInt64(0), reader.GetString(1), Number(reader, 2), Text(reader, 3)));
        var albumOrder = albums.Select((album, index) => (album.Id, index)).ToDictionary(a => a.Id, a => a.index);

        // Album by album, then the loose tracks.
        var ordered = tracks
            .GroupBy(row => row.AlbumId)
            .OrderBy(album => album.Key is { } albumId ? albumOrder[albumId] : albumOrder.Count)
            .SelectMany(InAlbumOrder)
            .ToArray();

        return Read(
            connection,
            "SELECT name FROM artists WHERE id = $id;",
            id,
            reader => new ArtistDetail(id, reader.GetString(0), albums, ordered))[0];
    }

    public IReadOnlyList<TrackItem> GetLooseTracks()
    {
        using var connection = _db.OpenConnection();
        return ReadTracks(connection, "tracks.album_id IS NULL", null)
            .OrderBy(row => row.Track.Artist, StringComparer.OrdinalIgnoreCase)
            .ThenBy(row => row.Track.Title, StringComparer.OrdinalIgnoreCase)
            .Select(row => row.Track)
            .ToArray();
    }

    // Numbers restart on each disc, which may only be told apart by its folder.
    private static IEnumerable<TrackItem> InAlbumOrder(IEnumerable<TrackRow> rows) =>
        rows.OrderBy(row => row.Track.DiscNumber)
            .ThenBy(row => row.Path[..Math.Max(0, row.Path.LastIndexOfAny(['/', '\\']))], StringComparer.OrdinalIgnoreCase)
            .ThenBy(row => row.Track.TrackNumber ?? int.MaxValue)
            .ThenBy(row => row.Path, StringComparer.OrdinalIgnoreCase)
            .Select(row => row.Track);

    private static List<TrackRow> ReadTracks(SqliteConnection connection, string condition, long? id) =>
        Read(
            connection,
            $"""
            SELECT tracks.id, tracks.title, tracks.disc_number, tracks.track_number, tracks.duration_ms,
                tracks.file_id, artists.name, albums.title, tracks.album_id, media_files.path
            FROM tracks
            JOIN media_files ON media_files.id = tracks.file_id
            LEFT JOIN artists ON artists.id = tracks.artist_id
            LEFT JOIN albums ON albums.id = tracks.album_id
            WHERE {condition};
            """,
            id,
            reader => new TrackRow(
                new TrackItem(
                    reader.GetInt64(0),
                    reader.GetString(1),
                    reader.GetInt32(2),
                    Number(reader, 3),
                    Number(reader, 4),
                    reader.GetInt64(5),
                    Text(reader, 6),
                    Text(reader, 7)),
                reader.IsDBNull(8) ? null : reader.GetInt64(8),
                reader.GetString(9)));

    private static List<T> Read<T>(
        SqliteConnection connection, string sql, long? id, Func<SqliteDataReader, T> row)
    {
        using var command = connection.CreateCommand();
        command.CommandText = sql;
        if (id is not null)
        {
            command.Parameters.AddWithValue("$id", id);
        }

        var rows = new List<T>();
        using var reader = command.ExecuteReader();
        while (reader.Read())
        {
            rows.Add(row(reader));
        }
        return rows;
    }

    private static string? Text(SqliteDataReader reader, int column) =>
        reader.IsDBNull(column) ? null : reader.GetString(column);

    private static int? Number(SqliteDataReader reader, int column) =>
        reader.IsDBNull(column) ? null : reader.GetInt32(column);

    private sealed record TrackRow(TrackItem Track, long? AlbumId, string Path);
}
