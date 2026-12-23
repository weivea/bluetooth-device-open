using System.ComponentModel;
using System.Diagnostics;
using System.Drawing.Drawing2D;
using System.Runtime.InteropServices;
using BTDevicesCompanion.Core;
using Microsoft.Win32;

namespace BTDevicesCompanion;

internal sealed class TrayApplicationContext : ApplicationContext
{
    private const string RunKey = @"Software\Microsoft\Windows\CurrentVersion\Run";
    private const string RunName = "BTDevicesCompanion";

    private readonly RollingFileLogger logger;
    private readonly CompanionOrchestrator orchestrator;
    private readonly NotifyIcon tray;
    private readonly ContextMenuStrip menu = new();
    private readonly Control dispatcher = new();
    private readonly System.Windows.Forms.Timer timer = new() { Interval = 5000 };
    private Icon? icon;
    private Color? lastIconColor;
    private bool exiting;

    [DllImport("user32.dll")]
    private static extern bool DestroyIcon(IntPtr handle);

    public TrayApplicationContext(CompanionConfig config, RollingFileLogger logger)
    {
        this.logger = logger;
        var inspector = new CfgMgr32PnpInspector();
        var watcher = new BleAdvertisementMonitor(config.UseActiveScanning, logger);
        var beacon = new ReverseBleBeaconServer(logger);
        var workerRunner = new ProcessRevivalWorkerRunner(Application.ExecutablePath, logger);

        orchestrator = new CompanionOrchestrator(
            config,
            inspector,
            watcher,
            beacon,
            workerRunner,
            logger.Write);
        orchestrator.StateChanged += snapshot => Dispatch(() => ApplySnapshot(snapshot));
        orchestrator.UserError += message => Dispatch(() => ShowUserError(message));

        dispatcher.CreateControl();
        tray = new NotifyIcon { ContextMenuStrip = menu, Visible = true };
        menu.Opening += (_, _) => RenderMenu();
        timer.Tick += (_, _) => _ = RunUiActionAsync(() => orchestrator.RefreshAsync(waitForGate: false));
        SystemEvents.PowerModeChanged += OnPowerModeChanged;

        ApplySnapshot(orchestrator.GetSnapshot());
        timer.Start();
        _ = RunUiActionAsync(() => orchestrator.StartAsync());
    }

    private void Dispatch(Action action)
    {
        if (!exiting && dispatcher.IsHandleCreated)
            dispatcher.BeginInvoke(action);
    }

    private async Task RunUiActionAsync(Func<Task> action)
    {
        try { await action(); }
        catch (Exception ex)
        {
            if (!exiting) logger.Write($"UI background action error: {ex}");
        }
    }

    private void OnPowerModeChanged(object sender, PowerModeChangedEventArgs e)
    {
        if (e.Mode == PowerModes.Resume)
            Dispatch(() => _ = RunUiActionAsync(() => orchestrator.OnSystemResumeAsync()));
    }

    private void ShowUserError(string message)
    {
        if (exiting) return;
        tray.ShowBalloonTip(5000, "BT Devices Companion", message, ToolTipIcon.Error);
    }

    private void ApplySnapshot(CompanionSnapshot snapshot)
    {
        if (exiting) return;
        bool hasUnhealthy = snapshot.Devices.Any(d =>
            orchestrator.IsDeviceRevivalEnabled(d) &&
            DeviceFingerprintMatcher.GetStatus(d) == DeviceStatus.Unhealthy);
        string text = !snapshot.AutoReconnectEnabled ? "自动重连已暂停" :
            snapshot.IsReviving ? "正在唤醒..." :
            snapshot.OnlineDeviceCount > 0 ? $"已连接 · {snapshot.OnlineDeviceCount} 台设备在线" :
            hasUnhealthy ? "HID 驱动异常 · 右键重启节点" :
            snapshot.IsBeaconAdvertising ? "监听中 · 等待手机重连 (反向信标)" : "监听中 · 等待手机重连";
        Color color = !snapshot.AutoReconnectEnabled ? Color.Gray :
            snapshot.IsReviving ? Color.Orange :
            snapshot.OnlineDeviceCount > 0 ? Color.ForestGreen :
            hasUnhealthy ? Color.Crimson : Color.DodgerBlue;

        if (lastIconColor != color)
        {
            var old = icon;
            icon = CreateIcon(color);
            tray.Icon = icon;
            old?.Dispose();
            lastIconColor = color;
        }
        tray.Text = text;
    }

    private static Icon CreateIcon(Color color)
    {
        using var bitmap = new Bitmap(32, 32);
        using var graphics = Graphics.FromImage(bitmap);
        graphics.SmoothingMode = SmoothingMode.AntiAlias;
        using var background = new SolidBrush(Color.FromArgb(34, 41, 54));
        graphics.FillEllipse(background, 1, 1, 30, 30);
        using var dot = new SolidBrush(color);
        graphics.FillEllipse(dot, 7, 7, 18, 18);
        IntPtr handle = bitmap.GetHicon();
        try { return (Icon)Icon.FromHandle(handle).Clone(); }
        finally { DestroyIcon(handle); }
    }

