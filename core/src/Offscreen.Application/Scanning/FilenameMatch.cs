namespace Offscreen.Application.Scanning;

public abstract record FilenameMatch
{
    public sealed record MovieMatch(string Title, int? Year) : FilenameMatch;
    public sealed record EpisodeMatch(string SeriesTitle, int Season, int Episode, string? EpisodeTitle) : FilenameMatch;
    public sealed record TrackMatch(
        string Title, string? Artist, string? Album, int? TrackNumber, int DiscNumber = 1) : FilenameMatch;
}
