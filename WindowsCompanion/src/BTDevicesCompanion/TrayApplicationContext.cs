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
                ? L.T($"「{device.DisplayName}」连续 {health.ConsecutiveTimeouts} 次唤醒超时", $"\"{device.DisplayName}\" wake timed out {health.ConsecutiveTimeouts} times")
                : L.T($"「{device.DisplayName}」连续 {health.ConsecutiveFailures} 次唤醒失败", $"\"{device.DisplayName}\" wake failed {health.ConsecutiveFailures} times");
            ShowBalloon(
                L.T($"{reason}，请点击此处查看「双端删除旧配对」重配指引。", $"{reason}. Click here to view the two-sided re-pairing guide."),
                ToolTipIcon.Warning);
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
            tray.ShowBalloonTip(5000, CompanionPresentationBuilder.LocalizedProductDisplayName, message, iconKind);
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
                onSetLanguage: language => orchestrator.SetLanguageAsync(language),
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
                    ShowBalloon(
                        L.T(
                            "已最小化到系统托盘，后台持续守护蓝牙连接；点击托盘图标可随时打开状态窗口。",
                            "Minimized to system tray. Click the tray icon anytime to reopen the status window."),
                        ToolTipIcon.Info);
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

        var openWindowItem = new ToolStripMenuItem(L.T("打开状态与引导窗口", "Open Status & Guide Window"), null, (_, _) => OpenStatusWindow())
        {
            Font = boldMenuFont
        };
        menu.Items.Add(openWindowItem);

        menu.Items.Add(L.T("立即重新连接", "Reconnect Now"), null, (_, _) =>
            _ = RunUiActionAsync(TriggerManualReconnectFromMenuAsync));

        var unhealthyHidNodes = GetUnhealthyHidTargets(snapshot);
        if (unhealthyHidNodes.Length > 0)
        {
            menu.Items.Add(L.T("重启异常 HID 驱动节点（需管理员）", "Restart Unhealthy HID Node (Admin)"), null, (_, _) =>
                _ = RunUiActionAsync(() => RestartUnhealthyHidNodesAsync(unhealthyHidNodes)));
        }

        menu.Items.Add(L.T("打开 Windows 蓝牙设置", "Open Windows Bluetooth Settings"), null, (_, _) => OpenWindowsBluetoothSettingsSafe());
        menu.Items.Add(new ToolStripSeparator());

        var pairedMenu = new ToolStripMenuItem(L.T("已配对设备", "Paired Devices"));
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
            pairedMenu.DropDownItems.Add(new ToolStripMenuItem(L.T("未检测到已配对的 BT 外设", "No Paired BT Devices Found")) { Enabled = false });
            pairedMenu.DropDownItems.Add(L.T("查看首次配对指引...", "View Pairing Guide..."), null, (_, _) => OpenStatusWindow());
        }
        menu.Items.Add(pairedMenu);
        menu.Items.Add(new ToolStripSeparator());

        var auto = new ToolStripMenuItem(L.T("自动重连", "Auto-Reconnect")) { Checked = snapshot.AutoReconnectEnabled };
        auto.Click += (_, _) =>
            _ = RunUiActionAsync(() => orchestrator.SetAutoReconnectAsync(!snapshot.AutoReconnectEnabled));
        menu.Items.Add(auto);

        var startupState = AppPathsAndStartup.GetStartupState(out _);
        string startupLabel = startupState == StartupRegistryState.EnabledDifferentPath
            ? L.T("开机自动启动（点击更新为当前路径）", "Launch at Login (Update Path)")
            : L.T("开机自动启动", "Launch at Login");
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

        var langMenu = new ToolStripMenuItem(L.T("语言 (Language)", "Language"));
        var langSystem = new ToolStripMenuItem(L.T("跟随系统", "Follow System")) { Checked = AppLocalization.CurrentPreference == AppLanguageMode.System };
        langSystem.Click += (_, _) => _ = RunUiActionAsync(() => orchestrator.SetLanguageAsync("system"));
        var langZh = new ToolStripMenuItem("简体中文") { Checked = AppLocalization.CurrentPreference == AppLanguageMode.ZhHans };
        langZh.Click += (_, _) => _ = RunUiActionAsync(() => orchestrator.SetLanguageAsync("zh-Hans"));
        var langEn = new ToolStripMenuItem("English") { Checked = AppLocalization.CurrentPreference == AppLanguageMode.En };
        langEn.Click += (_, _) => _ = RunUiActionAsync(() => orchestrator.SetLanguageAsync("en"));
        langMenu.DropDownItems.Add(langSystem);
        langMenu.DropDownItems.Add(langZh);
        langMenu.DropDownItems.Add(langEn);
        menu.Items.Add(langMenu);
        menu.Items.Add(new ToolStripSeparator());

        var helpMenu = new ToolStripMenuItem(L.T("诊断与帮助", "Diagnostics & Help"));
        helpMenu.DropDownItems.Add(L.T("断连双端重配指引...", "Two-Sided Re-Pairing Guide..."), null, (_, _) => OpenStatusWindow(expandRepairGuide: true));
        helpMenu.DropDownItems.Add(L.T("复制诊断报告", "Copy Diagnostic Report"), null, (_, _) =>
        {
            CopyDiagnosticReportSafe();
            pendingBalloonOpensRepairGuide = false;
            ShowBalloon(L.T("诊断报告已复制到剪贴板。", "Diagnostic report copied to clipboard."), ToolTipIcon.Info);
        });
        helpMenu.DropDownItems.Add(L.T("查看日志", "View Log"), null, (_, _) => OpenLogFileSafe());
        helpMenu.DropDownItems.Add(L.T("打开配置与日志目录", "Open Config & Log Folder"), null, (_, _) => OpenDataFolderSafe());
        helpMenu.DropDownItems.Add(new ToolStripSeparator());
        helpMenu.DropDownItems.Add(L.T($"开源主页 · v{AppPathsAndStartup.GetAppVersion()}", $"GitHub · v{AppPathsAndStartup.GetAppVersion()}"), null, (_, _) => OpenRepositorySafe());
        menu.Items.Add(helpMenu);

        menu.Items.Add(new ToolStripSeparator());
        menu.Items.Add(L.T("退出", "Exit"), null, (_, _) => ExitThread());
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
                    ShowBalloon(L.T($"已触发唤醒 {result.TargetCount} 台设备，请保持 iPhone「BT 外设」在前台。", $"Waking {result.TargetCount} device(s). Keep \"BT Devices\" open on iPhone."), ToolTipIcon.Info);
                    break;
                case ManualReconnectOutcome.AlreadyOnline:
                    ShowBalloon(L.T($"当前已有 {result.TargetCount} 台设备在线，无需重连。", $"{result.TargetCount} device(s) already online."), ToolTipIcon.Info);
                    break;
                case ManualReconnectOutcome.AlreadyInProgress:
                    ShowBalloon(L.T("正在唤醒蓝牙连接，请稍候...", "Waking Bluetooth connection, please wait..."), ToolTipIcon.Info);
                    break;
                case ManualReconnectOutcome.BluetoothUnavailable:
                    ShowBalloon(L.T("Windows 蓝牙当前未开启或不可用，请先打开 Windows 蓝牙设置。", "Windows Bluetooth is off or unavailable. Open Windows Bluetooth Settings."), ToolTipIcon.Warning);
                    break;
                case ManualReconnectOutcome.UnhealthyNeedsNodeRestart:
                    ShowBalloon(L.T($"「{result.DeviceDisplayName}」存在 HID 驱动异常，请点击「重启异常 HID 驱动节点（需管理员）」。", $"\"{result.DeviceDisplayName}\" has an HID error. Click \"Restart Unhealthy HID Node (Admin)\"."), ToolTipIcon.Warning);
                    break;
                default:
                    ShowBalloon(L.T("未发现需要唤醒的已配对设备，点击托盘图标可查看配对指引。", "No paired devices need waking. Click the tray icon to view pairing guide."), ToolTipIcon.Info);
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
            ShowBalloon(L.T("当前未检测到需要重启的异常 HID 驱动节点。", "No unhealthy HID driver nodes need restarting."), ToolTipIcon.Info);
            return Task.CompletedTask;
        }
        return RestartUnhealthyHidNodesAsync(targets);
    }

    private async Task RestartUnhealthyHidNodesAsync((PairedDevice Device, DeviceNode Node)[] targets)
    {
        string sep = L.T("、", ", ");
        string deviceNames = string.Join(sep, targets.Select(t => t.Device.DisplayName).Distinct());
        var confirm = MessageBox.Show(
            L.T(
                $"即将仅针对异常的蓝牙 HID 驱动节点（{deviceNames}，共 {targets.Length} 个节点）执行单节点重启（pnputil /restart-device），不会影响其他蓝牙或键鼠设备。\n\n接下来 Windows 会弹出管理员权限（UAC）确认窗口，是否继续？",
                $"This will restart only the unhealthy Bluetooth HID node(s) ({deviceNames}, {targets.Length} node(s)) using pnputil /restart-device without affecting other peripherals.\n\nWindows will prompt for Administrator approval (UAC). Continue?"),
            L.T($"{CompanionPresentationBuilder.LocalizedProductDisplayName} - 重启异常 HID 驱动节点", $"{CompanionPresentationBuilder.LocalizedProductDisplayName} - Restart Unhealthy HID Node"),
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
                Dispatch(() => ShowBalloon(L.T($"重启 HID 驱动节点失败：{ex.Message}", $"Failed to restart HID node: {ex.Message}"), ToolTipIcon.Error));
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
            ShowBalloon(L.T($"设置开机自动启动失败：{ex.Message}", $"Failed to update Launch at Login: {ex.Message}"), ToolTipIcon.Error);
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
            ShowBalloon(L.T($"无法打开 Windows 蓝牙设置：{ex.Message}", $"Unable to open Windows Bluetooth Settings: {ex.Message}"), ToolTipIcon.Error);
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
            ShowBalloon(L.T($"复制诊断报告失败：{ex.Message}", $"Failed to copy diagnostic report: {ex.Message}"), ToolTipIcon.Error);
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
            ShowBalloon(L.T($"无法打开日志文件：{ex.Message}", $"Unable to open log file: {ex.Message}"), ToolTipIcon.Error);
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
            ShowBalloon(L.T($"无法打开日志目录：{ex.Message}", $"Unable to open log folder: {ex.Message}"), ToolTipIcon.Error);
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

