using Offscreen.Application.Scanning;

namespace Offscreen.Application.Tests.Scanning;

public sealed class FilenameRecognizerTests
{

    [Theory]
    [InlineData("/media/Movies/Inception (2010).mkv", "Inception", 2010)]
    [InlineData(@"/media/The.Matrix.1999.1080p.BluRay.mkv", "The Matrix", 1999)]
    [InlineData("/media/Movies/Interstellar (2014) 2160p.mp4", "Interstellar", 2014)]
    public void Recognize_Movie_WithYear(string path, string expectedTitle, int expectedYear)
    {
        var match = FilenameRecognizer.Recognize(path) as FilenameMatch.MovieMatch;

        Assert.NotNull(match);
        Assert.Equal(expectedTitle, match.Title);
        Assert.Equal(expectedYear, match.Year);
    }

    [Theory]
    [InlineData("/media/Movies/tears_of_steel_2012_1080p.mp4", "tears of steel", 2012)]
    [InlineData("/media/Movies/Coffee Run 2020.webm", "Coffee Run", 2020)]
    [InlineData("/media/Movies/The Pillar of Fire (1899).webm", "The Pillar of Fire", 1899)]
    [InlineData("/media/Movies/Une.nuit.terrible.1896.webm", "Une nuit terrible", 1896)]
    [InlineData("/media/Movies/Fantasmagorie (1908)/movie.webm", "Fantasmagorie", 1908)]
    [InlineData("/media/Movies/Le baquet de Mesmer (1905).ogv", "Le baquet de Mesmer", 1905)]
    [InlineData("/media/Movies/Blade Runner 2049 (2017).mkv", "Blade Runner 2049", 2017)]
    [InlineData("/media/Movies/Blade.Runner.2049.2017.mkv", "Blade Runner 2049", 2017)]
    public void Recognize_Movie_TrickyNames(string path, string expectedTitle, int expectedYear)
    {
        var match = FilenameRecognizer.Recognize(path) as FilenameMatch.MovieMatch;

        Assert.NotNull(match);
        Assert.Equal(expectedTitle, match.Title);
        Assert.Equal(expectedYear, match.Year);
    }

    [Theory]
    [InlineData("/media/Movies/Alien.mkv", "Alien")]
    [InlineData("/media/Movies/Alien.1080p.BluRay.x264-GROUP.mkv", "Alien")]
    [InlineData("/media/Movies/Blade Runner 2049.mkv", "Blade Runner 2049")]
    [InlineData("/media/Movies/movie.mkv", "movie")]
    public void Recognize_Movie_WithoutYear(string path, string expectedTitle)
    {
        var match = FilenameRecognizer.Recognize(path) as FilenameMatch.MovieMatch;

        Assert.NotNull(match);
        Assert.Equal(expectedTitle, match.Title);
        Assert.Null(match.Year);
    }

    [Theory]
    [InlineData("/media/TV/Breaking Bad/Breaking.Bad.S01E01.Pilot.mkv", "Breaking Bad", 1, 1, "Pilot")]
    [InlineData(@"/media/Friends S02E14 - The One With the Prom Video.mp4", "Friends", 2, 14, "The One With the Prom Video")]
    [InlineData("/media/TV/The Office S05E03.avi", "The Office", 5, 3, null)]
    [InlineData("/media/TV/Caminandes.S01E01.Llama.Drama.1080p.mp4", "Caminandes", 1, 1, "Llama Drama")]
    [InlineData("/media/TV/Caminandes 1x03 Llamigos.webm", "Caminandes", 1, 3, "Llamigos")]
    [InlineData("/media/TV/Caminandes.S01E02.720p.WEB-DL.mkv", "Caminandes", 1, 2, null)]
    public void Recognize_Episode(string path, string expectedSeries, int expectedSeason, int expectedEpisode, string? expectedTitle)
    {
        var match = FilenameRecognizer.Recognize(path) as FilenameMatch.EpisodeMatch;

        Assert.NotNull(match);
        Assert.Equal(expectedSeries, match.SeriesTitle);
        Assert.Equal(expectedSeason, match.Season);
        Assert.Equal(expectedEpisode, match.Episode);
        Assert.Equal(expectedTitle, match.EpisodeTitle);
    }

