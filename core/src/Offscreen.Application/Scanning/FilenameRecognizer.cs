using System.Globalization;
using System.Text.RegularExpressions;

namespace Offscreen.Application.Scanning;

public sealed partial class FilenameRecognizer
{
    private static readonly HashSet<string> VideoExtensions = new(StringComparer.OrdinalIgnoreCase)
    {
        ".mp4", ".mkv", ".webm", ".avi", ".mov", ".wmv", ".m4v", ".ts", ".flv",
    };

    private static readonly HashSet<string> AudioExtensions = new(StringComparer.OrdinalIgnoreCase)
    {
        ".mp3", ".flac", ".ogg", ".opus", ".wav", ".aac", ".m4a", ".wma",
    };

    public static bool IsMedia(string filePath)
    {
        var extension = Path.GetExtension(filePath);
        return VideoExtensions.Contains(extension) || AudioExtensions.Contains(extension);
    }

    public static FilenameMatch? Recognize(string filePath)
    {
        var extension = Path.GetExtension(filePath);
        var name = Path.GetFileNameWithoutExtension(filePath);

        if (AudioExtensions.Contains(extension))
        {
            return RecognizeTrack(name, filePath);
        }

        if (VideoExtensions.Contains(extension))
        {
            return (FilenameMatch?)RecognizeEpisode(name) ?? RecognizeMovie(name);
        }

        return null;
    }

    private static FilenameMatch.EpisodeMatch? RecognizeEpisode(string name)
    {
        var match = EpisodePattern().Match(name);
        if (!match.Success) return null;

        var series = CleanTitle(match.Groups["series"].Value);
        var season = int.Parse(match.Groups["season"].Value, CultureInfo.InvariantCulture);
        var episode = int.Parse(match.Groups["episode"].Value, CultureInfo.InvariantCulture);
        var title = match.Groups["title"].Success ? CleanTitle(match.Groups["title"].Value) : null;

        return new FilenameMatch.EpisodeMatch(series, season, episode, title);
    }

    private static FilenameMatch.MovieMatch RecognizeMovie(string name)
    {
        var match = MovieYearPattern().Match(name);
        if (match.Success)
        {
            var title = CleanTitle(match.Groups["title"].Value);
            var year = int.Parse(match.Groups["year"].Value, CultureInfo.InvariantCulture);
            return new FilenameMatch.MovieMatch(title, year);
        }

        return new FilenameMatch.MovieMatch(CleanTitle(name), null);
    }

    private static FilenameMatch.TrackMatch RecognizeTrack(string name, string filePath)
    {
        var album = Path.GetFileName(Path.GetDirectoryName(filePath));
        var artist = Path.GetFileName(Path.GetDirectoryName(Path.GetDirectoryName(filePath)));

        var match = TrackNumberPattern().Match(name);
        if (match.Success)
        {
            var number = int.Parse(match.Groups["number"].Value, CultureInfo.InvariantCulture);
            var title = CleanTitle(match.Groups["title"].Value);
            return new FilenameMatch.TrackMatch(title, artist, album, number);
        }

        var dashMatch = ArtistTitlePattern().Match(name);
        if (dashMatch.Success)
        {
            return new FilenameMatch.TrackMatch(
                CleanTitle(dashMatch.Groups["title"].Value),
                CleanTitle(dashMatch.Groups["artist"].Value),
                album,
                null);
        }

        return new FilenameMatch.TrackMatch(CleanTitle(name), artist, album, null);
    }

    private static string CleanTitle(string raw) =>
        raw.Replace('.', ' ').Replace('_', ' ').Trim(' ', '-');

    [GeneratedRegex(@"^(?<series>.+?)[.\s-]+[Ss](?<season>\d{1,2})[Ee](?<episode>\d{1,3})(?:[.\s-]+(?<title>.+))?$")]
    private static partial Regex EpisodePattern();

    [GeneratedRegex(@"^(?<title>.+?)[.\s(-]+(?<year>(?:19|20)\d{2})[)\s.]")]
    private static partial Regex MovieYearPattern();

    [GeneratedRegex(@"^(?<number>\d{1,3})[.\s-]+(?<title>.+)$")]
    private static partial Regex TrackNumberPattern();

    [GeneratedRegex(@"^(?<artist>.+?)\s+-\s+(?<title>.+)$")]
    private static partial Regex ArtistTitlePattern();
}
