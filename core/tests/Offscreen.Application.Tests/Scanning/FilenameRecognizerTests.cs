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

    [Fact]
    public void Recognize_Movie_WithoutYear()
    {
        var match = FilenameRecognizer.Recognize("/media/Movies/Alien.mkv") as FilenameMatch.MovieMatch;

        Assert.NotNull(match);
        Assert.Equal("Alien", match.Title);
        Assert.Null(match.Year);
    }

    [Theory]
    [InlineData("/media/TV/Breaking Bad/Breaking.Bad.S01E01.Pilot.mkv", "Breaking Bad", 1, 1, "Pilot")]
    [InlineData(@"/media/Friends S02E14 - The One With the Prom Video.mp4", "Friends", 2, 14, "The One With the Prom Video")]
    [InlineData("/media/TV/The Office S05E03.avi", "The Office", 5, 3, null)]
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
