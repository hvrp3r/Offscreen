namespace Offscreen.Application.Catalog;

// What is inside a series, an album or an artist. Only what has a file is listed.
public interface ICatalogStore
{
    SeriesDetail? GetSeries(long id);
    AlbumDetail? GetAlbum(long id);
    IReadOnlyList<ArtistSummary> GetArtists();
    ArtistDetail? GetArtist(long id);
    // Tracks of no album, reachable no other way.
    IReadOnlyList<TrackItem> GetLooseTracks();
}
