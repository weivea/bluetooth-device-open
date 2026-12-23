using Windows.Devices.Bluetooth.Advertisement;
using BTDevicesCompanion.Core;
using System.Collections.Concurrent;

namespace BTDevicesCompanion;

static class Program
{
    [STAThread]
    static int Main(string[] args)
    {
        try
        {
            if (args.Length == 2 && args[0] == "--revive-id")
                return WinRtBleReviver.RunWorkerAsync(args[1], new RollingFileLogger()).GetAwaiter().GetResult();
            if (args.Contains("--probe-scanning"))
                return ProbeScanning().GetAwaiter().GetResult();
            if (args.Contains("--status"))
                return PrintStatus().GetAwaiter().GetResult();
            using var mutex = new Mutex(true, @"Local\BTDevicesCompanion_SingleInstance", out bool created);
            if (!created) return 0;
            var logger = new RollingFileLogger();
            var config = CompanionConfig.Load();
            ApplicationConfiguration.Initialize();
            Application.ThreadException += (_, e) =>
            {
                logger.Write($"Unhandled UI thread exception: {e.Exception}");
            };
            AppDomain.CurrentDomain.UnhandledException += (_, e) =>
            {
                logger.Write($"Unhandled AppDomain exception (terminating={e.IsTerminating}): {e.ExceptionObject}");
            };
            logger.Write("Companion started.");
            Application.Run(new TrayApplicationContext(config, logger));
            logger.Write("Companion stopped.");
            return 0;
        }
        catch (Exception ex)
        {
            new RollingFileLogger().Write($"Process pid={Environment.ProcessId} failed: {ex}");
            if (args.Length != 0)
                Console.Error.WriteLine(ex);
            return 1;
        }
    }

    private static async Task<int> PrintStatus()
    {
        var devices = await new CfgMgr32PnpInspector().InspectAsync();
        foreach (var device in devices)
        {
            Console.WriteLine($"{device.DisplayName} {device.Address}: {DeviceFingerprintMatcher.GetStatus(device)} ({device.DeviceId})");
            foreach (var node in device.Nodes)
                Console.WriteLine($"  present={node.IsPresent} problem={node.ProblemCode?.ToString() ?? "unknown"} {node.InstanceId}");
        }
        return 0;
    }

    private static async Task<int> ProbeScanning()
    {
        foreach (var mode in new[] { BluetoothLEScanningMode.Passive, BluetoothLEScanningMode.Active })
        {
            var counts = new ConcurrentDictionary<ulong, int>();
            string? error = null;
            var watcher = new BluetoothLEAdvertisementWatcher { ScanningMode = mode };
            watcher.Received += (_, e) =>
            {
                if (e.Advertisement.ServiceUuids.Contains(Guid.Parse("00001812-0000-1000-8000-00805f9b34fb")))
                    counts.AddOrUpdate(e.BluetoothAddress, 1, (_, count) => count + 1);
            };
            watcher.Stopped += (_, e) =>
            {
                if (e.Error != Windows.Devices.Bluetooth.BluetoothError.Success)
                    error = e.Error.ToString();
            };
            watcher.Start();
            await Task.Delay(TimeSpan.FromSeconds(3));
            watcher.Stop();
            if (error is not null) throw new InvalidOperationException($"{mode} scan failed: {error}");
            Console.WriteLine($"{mode}: {counts.Values.Sum()} HID advertisements in 3 seconds");
            foreach (var pair in counts) Console.WriteLine($"  {pair.Key:X12}: {pair.Value}");
        }
        return 0;
    }
}
