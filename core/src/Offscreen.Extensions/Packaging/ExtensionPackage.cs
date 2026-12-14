using System.IO.Compression;
using Offscreen.Extensions.Manifests;

namespace Offscreen.Extensions.Packaging;

// An .offx file. Entries are read into memory and never extracted to disk.
public sealed class ExtensionPackage
{
    private const int MaxManifestBytes = 64 * 1024;
    private const int MaxModuleBytes = 16 * 1024 * 1024;

    private ExtensionPackage(ExtensionManifest manifest, byte[] module)
    {
        Manifest = manifest;
        Module = module;
    }

    public ExtensionManifest Manifest { get; }

    internal byte[] Module { get; }

    public static ExtensionPackage Read(string path)
    {
        using var file = File.OpenRead(path);
        return Read(file);
    }

    public static ExtensionPackage Read(Stream stream)
    {
        try
        {
            using var zip = new ZipArchive(stream, ZipArchiveMode.Read, leaveOpen: true);
            var manifest = ExtensionManifest.Parse(ReadEntry(zip, "manifest.json", MaxManifestBytes));
            var module = ReadEntry(zip, "plugin.wasm", MaxModuleBytes);
            if (!module.AsSpan().StartsWith("\0asm"u8))
            {
                throw new ExtensionException(ExtensionError.InvalidPackage, "plugin.wasm is not a WebAssembly module.");
            }

            return new ExtensionPackage(manifest, module);
        }
        catch (InvalidDataException exception)
        {
            throw new ExtensionException(ExtensionError.InvalidPackage, "The package is not a valid archive.", exception);
        }
    }

    // The size declared by the archive is not trusted: reading stops at the limit.
    private static byte[] ReadEntry(ZipArchive zip, string name, int limit)
    {
        var entry = zip.GetEntry(name)
            ?? throw new ExtensionException(ExtensionError.InvalidPackage, $"The package has no {name}.");
        using var source = entry.Open();
        using var content = new MemoryStream();
        var buffer = new byte[81920];
        int read;
        while ((read = source.Read(buffer)) > 0)
        {
            if (content.Length + read > limit)
            {
                throw new ExtensionException(ExtensionError.InvalidPackage, $"{name} is larger than {limit} bytes.");
            }

            content.Write(buffer, 0, read);
        }

        return content.ToArray();
    }
}
