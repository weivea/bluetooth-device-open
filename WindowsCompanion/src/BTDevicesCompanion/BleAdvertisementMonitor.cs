using System.Diagnostics;
using BTDevicesCompanion.Core;
using Windows.Devices.Bluetooth;
using Windows.Devices.Bluetooth.Advertisement;

namespace BTDevicesCompanion;

internal sealed class BleAdvertisementMonitor : IBleWatcherController
{
    private static readonly Guid HidUuid = Guid.Parse(DeviceFingerprintMatcher.HidService);
    private readonly BluetoothLEAdvertisementWatcher watcher;
    private readonly RollingFileLogger logger;
    private readonly string modeName;
    private long startGeneration;
    private long stoppedGeneration;
    private BluetoothError lastStoppedError = BluetoothError.Success;
    private int disposed;

    public event Action<string>? HidAdvertisement;
    public event Action<string>? StoppedWithError;

    public BleAdvertisementMonitor(bool active, RollingFileLogger logger)
    {
        this.logger = logger;
        modeName = active ? "Active" : "Passive";
        watcher = new BluetoothLEAdvertisementWatcher
        {
            ScanningMode = active ? BluetoothLEScanningMode.Active : BluetoothLEScanningMode.Passive
        };
        watcher.Received += OnReceived;
        watcher.Stopped += OnStopped;
    }

    public bool IsRunning =>
        Volatile.Read(ref disposed) == 0 &&
        watcher.Status is BluetoothLEAdvertisementWatcherStatus.Started or BluetoothLEAdvertisementWatcherStatus.Stopping;

    public string StatusDescription => watcher.Status.ToString();

    public async Task StartAsync(CancellationToken cancellationToken = default)
    {
        if (Volatile.Read(ref disposed) != 0) return;
        if (watcher.Status == BluetoothLEAdvertisementWatcherStatus.Started) return;

        long generation = Interlocked.Increment(ref startGeneration);
        watcher.Start();
        logger.Write($"BLE watcher start requested: mode={modeName}, status={watcher.Status}");

        var elapsed = Stopwatch.StartNew();
        while (elapsed.Elapsed < TimeSpan.FromSeconds(10))
        {
            cancellationToken.ThrowIfCancellationRequested();
            if (Volatile.Read(ref disposed) != 0) return;
            var status = watcher.Status;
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

        throw new TimeoutException($"BLE watcher did not reach Started: {watcher.Status}");
    }

    public async Task PauseAsync(TimeSpan settleDelay, CancellationToken cancellationToken = default)
    {
        if (Volatile.Read(ref disposed) != 0) return;
        if (watcher.Status != BluetoothLEAdvertisementWatcherStatus.Stopped &&
            watcher.Status != BluetoothLEAdvertisementWatcherStatus.Created &&
            watcher.Status != BluetoothLEAdvertisementWatcherStatus.Aborted)
        {
            await Task.Run(() => watcher.Stop(), cancellationToken)
                .WaitAsync(TimeSpan.FromSeconds(1), cancellationToken)
                .ConfigureAwait(false);

            var elapsed = Stopwatch.StartNew();
            while (watcher.Status != BluetoothLEAdvertisementWatcherStatus.Stopped)
            {
                cancellationToken.ThrowIfCancellationRequested();
                if (watcher.Status == BluetoothLEAdvertisementWatcherStatus.Aborted)
                    throw new InvalidOperationException("BLE watcher aborted while pausing.");
                if (elapsed.Elapsed >= TimeSpan.FromSeconds(1))
                    throw new TimeoutException($"BLE watcher did not stop: {watcher.Status}");
                await Task.Delay(25, cancellationToken).ConfigureAwait(false);
            }
        }

        if (settleDelay > TimeSpan.Zero)
            await Task.Delay(settleDelay, cancellationToken).ConfigureAwait(false);
    }

    public void Stop()
    {
        try { watcher.Stop(); }
        catch { }
    }

    private void OnReceived(BluetoothLEAdvertisementWatcher sender, BluetoothLEAdvertisementReceivedEventArgs args)
    {
        if (Volatile.Read(ref disposed) == 0 && args.Advertisement.ServiceUuids.Contains(HidUuid))
            HidAdvertisement?.Invoke(args.BluetoothAddress.ToString("X12"));
    }

    private void OnStopped(BluetoothLEAdvertisementWatcher sender, BluetoothLEAdvertisementWatcherStoppedEventArgs args)
    {
        lastStoppedError = args.Error;
        Volatile.Write(ref stoppedGeneration, Volatile.Read(ref startGeneration));
        if (Volatile.Read(ref disposed) == 0 && args.Error != BluetoothError.Success)
            StoppedWithError?.Invoke(args.Error.ToString());
    }

    public void Dispose()
    {
        if (Interlocked.Exchange(ref disposed, 1) != 0) return;
        watcher.Received -= OnReceived;
        watcher.Stopped -= OnStopped;
        Stop();
    }
}