    [Fact]
    public void Recognize_Track_WithNumber()
    {
        var match = FilenameRecognizer.Recognize("/media/Music/Pink Floyd/The Wall/03 - Another Brick in the Wall.flac") as FilenameMatch.TrackMatch;

        Assert.NotNull(match);
        Assert.Equal("Another Brick in the Wall", match.Title);
        Assert.Equal("Pink Floyd", match.Artist);
        Assert.Equal("The Wall", match.Album);
        Assert.Equal(3, match.TrackNumber);
    }

    [Fact]
    public void Recognize_Track_ArtistDashTitle()
    {
        var match = FilenameRecognizer.Recognize("/media/Music/Singles/Daft Punk - Around the World.mp3") as FilenameMatch.TrackMatch;

        Assert.NotNull(match);
        Assert.Equal("Around the World", match.Title);
        Assert.Equal("Daft Punk", match.Artist);
    }

    [Theory]
    [InlineData("/media/Music/Josh Woodward/Ashes/04 A Thousand Skins Pt. 2.ogg", "A Thousand Skins Pt. 2", "Josh Woodward", "Ashes", 4)]
    [InlineData("/media/Music/Komiku/Tale on the Late/01_Tale_on_the_Late_Main_Theme.mp3", "Tale on the Late Main Theme", "Komiku", "Tale on the Late", 1)]
    [InlineData("/media/Music/Komiku/Tale on the Late/CD2/1-13 The Wind.mp3", "The Wind", "Komiku", "Tale on the Late", 13)]
    [InlineData("/media/Music/Komiku/Tale on the Late/Disc 2/14 Facing it.mp3", "Facing it", "Komiku", "Tale on the Late", 14)]
    [InlineData("/media/Music/Josh Woodward - Anchor.ogg", "Anchor", "Josh Woodward", null, null)]
    [InlineData("/media/Music/Ashes/09 Pompeii.ogg", "Pompeii", null, "Ashes", 9)]
    public void Recognize_Track_TrickyNames(string path, string expectedTitle, string? expectedArtist, string? expectedAlbum, int? expectedNumber)
    {
        var match = FilenameRecognizer.Recognize(path) as FilenameMatch.TrackMatch;

        Assert.NotNull(match);
        Assert.Equal(expectedTitle, match.Title);
        Assert.Equal(expectedArtist, match.Artist);
        Assert.Equal(expectedAlbum, match.Album);
        Assert.Equal(expectedNumber, match.TrackNumber);
    }

    [Theory]
    [InlineData("/media/Music/Komiku/Tale on the Late/CD2/14 Facing it.mp3", 2)]
    [InlineData("/media/Music/Komiku/Tale on the Late/CD2/1-13 The Wind.mp3", 1)]
    [InlineData("/media/Music/Komiku/Tale on the Late/2-14 Facing it.mp3", 2)]
    [InlineData("/media/Music/Komiku/Tale on the Late/06 Get Ready.mp3", 1)]
    public void Recognize_Track_Disc(string path, int expected)
    {
        var match = Assert.IsType<FilenameMatch.TrackMatch>(FilenameRecognizer.Recognize(path));

        Assert.Equal(expected, match.DiscNumber);
    }

    [Theory]
    [InlineData("/nas/share/Josh Woodward - Anchor.ogg", "/nas/share", null)]
    [InlineData("/nas/share/Anchor.ogg", "/nas/share/", null)]
    [InlineData("smb://nas/share/Anchor.ogg", "smb://nas/share", null)]
    [InlineData("/nas/Ashes/09 Pompeii.ogg", "/nas/Ashes", "Ashes")]
    [InlineData("/nas/share/Singles/Josh Woodward - Cherubs.ogg", "/nas/share", "Singles")]
    public void Recognize_Track_AtSourceRoot(string path, string sourceRoot, string? expectedAlbum)
    {
        var match = FilenameRecognizer.Recognize(path, sourceRoot) as FilenameMatch.TrackMatch;

        Assert.NotNull(match);
        Assert.Equal(expectedAlbum, match.Album);
    }

    [Theory]
    [InlineData("/media/movie.ogv")]
    [InlineData("/media/movie.OGV")]
    public void IsMedia_OggVideo(string path)
    {
        Assert.True(FilenameRecognizer.IsMedia(path));
    }

    [Fact]
    public void Recognize_UnknownExtension_ReturnsNull()
    {
        Assert.Null(FilenameRecognizer.Recognize("/media/docs/readme.txt"));
    }

    [Fact]
    public void Recognize_SubtitleFile_ReturnsNull()
    {
        Assert.Null(FilenameRecognizer.Recognize("/media/Movies/Inception.srt"));
    }
}
