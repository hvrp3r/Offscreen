using Offscreen.Application.Content;

namespace Offscreen.Host;

internal sealed class ContentIndexingService(
    ContentIndexer indexer, TimeProvider time, ILogger<ContentIndexingService> logger) : BackgroundService
{
    private static readonly TimeSpan Refresh = TimeSpan.FromDays(1);
    private static readonly TimeSpan Retry = TimeSpan.FromMinutes(15);

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        // The server starts without waiting for the first walk.
        await Task.Yield();

        while (!stoppingToken.IsCancellationRequested)
        {
            var complete = false;
            try
            {
                complete = await indexer.WalkAsync(stoppingToken);
            }
            // An error that escapes a background service stops the host.
            catch (Exception exception) when (exception is not OperationCanceledException)
            {
                logger.IndexingFailed(exception);
            }

            await Task.Delay(complete ? Refresh : Retry, time, stoppingToken);
        }
    }
}
