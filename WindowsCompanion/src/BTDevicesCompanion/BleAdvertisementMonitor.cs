using System.Diagnostics;
using BTDevicesCompanion.Core;
using Windows.Devices.Bluetooth;
using Windows.Devices.Bluetooth.Advertisement;

namespace BTDevicesCompanion;

internal sealed class BleAdvertisementMonitor : IBleWatcherController
{
    private static readonly Guid HidUuid = Guid.Parse(DeviceFingerprintMatcher.HidService);
    private readonly bool activeScanning;
    private readonly RollingFileLogger logger;
    private readonly string modeName;
    private readonly object watcherGate = new();
    private readonly SemaphoreSlim lifecycleGate = new(1, 1);
    private BluetoothLEAdvertisementWatcher watcher;
    private long startGeneration;
    private long stoppedGeneration;
    private BluetoothError lastStoppedError = BluetoothError.Success;
    private int disposed;

    public event Action<string>? HidAdvertisement;
    public event Action<string>? StoppedWithError;

    public BleAdvertisementMonitor(bool active, RollingFileLogger logger)
    {
        activeScanning = active;
        this.logger = logger;
        modeName = active ? "Active" : "Passive";
        watcher = CreateWatcher();
    }

    private BluetoothLEAdvertisementWatcher CreateWatcher()
    {
        var created = new BluetoothLEAdvertisementWatcher
        {
            ScanningMode = activeScanning ? BluetoothLEScanningMode.Active : BluetoothLEScanningMode.Passive
        };
        created.Received += OnReceived;
        created.Stopped += OnStopped;
        return created;
    }

    private BluetoothLEAdvertisementWatcher CurrentWatcher
    {
        get { lock (watcherGate) return watcher; }
    }

    private BluetoothLEAdvertisementWatcher ReplaceWedgedWatcher(string reason)
    {
        BluetoothLEAdvertisementWatcher oldWatcher;
        BluetoothLEAdvertisementWatcher freshWatcher;
        lock (watcherGate)
        {
            oldWatcher = watcher;
            oldWatcher.Received -= OnReceived;
            oldWatcher.Stopped -= OnStopped;
            freshWatcher = CreateWatcher();
            watcher = freshWatcher;
        }
        try { oldWatcher.Stop(); }
        catch { }
        logger.Write($"BLE watcher replaced after wedge ({reason}); new status={freshWatcher.Status}");
        return freshWatcher;
    }

    public bool IsRunning
    {
        get
        {
            if (Volatile.Read(ref disposed) != 0) return false;
            return CurrentWatcher.Status is BluetoothLEAdvertisementWatcherStatus.Started
                or BluetoothLEAdvertisementWatcherStatus.Stopping;
        }
    }

    public string StatusDescription => CurrentWatcher.Status.ToString();

    public async Task StartAsync(CancellationToken cancellationToken = default)
    {
        if (Volatile.Read(ref disposed) != 0) return;
        await lifecycleGate.WaitAsync(cancellationToken).ConfigureAwait(false);
        try
        {
            if (Volatile.Read(ref disposed) != 0) return;
            var current = CurrentWatcher;
            if (current.Status == BluetoothLEAdvertisementWatcherStatus.Started) return;
            if (current.Status is BluetoothLEAdvertisementWatcherStatus.Stopping
                or BluetoothLEAdvertisementWatcherStatus.Aborted)
            {
                current = ReplaceWedgedWatcher($"status={current.Status} before start");
            }

            long generation = Interlocked.Increment(ref startGeneration);
            current.Start();
            logger.Write($"BLE watcher start requested: mode={modeName}, status={current.Status}");

            var elapsed = Stopwatch.StartNew();
            while (elapsed.Elapsed < TimeSpan.FromSeconds(10))
            {
                cancellationToken.ThrowIfCancellationRequested();
                if (Volatile.Read(ref disposed) != 0) return;
                var status = current.Status;
                if (status == BluetoothLEAdvertisementWatcherStatus.Started)
                {
                    logger.Write($"BLE watcher started: mode={modeName}, status={status}");
                    return;
                }
                if (status == BluetoothLEAdvertisementWatcherStatus.Aborted)
                    throw new InvalidOperationException($"BLE watcher failed to start: {status}");
                if (status == BluetoothLEAdvertisementWatcherStatus.Stopped &&
                    Volatile.Read(ref stoppedGeneration) == generation)
                {
                    throw new InvalidOperationException($"BLE watcher failed to start: {status} ({lastStoppedError})");
                }
                await Task.Delay(25, cancellationToken).ConfigureAwait(false);
            }

            throw new TimeoutException($"BLE watcher did not reach Started: {current.Status}");
        }
        finally
        {
            lifecycleGate.Release();
        }
    }

