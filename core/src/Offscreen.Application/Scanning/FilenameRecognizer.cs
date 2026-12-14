using System.Globalization;
using System.Text.RegularExpressions;

namespace Offscreen.Application.Scanning;

public sealed partial class FilenameRecognizer
{
    private const string Year = @"(?<year>18[89]\d|19\d\d|20\d\d)";

    private static readonly HashSet<string> VideoExtensions = new(StringComparer.OrdinalIgnoreCase)
    {
        ".mp4", ".mkv", ".webm", ".avi", ".mov", ".wmv", ".m4v", ".ts", ".flv", ".ogv",
    };

    private static readonly HashSet<string> AudioExtensions = new(StringComparer.OrdinalIgnoreCase)
    {
        ".mp3", ".flac", ".ogg", ".opus", ".wav", ".aac", ".m4a", ".wma",
    };

    private static readonly HashSet<string> GenericVideoNames = new(StringComparer.OrdinalIgnoreCase)
    {
        "movie", "film", "video",
    };

    // These folders group a whole library: their names are never a title, an album or an artist.
    private static readonly HashSet<string> LibraryFolders = new(StringComparer.OrdinalIgnoreCase)
    {
        "music", "musique", "audio", "movies", "films", "videos", "vidéos", "podcasts", "downloads", "téléchargements",
    };

    public static bool IsMedia(string filePath)
    {
        var extension = Path.GetExtension(filePath);
        return VideoExtensions.Contains(extension) || AudioExtensions.Contains(extension);
    }

    public static FilenameMatch? Recognize(string filePath, string? sourceRoot = null)
    {
        var extension = Path.GetExtension(filePath);
        var name = Path.GetFileNameWithoutExtension(filePath);

        if (AudioExtensions.Contains(extension))
        {
            return RecognizeTrack(NormalizeSeparators(name), filePath, sourceRoot);
        }

        if (VideoExtensions.Contains(extension))
        {
            var folder = Path.GetFileName(Path.GetDirectoryName(filePath));
            if (GenericVideoNames.Contains(name) && !string.IsNullOrEmpty(folder) && !LibraryFolders.Contains(folder))
            {
                name = folder;
            }

            name = ReleaseTagsPattern().Replace(NormalizeSeparators(name), "");
            return (FilenameMatch?)RecognizeEpisode(name) ?? RecognizeMovie(name);
        }

        return null;
    }

    private static FilenameMatch.EpisodeMatch? RecognizeEpisode(string name)
    {
        var match = EpisodePattern().Match(name);
        if (!match.Success) return null;

        var series = CleanTitle(match.Groups["series"].Value);
        var season = ParseNumber(match, "season");
        var episode = ParseNumber(match, "episode");
        var title = match.Groups["title"].Success ? CleanTitle(match.Groups["title"].Value) : null;

        return new FilenameMatch.EpisodeMatch(series, season, episode, title);
    }

    private static FilenameMatch.MovieMatch RecognizeMovie(string name)
    {
        var match = BracketedYearPattern().Match(name);
        if (!match.Success)
        {
            match = BareYearPattern().Match(name);
            // A number further ahead belongs to the title, as in "Blade Runner 2049".
            if (match.Success && ParseNumber(match, "year") > DateTime.UtcNow.Year + 1) match = Match.Empty;
        }

        return match.Success
            ? new FilenameMatch.MovieMatch(CleanTitle(match.Groups["title"].Value), ParseNumber(match, "year"))
            : new FilenameMatch.MovieMatch(CleanTitle(name), null);
    }

