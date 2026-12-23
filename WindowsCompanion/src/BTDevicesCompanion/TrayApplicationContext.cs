using System.ComponentModel;
using System.Diagnostics;
using BTDevicesCompanion.Core;
using Microsoft.Win32;

namespace BTDevicesCompanion;

internal sealed class TrayApplicationContext : ApplicationContext
{
    private readonly RollingFileLogger logger;
    private readonly CompanionOrchestrator orchestrator;
    private readonly SingleInstanceActivation activation;
    private readonly NotifyIcon tray;
    private readonly ContextMenuStrip menu = new();
    private readonly Control dispatcher = new();
    private readonly System.Windows.Forms.Timer timer = new() { Interval = 5000 };
    private readonly Icon? appIcon;
    private readonly Font boldMenuFont;
    private readonly string? initialWarning;
    private StatusWindow? statusWindow;
    private Icon? trayIcon;
    private CompanionVisualSeverity? lastIconSeverity;
    private bool pendingBalloonOpensRepairGuide;
    private bool showedMinimizeHint;
    private bool exiting;

    public TrayApplicationContext(
        CompanionConfig config,
        RollingFileLogger logger,
        string? configRecoveryWarning = null)
    {
        this.logger = logger;
        initialWarning = configRecoveryWarning;
        appIcon = TrayIconRenderer.TryLoadAppIcon();
        boldMenuFont = new Font(menu.Font, FontStyle.Bold);

        var adapterInspector = new WinRtBluetoothAdapterInspector(logger);
        var inspector = new CfgMgr32PnpInspector();
        var watcher = new BleAdvertisementMonitor(config.UseActiveScanning, logger);
        var beacon = new ReverseBleBeaconServer(logger);
        var workerRunner = new ProcessRevivalWorkerRunner(logger);

        orchestrator = new CompanionOrchestrator(
            config,
            inspector,
            watcher,
            beacon,
            workerRunner,
            logger.Write,
            adapterInspector: adapterInspector);
        orchestrator.StateChanged += snapshot => Dispatch(() => ApplySnapshot(snapshot));
        orchestrator.UserError += message => Dispatch(() => ShowBalloon(message, ToolTipIcon.Error));
        orchestrator.DeviceRepairAttentionNeeded += (device, health) => Dispatch(() =>
        {
            pendingBalloonOpensRepairGuide = true;
            string reason = health.ConsecutiveTimeouts >= 2
                ? $"「{device.DisplayName}」连续 {health.ConsecutiveTimeouts} 次唤醒超时"
                : $"「{device.DisplayName}」连续 {health.ConsecutiveFailures} 次唤醒失败";
            ShowBalloon($"{reason}，请点击此处查看「双端删除旧配对」重配指引。", ToolTipIcon.Warning);
        });

        dispatcher.CreateControl();
        tray = new NotifyIcon { ContextMenuStrip = menu, Visible = true };
        tray.MouseClick += (_, e) =>
        {
            if (e.Button == MouseButtons.Left)
                OpenStatusWindow();
        };
        tray.DoubleClick += (_, _) => OpenStatusWindow();
        tray.BalloonTipClicked += (_, _) =>
        {
            bool openRepair = pendingBalloonOpensRepairGuide;
            pendingBalloonOpensRepairGuide = false;
            OpenStatusWindow(expandRepairGuide: openRepair);
        };

        menu.Opening += (_, _) => RenderMenu();
        timer.Tick += (_, _) => _ = RunUiActionAsync(() => orchestrator.RefreshAsync(waitForGate: false));
        SystemEvents.PowerModeChanged += OnPowerModeChanged;

        activation = new SingleInstanceActivation();
        activation.StartListening(() => Dispatch(() =>
        {
            logger.Write("Secondary launch detected; activating status window.");
            OpenStatusWindow();
        }));

        ApplySnapshot(orchestrator.GetSnapshot());
        timer.Start();

        if (!config.OnboardingCompleted || !string.IsNullOrWhiteSpace(initialWarning))
            OpenStatusWindow();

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

    private void ShowBalloon(string message, ToolTipIcon iconKind)
    {
        if (exiting) return;
        try
        {
            tray.ShowBalloonTip(5000, CompanionPresentationBuilder.ProductDisplayName, message, iconKind);
        }
        catch (Exception ex)
        {
            logger.Write($"ShowBalloonTip failed: {ex.Message}");
        }
    }

    private void OpenStatusWindow(bool expandRepairGuide = false)
    {
        if (exiting) return;
        if (statusWindow is null || statusWindow.IsDisposed)
        {
            statusWindow = new StatusWindow(
                appIcon,
                initialWarning,
                onManualReconnect: () => orchestrator.TriggerManualReconnectAsync(),
                onOpenBluetoothSettings: OpenWindowsBluetoothSettingsSafe,
                onRestartUnhealthyHidNodes: RestartCurrentUnhealthyHidNodesAsync,
                onToggleDevice: address => orchestrator.ToggleDeviceOverrideAsync(address),
                onSetAutoReconnect: enabled => orchestrator.SetAutoReconnectAsync(enabled),
                onSetOnboardingCompleted: completed => orchestrator.SetOnboardingCompletedAsync(completed),
                onSetStartupEnabled: SetStartupEnabledSafe,
                onCopyDiagnosticReport: CopyDiagnosticReportSafe,
                onOpenLogFile: OpenLogFileSafe,
                onOpenDataFolder: OpenDataFolderSafe,
                onRequestExit: ExitThread);

            statusWindow.VisibleChanged += (_, _) =>
            {
                if (!exiting && statusWindow is { Visible: false } && !showedMinimizeHint)
                {
                    showedMinimizeHint = true;
                    pendingBalloonOpensRepairGuide = false;
                    ShowBalloon("已最小化到系统托盘，后台持续守护蓝牙连接；点击托盘图标可随时打开状态窗口。", ToolTipIcon.Info);
                }
            };
        }

        statusWindow.ApplyState(orchestrator.GetSnapshot(), orchestrator.Config);
        statusWindow.ShowAndBringToFront(expandRepairGuide);
    }

    private void ApplySnapshot(CompanionSnapshot snapshot)
    {
        if (exiting) return;
        var presentation = CompanionPresentationBuilder.Build(snapshot, orchestrator.Config);

        if (lastIconSeverity != presentation.Severity)
        {
            var old = trayIcon;
            trayIcon = TrayIconRenderer.CreateStatusIcon(presentation.Severity);
            tray.Icon = trayIcon;
            old?.Dispose();
            lastIconSeverity = presentation.Severity;
        }

        tray.Text = presentation.TrayTooltip;

        if (statusWindow is { IsDisposed: false })
            statusWindow.ApplyState(snapshot, orchestrator.Config);
    }

    private void RenderMenu()
    {
        var snapshot = orchestrator.GetSnapshot();
        var presentation = CompanionPresentationBuilder.Build(snapshot, orchestrator.Config);
        while (menu.Items.Count > 0)
        {
            var old = menu.Items[0];
            menu.Items.RemoveAt(0);
            old.Dispose();
        }

        menu.Items.Add(new ToolStripMenuItem(presentation.Headline) { Enabled = false });

        var openWindowItem = new ToolStripMenuItem("打开状态与引导窗口", null, (_, _) => OpenStatusWindow())
        {
            Font = boldMenuFont
        };
        menu.Items.Add(openWindowItem);

        menu.Items.Add("立即重新连接", null, (_, _) =>
            _ = RunUiActionAsync(TriggerManualReconnectFromMenuAsync));

        var unhealthyHidNodes = GetUnhealthyHidTargets(snapshot);
        if (unhealthyHidNodes.Length > 0)
        {
            menu.Items.Add("重启异常 HID 驱动节点（需管理员）", null, (_, _) =>
                _ = RunUiActionAsync(() => RestartUnhealthyHidNodesAsync(unhealthyHidNodes)));
        }

        menu.Items.Add("打开 Windows 蓝牙设置", null, (_, _) => OpenWindowsBluetoothSettingsSafe());
        menu.Items.Add(new ToolStripSeparator());

        var pairedMenu = new ToolStripMenuItem("已配对设备");
        var relevant = CompanionPresentationBuilder.GetRelevantDevices(snapshot.Devices, orchestrator.Config);
        foreach (var device in relevant)
        {
            bool enabled = orchestrator.IsDeviceRevivalEnabled(device);
            var health = CompanionPresentationBuilder.GetDeviceHealth(snapshot, device.Address);
            var badge = CompanionPresentationBuilder.GetDeviceBadge(device, orchestrator.Config, health);
            string addressSuffix = device.Address.Length >= 4 ? device.Address[^4..] : device.Address;
            var item = new ToolStripMenuItem($"{device.DisplayName} · {addressSuffix} · {badge.Label}") { Checked = enabled };
            string targetAddress = device.Address;
            item.Click += (_, _) =>
                _ = RunUiActionAsync(() => orchestrator.ToggleDeviceOverrideAsync(targetAddress));
            pairedMenu.DropDownItems.Add(item);
        }
        if (pairedMenu.DropDownItems.Count == 0)
        {
            pairedMenu.DropDownItems.Add(new ToolStripMenuItem("未检测到已配对的 BT 外设") { Enabled = false });
            pairedMenu.DropDownItems.Add("查看首次配对指引...", null, (_, _) => OpenStatusWindow());
        }
        menu.Items.Add(pairedMenu);
        menu.Items.Add(new ToolStripSeparator());

        var auto = new ToolStripMenuItem("自动重连") { Checked = snapshot.AutoReconnectEnabled };
        auto.Click += (_, _) =>
            _ = RunUiActionAsync(() => orchestrator.SetAutoReconnectAsync(!snapshot.AutoReconnectEnabled));
        menu.Items.Add(auto);

        var startupState = AppPathsAndStartup.GetStartupState(out _);
        string startupLabel = startupState == StartupRegistryState.EnabledDifferentPath
            ? "开机自动启动（点击更新为当前路径）"
            : "开机自动启动";
        var startup = new ToolStripMenuItem(startupLabel)
        {
            Checked = startupState == StartupRegistryState.EnabledCurrentPath
        };
        startup.Click += (_, _) =>
        {
            bool enable = startupState != StartupRegistryState.EnabledCurrentPath;
            SetStartupEnabledSafe(enable);
        };
        menu.Items.Add(startup);
        menu.Items.Add(new ToolStripSeparator());

        var helpMenu = new ToolStripMenuItem("诊断与帮助");
        helpMenu.DropDownItems.Add("断连双端重配指引...", null, (_, _) => OpenStatusWindow(expandRepairGuide: true));
        helpMenu.DropDownItems.Add("复制诊断报告", null, (_, _) =>
        {
            CopyDiagnosticReportSafe();
            pendingBalloonOpensRepairGuide = false;
            ShowBalloon("诊断报告已复制到剪贴板。", ToolTipIcon.Info);
        });
        helpMenu.DropDownItems.Add("查看日志", null, (_, _) => OpenLogFileSafe());
        helpMenu.DropDownItems.Add("打开配置与日志目录", null, (_, _) => OpenDataFolderSafe());
        helpMenu.DropDownItems.Add(new ToolStripSeparator());
        helpMenu.DropDownItems.Add($"开源主页 · v{AppPathsAndStartup.GetAppVersion()}", null, (_, _) => OpenRepositorySafe());
        menu.Items.Add(helpMenu);

        menu.Items.Add(new ToolStripSeparator());
        menu.Items.Add("退出", null, (_, _) => ExitThread());
    }

    private async Task TriggerManualReconnectFromMenuAsync()
    {
        var result = await orchestrator.TriggerManualReconnectAsync();
        Dispatch(() =>
        {
            pendingBalloonOpensRepairGuide = result.Outcome is ManualReconnectOutcome.UnhealthyNeedsNodeRestart;
            switch (result.Outcome)
            {
                case ManualReconnectOutcome.Triggered:
                    ShowBalloon($"已触发唤醒 {result.TargetCount} 台设备，请保持 iPhone「BT 外设」在前台。", ToolTipIcon.Info);
                    break;
                case ManualReconnectOutcome.AlreadyOnline:
                    ShowBalloon($"当前已有 {result.TargetCount} 台设备在线，无需重连。", ToolTipIcon.Info);
                    break;
                case ManualReconnectOutcome.AlreadyInProgress:
                    ShowBalloon("正在唤醒蓝牙连接，请稍候...", ToolTipIcon.Info);
                    break;
                case ManualReconnectOutcome.BluetoothUnavailable:
                    ShowBalloon("Windows 蓝牙当前未开启或不可用，请先打开 Windows 蓝牙设置。", ToolTipIcon.Warning);
                    break;
                case ManualReconnectOutcome.UnhealthyNeedsNodeRestart:
                    ShowBalloon($"「{result.DeviceDisplayName}」存在 HID 驱动异常，请点击「重启异常 HID 驱动节点（需管理员）」。", ToolTipIcon.Warning);
                    break;
                default:
                    ShowBalloon("未发现需要唤醒的已配对设备，点击托盘图标可查看配对指引。", ToolTipIcon.Info);
                    break;
            }
        });
    }

    private (PairedDevice Device, DeviceNode Node)[] GetUnhealthyHidTargets(CompanionSnapshot snapshot) =>
        snapshot.Devices
            .Where(orchestrator.IsDeviceRevivalEnabled)
            .SelectMany(d => DeviceFingerprintMatcher.GetUnhealthyHidServices(d)
                .Select(n => (Device: d, Node: n)))
            .ToArray();

    private Task RestartCurrentUnhealthyHidNodesAsync()
    {
        var targets = GetUnhealthyHidTargets(orchestrator.GetSnapshot());
        if (targets.Length == 0)
        {
            ShowBalloon("当前未检测到需要重启的异常 HID 驱动节点。", ToolTipIcon.Info);
            return Task.CompletedTask;
        }
        return RestartUnhealthyHidNodesAsync(targets);
    }

    private async Task RestartUnhealthyHidNodesAsync((PairedDevice Device, DeviceNode Node)[] targets)
    {
        string deviceNames = string.Join("、", targets.Select(t => t.Device.DisplayName).Distinct());
        var confirm = MessageBox.Show(
            $"即将仅针对异常的蓝牙 HID 驱动节点（{deviceNames}，共 {targets.Length} 个节点）执行单节点重启（pnputil /restart-device），不会影响其他蓝牙或键鼠设备。\n\n接下来 Windows 会弹出管理员权限（UAC）确认窗口，是否继续？",
            $"{CompanionPresentationBuilder.ProductDisplayName} - 重启异常 HID 驱动节点",
            MessageBoxButtons.OKCancel,
            MessageBoxIcon.Question);
        if (confirm != DialogResult.OK)
        {
            logger.Write("Manual HID node restart cancelled by user confirmation dialog.");
            return;
        }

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
                Dispatch(() => ShowBalloon($"重启 HID 驱动节点失败：{ex.Message}", ToolTipIcon.Error));
            }
        }

