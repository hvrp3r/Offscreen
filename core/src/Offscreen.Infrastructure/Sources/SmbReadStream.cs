using System.Net.Sockets;
using Offscreen.Application.Sources;
using SMBLibrary;

namespace Offscreen.Infrastructure.Sources;

internal sealed class SmbReadStream : Stream
{
    private readonly SmbSession _session;
    private readonly object _handle;
    private readonly bool _ownsSession;
    private long _position;
    private bool _disposed;

    public SmbReadStream(SmbSession session, object handle, long length, bool ownsSession)
    {
        _session = session;
        _handle = handle;
        Length = length;
        _ownsSession = ownsSession;
    }

    public override long Length { get; }
    public override bool CanRead => !_disposed;
    public override bool CanSeek => !_disposed;
    public override bool CanWrite => false;

    public override long Position
    {
        get => _position;
        set => Seek(value, SeekOrigin.Begin);
    }

    public override int Read(byte[] buffer, int offset, int count) => Read(buffer.AsSpan(offset, count));

    public override int Read(Span<byte> buffer)
    {
        ObjectDisposedException.ThrowIf(_disposed, this);
        if (buffer.IsEmpty || _position >= Length) return 0;

        var count = Math.Min(buffer.Length, _session.MaxReadSize);
        byte[] data;
        NTStatus status;
        try
        {
            status = _session.Store.ReadFile(out data, _handle, _position, count);
        }
        catch (Exception exception) when (exception is SocketException or InvalidOperationException)
        {
            throw new IOException("Read failed.", exception);
        }
        if (status == NTStatus.STATUS_END_OF_FILE) return 0;
        if (status != NTStatus.STATUS_SUCCESS)
        {
            var failure = SmbSession.Failure(status, "Read failed");
            throw new IOException(failure.Message, failure);
        }

        data.CopyTo(buffer);
        _position += data.Length;
        return data.Length;
    }

    public override long Seek(long offset, SeekOrigin origin)
    {
        ObjectDisposedException.ThrowIf(_disposed, this);
        var target = origin switch
        {
            SeekOrigin.Begin => offset,
            SeekOrigin.Current => _position + offset,
            _ => Length + offset,
        };
        if (target < 0) throw new IOException("Cannot seek before the start of the file.");
        return _position = target;
    }

    public override void Flush()
    {
    }

    public override void SetLength(long value) => throw new NotSupportedException();

    public override void Write(byte[] buffer, int offset, int count) => throw new NotSupportedException();

    protected override void Dispose(bool disposing)
    {
        if (disposing && !_disposed)
        {
            _disposed = true;
            try
            {
                _session.Store.CloseFile(_handle);
            }
            catch (Exception exception) when (exception is SocketException or IOException or InvalidOperationException)
            {
                // Connection already lost.
            }
            if (_ownsSession) _session.Dispose();
        }
        base.Dispose(disposing);
    }
}