    private void RenderMenu()
    {
        var snapshot = orchestrator.GetSnapshot();
        menu.Items.Clear();
        menu.Items.Add(new ToolStripMenuItem(tray.Text) { Enabled = false });
        menu.Items.Add("立即重新连接", null, (_, _) =>
            _ = RunUiActionAsync(() => orchestrator.TriggerManualReconnectAsync()));

        var unhealthyHidNodes = snapshot.Devices
            .Where(orchestrator.IsDeviceRevivalEnabled)
            .SelectMany(d => DeviceFingerprintMatcher.GetUnhealthyHidServices(d)
                .Select(n => (Device: d, Node: n)))
            .ToArray();
        if (unhealthyHidNodes.Length > 0)
        {
            menu.Items.Add("重启异常 HID 驱动节点（需管理员）", null, (_, _) =>
                _ = RunUiActionAsync(() => RestartUnhealthyHidNodesAsync(unhealthyHidNodes)));
        }

        var pairedMenu = new ToolStripMenuItem("已配对设备");
        foreach (var device in snapshot.Devices.Where(d =>
            DeviceFingerprintMatcher.HasHidService(d) ||
            DeviceFingerprintMatcher.HasHidCollection(d) ||
            DeviceFingerprintMatcher.HasTrustedFingerprint(d) ||
            orchestrator.IsDeviceRevivalEnabled(d)))
        {
            bool enabled = orchestrator.IsDeviceRevivalEnabled(device);
            var unhealthyService = DeviceFingerprintMatcher.GetUnhealthyHidServices(device).FirstOrDefault();
            string status = DeviceFingerprintMatcher.GetStatus(device) switch
            {
                DeviceStatus.Online => "在线",
                DeviceStatus.Unhealthy when unhealthyService?.ProblemCode is uint code => $"驱动异常 (Code {code})",
                DeviceStatus.Unhealthy => "异常",
                _ => "待唤醒"
            };
            string addressSuffix = device.Address.Length >= 4 ? device.Address[^4..] : device.Address;
            var item = new ToolStripMenuItem($"{device.DisplayName} · {addressSuffix} · {status}") { Checked = enabled };
            string targetAddress = device.Address;
            item.Click += (_, _) =>
                _ = RunUiActionAsync(() => orchestrator.ToggleDeviceOverrideAsync(targetAddress));
            pairedMenu.DropDownItems.Add(item);
        }
        if (pairedMenu.DropDownItems.Count == 0)
            pairedMenu.DropDownItems.Add(new ToolStripMenuItem("无设备") { Enabled = false });
        menu.Items.Add(pairedMenu);

        var auto = new ToolStripMenuItem("自动重连") { Checked = snapshot.AutoReconnectEnabled };
        auto.Click += (_, _) =>
            _ = RunUiActionAsync(() => orchestrator.SetAutoReconnectAsync(!snapshot.AutoReconnectEnabled));
        menu.Items.Add(auto);

        var startup = new ToolStripMenuItem("开机自动启动") { Checked = IsStartupEnabled() };
        startup.Click += (_, _) =>
        {
            using var key = Registry.CurrentUser.CreateSubKey(RunKey);
            if (startup.Checked) key.DeleteValue(RunName, false);
            else key.SetValue(RunName, $"\"{Application.ExecutablePath}\"");
        };
        menu.Items.Add(startup);

        menu.Items.Add("查看日志", null, (_, _) =>
        {
            logger.Write("Log opened.");
            Process.Start(new ProcessStartInfo(Path.Combine(CompanionConfig.DefaultDirectory, "companion.log"))
            {
                UseShellExecute = true
            });
        });
        menu.Items.Add("退出", null, (_, _) => ExitThread());
    }

    private async Task RestartUnhealthyHidNodesAsync((PairedDevice Device, DeviceNode Node)[] targets)
    {
        foreach (var (device, node) in targets)
        {
            if (exiting) return;
            if (node.InstanceId.IndexOfAny(['"', '\r', '\n']) >= 0) continue;

            logger.Write($"Manual HID node restart requested: address={device.Address} problem={node.ProblemCode} instanceId={node.InstanceId}");
            try
            {
                using var process = Process.Start(new ProcessStartInfo("pnputil.exe", $"/restart-device \"{node.InstanceId}\"")
                {
                    UseShellExecute = true,
                    Verb = "runas",
                    WindowStyle = ProcessWindowStyle.Hidden
                });
                if (process is null)
                {
                    logger.Write($"Manual HID node restart failed to launch pnputil for {device.Address}.");
                    continue;
                }

                using var cts = new CancellationTokenSource(TimeSpan.FromSeconds(20));
                await process.WaitForExitAsync(cts.Token).ConfigureAwait(false);
                logger.Write($"Manual HID node restart completed: address={device.Address} exitCode={process.ExitCode}");
            }
            catch (Win32Exception ex) when (ex.NativeErrorCode == 1223)
            {
                logger.Write($"Manual HID node restart cancelled by UAC: address={device.Address}");
                return;
            }
            catch (Exception ex)
            {
                logger.Write($"Manual HID node restart failed: address={device.Address} error={ex.Message}");
                Dispatch(() => ShowUserError($"重启 HID 驱动节点失败：{ex.Message}"));
            }
        }

        await Task.Delay(500).ConfigureAwait(false);
        await orchestrator.RefreshAsync(waitForGate: true).ConfigureAwait(false);
    }

    private static bool IsStartupEnabled()
    {
        using var key = Registry.CurrentUser.OpenSubKey(RunKey);
        return key?.GetValue(RunName) is string value &&
            string.Equals(value, $"\"{Application.ExecutablePath}\"", StringComparison.OrdinalIgnoreCase);
    }

    protected override void ExitThreadCore()
    {
        exiting = true;
        timer.Stop();
        timer.Dispose();
        SystemEvents.PowerModeChanged -= OnPowerModeChanged;
        orchestrator.Dispose();
        tray.Visible = false;
        tray.Dispose();
        icon?.Dispose();
        menu.Dispose();
        dispatcher.Dispose();
        base.ExitThreadCore();
    }
}