        await Task.Delay(500).ConfigureAwait(false);
        await orchestrator.RefreshAsync(waitForGate: true).ConfigureAwait(false);
    }

    private void SetStartupEnabledSafe(bool enabled)
    {
        try
        {
            AppPathsAndStartup.SetStartupEnabled(enabled);
            logger.Write($"Startup registry updated: enabled={enabled} exe={AppPathsAndStartup.ResolveExecutablePath()}");
        }
        catch (Exception ex)
        {
            logger.Write($"Failed to update startup registry: {ex}");
            ShowBalloon($"设置开机自动启动失败：{ex.Message}", ToolTipIcon.Error);
        }
    }

    private void OpenWindowsBluetoothSettingsSafe()
    {
        try
        {
            logger.Write("Opening Windows Bluetooth Settings (ms-settings:bluetooth).");
            AppPathsAndStartup.OpenWindowsBluetoothSettings();
        }
        catch (Exception ex)
        {
            logger.Write($"Failed to open Windows Bluetooth Settings: {ex}");
            ShowBalloon($"无法打开 Windows 蓝牙设置：{ex.Message}", ToolTipIcon.Error);
        }
    }

    private void CopyDiagnosticReportSafe()
    {
        try
        {
            string report = DiagnosticReportBuilder.Build(
                orchestrator.GetSnapshot(),
                orchestrator.Config,
                AppPathsAndStartup.GetAppVersion(),
                Environment.OSVersion.VersionString,
                logger.ReadTailLines(35));
            Clipboard.SetText(report);
            logger.Write("Diagnostic report copied to clipboard.");
        }
        catch (Exception ex)
        {
            logger.Write($"Failed to copy diagnostic report: {ex}");
            ShowBalloon($"复制诊断报告失败：{ex.Message}", ToolTipIcon.Error);
        }
    }

    private void OpenLogFileSafe()
    {
        try
        {
            logger.Write("Log opened.");
            AppPathsAndStartup.OpenLogFile(logger.LogPath);
        }
        catch (Exception ex)
        {
            logger.Write($"Failed to open log file: {ex}");
            ShowBalloon($"无法打开日志文件：{ex.Message}", ToolTipIcon.Error);
        }
    }

    private void OpenDataFolderSafe()
    {
        try
        {
            AppPathsAndStartup.OpenFolder(CompanionConfig.DefaultDirectory);
        }
        catch (Exception ex)
        {
            logger.Write($"Failed to open data folder: {ex}");
            ShowBalloon($"无法打开日志目录：{ex.Message}", ToolTipIcon.Error);
        }
    }

    private void OpenRepositorySafe()
    {
        try
        {
            AppPathsAndStartup.OpenUrl(AppPathsAndStartup.RepositoryUrl);
        }
        catch (Exception ex)
        {
            logger.Write($"Failed to open repository URL: {ex}");
        }
    }

    protected override void ExitThreadCore()
    {
        exiting = true;
        activation.Dispose();
        timer.Stop();
        timer.Dispose();
        SystemEvents.PowerModeChanged -= OnPowerModeChanged;
        if (statusWindow is { IsDisposed: false })
        {
            statusWindow.PrepareForApplicationExit();
            statusWindow.Close();
            statusWindow.Dispose();
        }
        orchestrator.Dispose();
        tray.Visible = false;
        tray.Dispose();
        trayIcon?.Dispose();
        appIcon?.Dispose();
        boldMenuFont.Dispose();
        menu.Dispose();
        dispatcher.Dispose();
        base.ExitThreadCore();
    }
}

