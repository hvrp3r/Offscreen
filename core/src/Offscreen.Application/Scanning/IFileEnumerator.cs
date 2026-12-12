namespace Offscreen.Application.Scanning;

public interface IFileEnumerator
{
    IEnumerable<FileSnapshot> Enumerate(string directoryPath);
    byte[] QuickHash(string filePath);
}
