using System.Globalization;
using System.Security.Cryptography;
using System.Text;

namespace Offscreen.Application.Pairing;

public sealed record PairingCode(string Value, TimeSpan ExpiresIn);

public enum Redemption
{
    Accepted,
    Wrong,

    /// <summary>There is no code to try: none was asked for, it expired, was used or was guessed at too often.</summary>
    Closed,
}

/// <summary>The one code a new device can currently pair with.</summary>
public sealed class PairingCodes(TimeProvider time)
{
    public static readonly TimeSpan Lifetime = TimeSpan.FromMinutes(2);
    public const int MaxAttempts = 5;

    private readonly Lock _lock = new();
    private string? _code;
    private long _issued;
    private int _failures;

    public PairingCode Create()
    {
        lock (_lock)
        {
            _code = RandomNumberGenerator.GetInt32(1_000_000).ToString("D6", CultureInfo.InvariantCulture);
            _issued = time.GetTimestamp();
            _failures = 0;
            return new PairingCode(_code, Lifetime);
        }
    }

    public PairingCode? Current()
    {
        lock (_lock)
        {
            var remaining = Lifetime - time.GetElapsedTime(_issued);
            if (remaining <= TimeSpan.Zero) _code = null;
            return _code is null ? null : new PairingCode(_code, remaining);
        }
    }

    public void Cancel()
    {
        lock (_lock) _code = null;
    }

    public Redemption Redeem(string candidate)
    {
        lock (_lock)
        {
            if (Current() is not { } code) return Redemption.Closed;

            if (!CryptographicOperations.FixedTimeEquals(
                    Encoding.UTF8.GetBytes(candidate), Encoding.UTF8.GetBytes(code.Value)))
            {
                if (++_failures >= MaxAttempts) _code = null;
                return Redemption.Wrong;
            }

            _code = null;
            return Redemption.Accepted;
        }
    }
}
