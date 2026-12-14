using Offscreen.Application.Pairing;

namespace Offscreen.Infrastructure.Security;

/// <summary>The hash of the administrator password. Deleting the file resets it.</summary>
public sealed class AdminPasswordFile(string directory) : IAdminPasswordStore
{
    public const string FileName = "admin.password";

    private readonly string _path = Path.Combine(directory, FileName);

    public string? Read() => File.Exists(_path) ? File.ReadAllText(_path) : null;

    public void Write(string hash)
    {
        var options = new FileStreamOptions { Mode = FileMode.Create, Access = FileAccess.Write };
        if (!OperatingSystem.IsWindows())
        {
            options.UnixCreateMode = UnixFileMode.UserRead | UnixFileMode.UserWrite;
        }

        using var writer = new StreamWriter(_path, options);
        writer.Write(hash);
    }
}
