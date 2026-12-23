using System.Diagnostics;
using BTDevicesCompanion.Core;

namespace BTDevicesCompanion;

internal sealed class ProcessRevivalWorkerRunner : IRevivalWorkerRunner
{
    private readonly RollingFileLogger logger;
    private readonly ChildProcessRunner childRunner = new();

    public ProcessRevivalWorkerRunner(RollingFileLogger logger)
    {
        this.logger = logger;
    }

    public async Task<RevivalWorkerResult> RunAsync(
        string deviceId,
        TimeSpan timeout,
        CancellationToken cancellationToken = default)
    {
        var info = AppPathsAndStartup.CreateSelfWorkerStartInfo(deviceId);

        try
        {
            int code = await childRunner.RunAsync(info, timeout, logger.Write, cancellationToken).ConfigureAwait(false);
            return code switch
            {
                0 => new RevivalWorkerResult(RevivalWorkerOutcome.Succeeded, code),
                WinRtBleReviver.TimeoutExitCode => new RevivalWorkerResult(RevivalWorkerOutcome.TimedOut, code, "WinRT stage timed out"),
                _ => new RevivalWorkerResult(RevivalWorkerOutcome.Failed, code, $"BLE worker exited with code {code}")
            };
        }
        catch (TimeoutException ex)
        {
            return new RevivalWorkerResult(RevivalWorkerOutcome.TimedOut, Detail: ex.Message);
        }
        catch (OperationCanceledException)
        {
            return new RevivalWorkerResult(RevivalWorkerOutcome.Cancelled);
        }
    }

    public void Dispose() => childRunner.Dispose();
}
