using System.Text;
using Offscreen.Extensions.Manifests;
using Offscreen.Extensions.Packaging;

namespace Offscreen.Extensions.Tests;

public sealed class ExtensionPackageTests
{
    private const string Valid = """
        {
          "id": "org.example.valid",
          "name": "Valid",
          "version": "1.2.3",
          "apiVersion": "^1.0",
          "author": "Someone",
          "description": "Every field set.",
          "license": "MIT",
          "types": ["source"],
          "permissions": ["network"],
          "hosts": ["example.org", "*.example.org"]
        }
        """;

    [Fact]
    public void Read_AcceptsAPackage()
    {
        var package = TestExtensions.Package("echo", Valid);

        Assert.Equal("org.example.valid", package.Manifest.Id);
        Assert.Equal(["example.org", "*.example.org"], package.Manifest.Hosts);
    }

    [Theory]
    [InlineData("\"id\": \"org.example.valid\"", "\"id\": \"Valid\"")]
    [InlineData("\"id\": \"org.example.valid\"", "\"id\": \"org.example.valid\\n\"")]
    [InlineData("\"name\": \"Valid\"", "\"name\": \"\"")]
    [InlineData("\"name\": \"Valid\"", "\"name\": 1")]
    [InlineData("\"version\": \"1.2.3\"", "\"version\": \"1.2\"")]
    [InlineData("\"author\": \"Someone\",", "")]
    [InlineData("\"license\": \"MIT\"", "\"homepage\": \"https://example.org\"")]
    [InlineData("\"types\": [\"source\"]", "\"types\": []")]
    [InlineData("\"types\": [\"source\"]", "\"types\": [\"plugin\"]")]
    [InlineData("\"permissions\": [\"network\"]", "\"permissions\": [\"filesystem\"]")]
    [InlineData("\"permissions\": [\"network\"]", "\"permissions\": []")]
    [InlineData("\"permissions\": [\"network\"]", "\"permissions\": [\"network\", \"network\"]")]
    [InlineData("\"example.org\", \"*.example.org\"", "\"127.0.0.1\"")]
    [InlineData("\"example.org\", \"*.example.org\"", "\"localhost\"")]
    [InlineData("\"example.org\", \"*.example.org\"", "\"*\"")]
    [InlineData("\"example.org\", \"*.example.org\"", "\"https://example.org\"")]
    [InlineData("\"name\": \"Valid\"", "\"name\": \"Valid\", \"name\": \"Twice\"")]
    public void Parse_RejectsAnInvalidManifest(string field, string replacement)
    {
        var exception = Assert.Throws<ExtensionException>(
            () => ExtensionManifest.Parse(Encoding.UTF8.GetBytes(Valid.Replace(field, replacement))));

        Assert.Equal(ExtensionError.InvalidPackage, exception.Error);
    }

    [Theory]
    [InlineData("^2.0")]
    [InlineData("^1.1")]
    [InlineData("^0.9")]
    public void Parse_RejectsAnotherApiVersion(string version)
    {
        var exception = Assert.Throws<ExtensionException>(
            () => ExtensionManifest.Parse(Encoding.UTF8.GetBytes(Valid.Replace("^1.0", version))));

        Assert.Equal(ExtensionError.IncompatibleApi, exception.Error);
    }

    [Theory]
    [InlineData("manifest.json")]
    [InlineData("plugin.wasm")]
    public void Read_RejectsAMissingEntry(string missing)
    {
        (string, byte[])[] entries =
        [
            ("manifest.json", Encoding.UTF8.GetBytes(Valid)),
            ("plugin.wasm", TestExtensions.Fixture("echo")),
        ];

        AssertInvalid(TestExtensions.Zip([.. entries.Where(entry => entry.Item1 != missing)]));
    }

    [Fact]
    public void Read_RejectsAFileThatIsNotAnArchive() => AssertInvalid(new MemoryStream("not a zip"u8.ToArray()));

    [Fact]
    public void Read_RejectsAFileThatIsNotWebAssembly() => AssertInvalid(TestExtensions.Zip(
        ("manifest.json", Encoding.UTF8.GetBytes(Valid)), ("plugin.wasm", "(module)"u8.ToArray())));

    [Fact]
    public void Read_StopsAtTheSizeLimit() => AssertInvalid(TestExtensions.Zip(
        ("manifest.json", Encoding.UTF8.GetBytes(Valid)), ("plugin.wasm", new byte[17 * 1024 * 1024])));

    [Fact]
    public void RepositoryManifests_AreValid()
    {
        var manifests = Directory.GetDirectories(Path.Combine(Repository.Root, "extensions"))
            .Select(folder => Path.Combine(folder, "manifest.json"))
            .Where(File.Exists)
            .ToList();

        Assert.NotEmpty(manifests);
        Assert.All(manifests, path => ExtensionManifest.Parse(File.ReadAllBytes(path)));
    }

    private static void AssertInvalid(Stream package)
    {
        var exception = Assert.Throws<ExtensionException>(() => ExtensionPackage.Read(package));

        Assert.Equal(ExtensionError.InvalidPackage, exception.Error);
    }
}
