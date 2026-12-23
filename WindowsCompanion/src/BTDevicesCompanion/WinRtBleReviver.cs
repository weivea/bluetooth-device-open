using System.Diagnostics;
using BTDevicesCompanion.Core;
using Windows.Devices.Bluetooth;
using Windows.Foundation;

namespace BTDevicesCompanion;

internal static class WinRtBleReviver
{
    public const int TimeoutExitCode = 2;

    private static async Task<T> RunStageAsync<T>(string stage, Func<IAsyncOperation<T>> start, RollingFileLogger logger)
    {
        var elapsed = Stopwatch.StartNew();
        logger.Write($"Worker pid={Environment.ProcessId} {stage} started elapsedMs=0");
        var operation = start();
        try
        {
            T result = await operation.AsTask().WaitAsync(TimeSpan.FromSeconds(15)).ConfigureAwait(false);
            logger.Write($"Worker pid={Environment.ProcessId} {stage} completed elapsedMs={elapsed.ElapsedMilliseconds}");
            return result;
        }
        catch (TimeoutException)
        {
            logger.Write($"Worker pid={Environment.ProcessId} {stage} timeout; Cancel started elapsedMs={elapsed.ElapsedMilliseconds}");
            operation.Cancel();
            logger.Write($"Worker pid={Environment.ProcessId} {stage} Cancel completed elapsedMs={elapsed.ElapsedMilliseconds}");
            throw;
        }
    }

    public static async Task<int> RunWorkerAsync(string id, RollingFileLogger logger)
    {
        var elapsed = Stopwatch.StartNew();
        BluetoothLEDevice? device = null;
        try
        {
            device = await RunStageAsync("FromIdAsync", () => BluetoothLEDevice.FromIdAsync(id), logger).ConfigureAwait(false)
                ?? throw new InvalidOperationException("Windows could not open the paired BLE device.");
            logger.Write($"Worker pid={Environment.ProcessId} device opened address={device.BluetoothAddress:X12} connectionStatus={device.ConnectionStatus} elapsedMs={elapsed.ElapsedMilliseconds}");
            var result = await RunStageAsync("GetGattServicesAsync(Uncached)",
                () => device.GetGattServicesAsync(BluetoothCacheMode.Uncached), logger).ConfigureAwait(false);
            bool hid = result.Services.Any(s => s.Uuid == Guid.Parse(DeviceFingerprintMatcher.HidService));
            logger.Write($"Worker pid={Environment.ProcessId} GATT result={result.Status} services={result.Services.Count} hid={hid} connectionStatus={device.ConnectionStatus} elapsedMs={elapsed.ElapsedMilliseconds}");
            foreach (var service in result.Services) service.Dispose();
            return result.Status == Windows.Devices.Bluetooth.GenericAttributeProfile.GattCommunicationStatus.Success && hid ? 0 : 1;
        }
        catch (TimeoutException ex)
        {
            logger.Write($"Worker pid={Environment.ProcessId} timed out elapsedMs={elapsed.ElapsedMilliseconds}: {ex.Message}");
            return TimeoutExitCode;
        }
        finally
        {
            if (device is not null)
            {
                logger.Write($"Worker pid={Environment.ProcessId} Dispose started elapsedMs={elapsed.ElapsedMilliseconds}");
                device.Dispose();
                logger.Write($"Worker pid={Environment.ProcessId} Dispose completed elapsedMs={elapsed.ElapsedMilliseconds}");
            }
        }
    }
}
