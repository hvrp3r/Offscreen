using System.Text.Json;
using System.Text.Json.Serialization;
using Offscreen.Application.Secrets;

namespace Offscreen.Application.Sources;

// Not a record: a generated ToString would print the password.
public sealed class SourceCredentials(string username, string password, string domain = "")
{
    public string Username { get; } = username;
    public string Password { get; } = password;
    public string Domain { get; } = domain;

    public void Save(ISecretStore secrets, long sourceId) =>
        secrets.Write(Name(sourceId), JsonSerializer.Serialize(this, CredentialsJsonContext.Default.SourceCredentials));

    public static SourceCredentials? Load(ISecretStore secrets, long sourceId) =>
        secrets.Read(Name(sourceId)) is { } json
            ? JsonSerializer.Deserialize(json, CredentialsJsonContext.Default.SourceCredentials)
            : null;

    public static void Delete(ISecretStore secrets, long sourceId) => secrets.Delete(Name(sourceId));

    private static string Name(long sourceId) => $"source:{sourceId}";
}

[JsonSerializable(typeof(SourceCredentials))]
internal sealed partial class CredentialsJsonContext : JsonSerializerContext;