    private static FilenameMatch.TrackMatch RecognizeTrack(string name, string filePath, string? sourceRoot)
    {
        var folders = MusicFolders(filePath).Take(2).ToArray();
        var album = folders.ElementAtOrDefault(0);
        var artist = folders.ElementAtOrDefault(1);
        var discFolder = DiscFolderPattern().Match(Path.GetFileName(Path.GetDirectoryName(filePath)) ?? "");
        var disc = discFolder.Success ? ParseNumber(discFolder, "disc") : 1;

        var match = TrackNumberPattern().Match(name);
        if (match.Success)
        {
            var title = CleanTitle(match.Groups["title"].Value);
            return new FilenameMatch.TrackMatch(
                title, artist, album, ParseNumber(match, "number"),
                match.Groups["disc"].Success ? ParseNumber(match, "disc") : disc);
        }

        // An unnumbered file at the root of a source is a loose track, not part of an album named after that folder.
        if (IsAtRoot(filePath, sourceRoot))
        {
            album = null;
            artist = null;
        }

        var dashMatch = ArtistTitlePattern().Match(name);
        if (dashMatch.Success)
        {
            return new FilenameMatch.TrackMatch(
                CleanTitle(dashMatch.Groups["title"].Value),
                CleanTitle(dashMatch.Groups["artist"].Value),
                album,
                null,
                disc);
        }

        return new FilenameMatch.TrackMatch(CleanTitle(name), artist, album, null, disc);
    }

    // Nearest first, without disc folders and stopping at a library folder.
    private static IEnumerable<string> MusicFolders(string filePath)
    {
        for (var directory = Path.GetDirectoryName(filePath);
             !string.IsNullOrEmpty(directory);
             directory = Path.GetDirectoryName(directory))
        {
            var name = Path.GetFileName(directory);
            if (name.Length == 0 || LibraryFolders.Contains(name)) yield break;
            if (!DiscFolderPattern().IsMatch(name)) yield return name;
        }
    }

    private static bool IsAtRoot(string filePath, string? sourceRoot)
    {
        if (sourceRoot is null) return false;

        // Both sides go through GetDirectoryName so that their separators compare equal.
        var root = Path.GetDirectoryName(Path.Join(sourceRoot, "_"));
        return string.Equals(Path.GetDirectoryName(filePath), root, StringComparison.OrdinalIgnoreCase);
    }

    // Periods separate words only in names written without spaces, as in "The.Matrix".
    private static string NormalizeSeparators(string name) =>
        (name.Contains(' ') ? name : name.Replace('.', ' ')).Replace('_', ' ');

    private static string CleanTitle(string raw) => raw.Trim(' ', '-');

    private static int ParseNumber(Match match, string group) =>
        int.Parse(match.Groups[group].Value, CultureInfo.InvariantCulture);

    [GeneratedRegex(
        @"[\s.\[(-]+(?:480p|576p|720p|1080[pi]|2160p|uhd|blu-?ray|bdrip|brrip|web[\s.-]?(?:dl|rip)|hdtv|dvdrip|x26[45]|h[\s.]?26[45]|hevc)(?![\p{L}\p{N}]).*$",
        RegexOptions.IgnoreCase | RegexOptions.CultureInvariant)]
    private static partial Regex ReleaseTagsPattern();

    [GeneratedRegex(@"^(?<series>.+?)[\s.-]+(?:[Ss](?<season>\d{1,2})[Ee](?<episode>\d{1,3})|(?<season>\d{1,2})[xX](?<episode>\d{2,3}))(?:[\s.-]+(?<title>.+))?$")]
    private static partial Regex EpisodePattern();

    [GeneratedRegex(@"^(?<title>.+?)[\s.-]*[(\[]" + Year + @"[)\]]")]
    private static partial Regex BracketedYearPattern();

    // The title is greedy so that the last year wins.
    [GeneratedRegex(@"^(?<title>.+)[\s.-]+" + Year + @"(?![\p{L}\p{N}])")]
    private static partial Regex BareYearPattern();

    [GeneratedRegex(@"^(?:(?<disc>\d{1,2})-(?<number>\d{2})|(?<number>\d{1,3}))[\s.-]+(?<title>.+)$")]
    private static partial Regex TrackNumberPattern();

    [GeneratedRegex(@"^(?<artist>.+?)\s+-\s+(?<title>.+)$")]
    private static partial Regex ArtistTitlePattern();

    [GeneratedRegex(@"^(?:cd|disc|disk)[\s._-]*(?<disc>\d{1,2})$", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant)]
    private static partial Regex DiscFolderPattern();
}
