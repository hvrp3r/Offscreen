using System.Security.Cryptography;
using Offscreen.Application.Scanning;

namespace Offscreen.Infrastructure.Scanning;

public sealed class FileEnumerator : IFileEnumerator
{
    private static readonly HashSet<string> MediaExtensions = new(StringComparer.OrdinalIgnoreCase)
    {
        ".mp4", ".mkv", ".webm", ".avi", ".mov", ".wmv", ".m4v", ".ts", ".flv",
        ".mp3", ".flac", ".ogg", ".opus", ".wav", ".aac", ".m4a", ".wma",
    };

    private const int QuickHashSize = 64 * 1024;

    public IEnumerable<FileSnapshot> Enumerate(string directoryPath)
    {
        if (!Directory.Exists(directoryPath)) yield break;

        foreach (var file in Directory.EnumerateFiles(directoryPath, "*", SearchOption.AllDirectories))
        {
            if (!MediaExtensions.Contains(Path.GetExtension(file))) continue;

            FileInfo info;
            try { info = new FileInfo(file); }
            catch (IOException) { continue; }
            catch (UnauthorizedAccessException) { continue; }

            yield return new FileSnapshot(file, info.Length, info.LastWriteTimeUtc);
        }
    }

    public byte[] QuickHash(string filePath)
    {
        try
        {
            using var stream = File.OpenRead(filePath);
            var buffer = new byte[Math.Min(QuickHashSize, stream.Length)];
            stream.ReadExactly(buffer);
            return SHA256.HashData(buffer);
        }
        catch (IOException) { return []; }
        catch (UnauthorizedAccessException) { return []; }
    }
}
