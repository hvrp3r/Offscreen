using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;
using Offscreen.Application.Secrets;

namespace Offscreen.Infrastructure.Security;

/// <summary>The self-signed certificate that clients pin when they pair.</summary>
public static class ServerCertificate
{
    /// <summary>
    /// The only name in the certificate. Clients verify it instead of the address,
    /// which can change without the certificate changing.
    /// </summary>
    public const string Name = "offscreen";

    private const string SecretName = "server.certificate";

    public static X509Certificate2 LoadOrCreate(ISecretStore secrets)
    {
        if (secrets.Read(SecretName) is not { } stored)
        {
            stored = Convert.ToBase64String(Create());
            secrets.Write(SecretName, stored);
        }

        // Not an ephemeral key: Windows cannot serve TLS with one.
        return X509CertificateLoader.LoadPkcs12(Convert.FromBase64String(stored), null);
    }

    public static string Fingerprint(X509Certificate2 certificate) =>
        Convert.ToHexStringLower(SHA256.HashData(certificate.RawData));

    private static byte[] Create()
    {
        using var key = ECDsa.Create(ECCurve.NamedCurves.nistP256);
        var request = new CertificateRequest($"CN={Name}", key, HashAlgorithmName.SHA256);

        var names = new SubjectAlternativeNameBuilder();
        names.AddDnsName(Name);
        request.CertificateExtensions.Add(names.Build());
        request.CertificateExtensions.Add(new X509BasicConstraintsExtension(false, false, 0, critical: true));
        request.CertificateExtensions.Add(new X509KeyUsageExtension(X509KeyUsageFlags.DigitalSignature, critical: true));
        request.CertificateExtensions.Add(new X509EnhancedKeyUsageExtension([new Oid("1.3.6.1.5.5.7.3.1")], critical: false));

        // Fixed dates: a server without a battery-backed clock may start with a wrong one.
        using var certificate = request.CreateSelfSigned(
            new DateTimeOffset(2020, 1, 1, 0, 0, 0, TimeSpan.Zero),
            new DateTimeOffset(2049, 12, 31, 0, 0, 0, TimeSpan.Zero));
        return certificate.Export(X509ContentType.Pkcs12);
    }
}
