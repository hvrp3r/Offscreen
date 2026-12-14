namespace Offscreen.Host;

public static class InputWatcher
{
    /// <summary>
    /// Waits for the other end of <paramref name="input"/> to close. The system closes it when the
    /// parent process ends, however it ends.
    /// </summary>
    public static async Task StopWhenClosed(Stream input, Action stop)
    {
        try
        {
            await input.CopyToAsync(Stream.Null);
        }
        finally
        {
            stop();
        }
    }
}
