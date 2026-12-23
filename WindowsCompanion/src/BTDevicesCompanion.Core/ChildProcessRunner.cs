using System.ComponentModel;
using System.Diagnostics;

namespace BTDevicesCompanion.Core;

public sealed class ChildProcessRunner : IDisposable
{
    private readonly object gate = new();
    private Process? active;
    private bool disposed;

    public async Task<int> RunAsync(
        ProcessStartInfo info,
        TimeSpan budget,
        Action<string> log,
        CancellationToken cancellationToken = default)
    {
        cancellationToken.ThrowIfCancellationRequested();
        using var process = new Process { StartInfo = info };
        lock (gate)
        {
            ObjectDisposedException.ThrowIf(disposed, this);
            if (active is not null) throw new InvalidOperationException("A child worker is already running.");
            if (!process.Start()) throw new InvalidOperationException("Could not start child worker.");
            active = process;
        }
        var elapsed = Stopwatch.StartNew();
        using var timeoutCts = new CancellationTokenSource(budget);
        using var linkedCts = CancellationTokenSource.CreateLinkedTokenSource(timeoutCts.Token, cancellationToken);
        try
        {
            log($"Worker launched pid={process.Id}");
            await process.WaitForExitAsync(linkedCts.Token).ConfigureAwait(false);
            log($"Worker exited pid={process.Id} code={process.ExitCode} elapsedMs={elapsed.ElapsedMilliseconds}");
            return process.ExitCode;
        }
        catch (OperationCanceledException) when (cancellationToken.IsCancellationRequested)
        {
            log($"Worker cancelled pid={process.Id} elapsedMs={elapsed.ElapsedMilliseconds}; killing process tree");
            throw new OperationCanceledException(cancellationToken);
        }
        catch (OperationCanceledException)
        {
            log($"Worker timed out pid={process.Id} elapsedMs={elapsed.ElapsedMilliseconds}; killing process tree");
            throw new TimeoutException("The operation has timed out.");
        }
        finally
        {
            KillSafe(process);
            try { await process.WaitForExitAsync().WaitAsync(TimeSpan.FromSeconds(2)).ConfigureAwait(false); }
            catch { }
            lock (gate)
            {
                if (ReferenceEquals(active, process)) active = null;
            }
        }
    }

    private void KillSafe(Process process)
    {
        lock (gate)
        {
            try
            {
                if (!process.HasExited) process.Kill(entireProcessTree: true);
            }
            catch (InvalidOperationException) { }
            catch (Win32Exception) { }
        }
    }

    public void Dispose()
    {
        lock (gate)
        {
            disposed = true;
            if (active is not null)
            {
                try
                {
                    if (!active.HasExited) active.Kill(entireProcessTree: true);
                }
                catch (InvalidOperationException) { }
                catch (Win32Exception) { }
            }
        }
    }
}
