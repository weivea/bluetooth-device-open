using System.Diagnostics;
using BTDevicesCompanion.Core;

namespace BTDevicesCompanion;

internal sealed class ProcessRevivalWorkerRunner : IRevivalWorkerRunner
{
    private readonly string executablePath;
    private readonly RollingFileLogger logger;
    private readonly ChildProcessRunner childRunner = new();

    public ProcessRevivalWorkerRunner(string executablePath, RollingFileLogger logger)
    {
        this.executablePath = executablePath;
        this.logger = logger;
    }

    public async Task<RevivalWorkerResult> RunAsync(
        string deviceId,
        TimeSpan timeout,
        CancellationToken cancellationToken = default)
    {
        var info = new ProcessStartInfo(executablePath)
        {
            UseShellExecute = false,
            CreateNoWindow = true
        };
        info.ArgumentList.Add("--revive-id");
        info.ArgumentList.Add(deviceId);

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