    public async Task PauseAsync(TimeSpan settleDelay, CancellationToken cancellationToken = default)
    {
        if (Volatile.Read(ref disposed) != 0) return;
        await lifecycleGate.WaitAsync(cancellationToken).ConfigureAwait(false);
        try
        {
            if (Volatile.Read(ref disposed) != 0) return;
            var current = CurrentWatcher;
            var initialStatus = current.Status;
            if (initialStatus != BluetoothLEAdvertisementWatcherStatus.Stopped &&
                initialStatus != BluetoothLEAdvertisementWatcherStatus.Created &&
                initialStatus != BluetoothLEAdvertisementWatcherStatus.Aborted)
            {
                // Only invoke Stop() when actually Started; calling Stop() repeatedly while already
                // Stopping can wedge WinRT's BluetoothLEAdvertisementWatcher indefinitely.
                if (initialStatus == BluetoothLEAdvertisementWatcherStatus.Started)
                {
                    try
                    {
                        await Task.Run(() => current.Stop()).WaitAsync(TimeSpan.FromSeconds(1)).ConfigureAwait(false);
                    }
                    catch (TimeoutException)
                    {
                        ReplaceWedgedWatcher($"Stop() call timed out in status={current.Status}");
                        current = CurrentWatcher;
                    }
                }

                var elapsed = Stopwatch.StartNew();
                while (current.Status != BluetoothLEAdvertisementWatcherStatus.Stopped &&
                       current.Status != BluetoothLEAdvertisementWatcherStatus.Created)
                {
                    if (Volatile.Read(ref disposed) != 0) return;
                    if (current.Status == BluetoothLEAdvertisementWatcherStatus.Aborted ||
                        elapsed.Elapsed >= TimeSpan.FromMilliseconds(1500))
                    {
                        ReplaceWedgedWatcher($"status={current.Status} after {(int)elapsed.ElapsedMilliseconds}ms");
                        break;
                    }
                    await Task.Delay(25).ConfigureAwait(false);
                }
            }
        }
        finally
        {
            lifecycleGate.Release();
        }

        if (settleDelay > TimeSpan.Zero)
            await Task.Delay(settleDelay, cancellationToken).ConfigureAwait(false);
    }

    public void Stop()
    {
        try
        {
            var current = CurrentWatcher;
            if (current.Status == BluetoothLEAdvertisementWatcherStatus.Started)
                current.Stop();
        }
        catch { }
    }

    private void OnReceived(BluetoothLEAdvertisementWatcher sender, BluetoothLEAdvertisementReceivedEventArgs args)
    {
        if (Volatile.Read(ref disposed) == 0 &&
            ReferenceEquals(sender, CurrentWatcher) &&
            args.Advertisement.ServiceUuids.Contains(HidUuid))
        {
            HidAdvertisement?.Invoke(args.BluetoothAddress.ToString("X12"));
        }
    }

    private void OnStopped(BluetoothLEAdvertisementWatcher sender, BluetoothLEAdvertisementWatcherStoppedEventArgs args)
    {
        if (!ReferenceEquals(sender, CurrentWatcher)) return;
        lastStoppedError = args.Error;
        Volatile.Write(ref stoppedGeneration, Volatile.Read(ref startGeneration));
        if (Volatile.Read(ref disposed) == 0 && args.Error != BluetoothError.Success)
            StoppedWithError?.Invoke(args.Error.ToString());
    }

    public void Dispose()
    {
        if (Interlocked.Exchange(ref disposed, 1) != 0) return;
        var current = CurrentWatcher;
        current.Received -= OnReceived;
        current.Stopped -= OnStopped;
        try { current.Stop(); }
        catch { }
        lifecycleGate.Dispose();
    }
}
