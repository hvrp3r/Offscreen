using Offscreen.Infrastructure.Secrets;

namespace Offscreen.Infrastructure.Tests.Secrets;

public sealed class EncryptedSecretStoreTests : IDisposable
{
    private readonly string _directory = Directory.CreateTempSubdirectory("offscreen-secrets-").FullName;

    public void Dispose() => Directory.Delete(_directory, recursive: true);

    [Fact]
    public void Secret_SurvivesRestart()
    {
        new EncryptedSecretStore(_directory).Write("source:1", "hunter2");

        Assert.Equal("hunter2", new EncryptedSecretStore(_directory).Read("source:1"));
    }

    [Fact]
    public void Secret_IsNotStoredInClearText()
    {
        new EncryptedSecretStore(_directory).Write("source:1", "hunter2");

        var content = File.ReadAllText(Path.Combine(_directory, "secrets.json"));

        Assert.DoesNotContain("hunter2", content, StringComparison.Ordinal);
        Assert.DoesNotContain(Convert.ToBase64String("hunter2"u8), content, StringComparison.Ordinal);
    }

    [Fact]
    public void Delete_RemovesSecret()
    {
        var store = new EncryptedSecretStore(_directory);
        store.Write("source:1", "hunter2");

        store.Delete("source:1");

        Assert.Null(store.Read("source:1"));
    }

    [Fact]
    public void Files_AreOnlyReadableByTheOwner()
    {
        Assert.SkipWhen(OperatingSystem.IsWindows(), "Unix file modes.");
        new EncryptedSecretStore(_directory).Write("source:1", "hunter2");

        foreach (var name in new[] { "secrets.key", "secrets.json" })
        {
#pragma warning disable CA1416
            var mode = File.GetUnixFileMode(Path.Combine(_directory, name));
#pragma warning restore CA1416
            Assert.Equal(UnixFileMode.UserRead | UnixFileMode.UserWrite, mode);
        }
    }
}
