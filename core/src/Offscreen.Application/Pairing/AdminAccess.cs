using System.Globalization;
using System.Security.Cryptography;

namespace Offscreen.Application.Pairing;

public interface IAdminPasswordStore
{
    string? Read();
    void Write(string hash);
}

public enum AdminLogin
{
    Accepted,
    Wrong,
    Locked,
}

/// <summary>Who may use the web page of a server without a screen.</summary>
public sealed class AdminAccess
{
    public static readonly TimeSpan SetupWindow = TimeSpan.FromMinutes(15);
    public static readonly TimeSpan LockDuration = TimeSpan.FromMinutes(1);
    public static readonly TimeSpan SessionLifetime = TimeSpan.FromMinutes(30);
    public const int MaxFailures = 5;
    public const int MinPasswordLength = 8;

    private const int Iterations = 600_000;
    private const int SaltSize = 16;
    private const int HashSize = 32;

    private readonly IAdminPasswordStore _store;
    private readonly TimeProvider _time;
    private readonly long _started;
    private readonly Lock _lock = new();
    private readonly Dictionary<string, long> _sessions = new(StringComparer.Ordinal);
    private int _failures;
    private long? _lockedSince;

    public AdminAccess(IAdminPasswordStore store, TimeProvider time)
    {
        _store = store;
        _time = time;
        _started = time.GetTimestamp();
    }

    public bool HasPassword => _store.Read() is not null;

    /// <summary>Only for a short time after the start, so that it takes access to the server to claim it.</summary>
    public bool SetupOpen => !HasPassword && _time.GetElapsedTime(_started) < SetupWindow;

    /// <summary>Returns a session, or null if the password cannot be set now or is too short.</summary>
    public string? SetPassword(string password)
    {
        lock (_lock)
        {
            if (!SetupOpen || password.Length < MinPasswordLength) return null;

            var salt = RandomNumberGenerator.GetBytes(SaltSize);
            _store.Write(string.Join('$', Iterations.ToString(CultureInfo.InvariantCulture),
                Convert.ToBase64String(salt), Convert.ToBase64String(Derive(password, salt, Iterations))));
            return StartSession();
        }
    }

    public AdminLogin Login(string password, out string? session)
    {
        lock (_lock)
        {
            session = null;
            if (_lockedSince is { } since)
            {
                if (_time.GetElapsedTime(since) < LockDuration) return AdminLogin.Locked;
                _lockedSince = null;
                _failures = 0;
            }

            if (!Matches(password))
            {
                if (++_failures >= MaxFailures) _lockedSince = _time.GetTimestamp();
                return AdminLogin.Wrong;
            }

            _failures = 0;
            session = StartSession();
            return AdminLogin.Accepted;
        }
    }

    public bool IsSession(string? session)
    {
        lock (_lock)
        {
            if (session is null || !_sessions.TryGetValue(session, out var used)) return false;
            if (_time.GetElapsedTime(used) >= SessionLifetime)
            {
                _sessions.Remove(session);
                return false;
            }
            _sessions[session] = _time.GetTimestamp();
            return true;
        }
    }

    public void Logout(string? session)
    {
        lock (_lock)
        {
            if (session is not null) _sessions.Remove(session);
        }
    }

    private string StartSession()
    {
        var session = Convert.ToHexStringLower(RandomNumberGenerator.GetBytes(32));
        _sessions[session] = _time.GetTimestamp();
        return session;
    }

    private bool Matches(string password)
    {
        if (_store.Read()?.Split('$') is not [var iterations, var salt, var hash]) return false;

        var derived = Derive(password, Convert.FromBase64String(salt), int.Parse(iterations, CultureInfo.InvariantCulture));
        return CryptographicOperations.FixedTimeEquals(derived, Convert.FromBase64String(hash));
    }

    private static byte[] Derive(string password, byte[] salt, int iterations) =>
        Rfc2898DeriveBytes.Pbkdf2(password, salt, iterations, HashAlgorithmName.SHA256, HashSize);
}
