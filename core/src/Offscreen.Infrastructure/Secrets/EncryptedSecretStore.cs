using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Text.Json.Serialization;
using Offscreen.Application.Secrets;

namespace Offscreen.Infrastructure.Secrets;

public sealed class EncryptedSecretStore : ISecretStore
{
    private const int KeySize = 32;
    private const int NonceSize = 12;
    private const int TagSize = 16;

    private readonly string _keyPath;
    private readonly string _secretsPath;
    private readonly Lock _lock = new();

    public EncryptedSecretStore(string directory)
    {
        Directory.CreateDirectory(directory);
        _keyPath = Path.Combine(directory, "secrets.key");
        _secretsPath = Path.Combine(directory, "secrets.json");
    }

    public string? Read(string name)
    {
        lock (_lock)
        {
            if (!ReadAll().TryGetValue(name, out var encoded)) return null;

            var data = Convert.FromBase64String(encoded);
            var plain = new byte[data.Length - NonceSize - TagSize];
            using var aes = new AesGcm(LoadOrCreateKey(), TagSize);
            aes.Decrypt(
                data.AsSpan(0, NonceSize),
                data.AsSpan(NonceSize + TagSize),
                data.AsSpan(NonceSize, TagSize),
                plain,
                Encoding.UTF8.GetBytes(name));
            return Encoding.UTF8.GetString(plain);
        }
    }

    public void Write(string name, string value)
    {
        lock (_lock)
        {
            var plain = Encoding.UTF8.GetBytes(value);
            var data = new byte[NonceSize + TagSize + plain.Length];
            RandomNumberGenerator.Fill(data.AsSpan(0, NonceSize));

            using var aes = new AesGcm(LoadOrCreateKey(), TagSize);
            aes.Encrypt(
                data.AsSpan(0, NonceSize),
                plain,
                data.AsSpan(NonceSize + TagSize),
                data.AsSpan(NonceSize, TagSize),
                Encoding.UTF8.GetBytes(name));

            var all = ReadAll();
            all[name] = Convert.ToBase64String(data);
            WriteAll(all);
        }
    }

    public void Delete(string name)
    {
        lock (_lock)
        {
            var all = ReadAll();
            if (all.Remove(name)) WriteAll(all);
        }
    }

    private Dictionary<string, string> ReadAll() =>
        File.Exists(_secretsPath)
            ? JsonSerializer.Deserialize(File.ReadAllBytes(_secretsPath), SecretsJsonContext.Default.DictionaryStringString) ?? []
            : [];

    private void WriteAll(Dictionary<string, string> secrets) =>
        WritePrivate(_secretsPath, JsonSerializer.SerializeToUtf8Bytes(secrets, SecretsJsonContext.Default.DictionaryStringString));

    private byte[] LoadOrCreateKey()
    {
        if (File.Exists(_keyPath))
        {
            var stored = File.ReadAllBytes(_keyPath);
            return OperatingSystem.IsWindows()
                ? ProtectedData.Unprotect(stored, null, DataProtectionScope.CurrentUser)
                : stored;
        }

        var key = RandomNumberGenerator.GetBytes(KeySize);
        WritePrivate(_keyPath, OperatingSystem.IsWindows()
            ? ProtectedData.Protect(key, null, DataProtectionScope.CurrentUser)
            : key);
        return key;
    }

    private static void WritePrivate(string path, byte[] content)
    {
        var temp = path + ".tmp";
        File.Delete(temp);

        var options = new FileStreamOptions { Mode = FileMode.CreateNew, Access = FileAccess.Write };
        if (!OperatingSystem.IsWindows())
        {
            options.UnixCreateMode = UnixFileMode.UserRead | UnixFileMode.UserWrite;
        }

        using (var stream = new FileStream(temp, options))
        {
            stream.Write(content);
        }
        File.Move(temp, path, overwrite: true);
    }
}

[JsonSerializable(typeof(Dictionary<string, string>))]
internal sealed partial class SecretsJsonContext : JsonSerializerContext;
