using System.Text;

namespace BTDevicesCompanion.Core;

public enum CompanionVisualSeverity
{
    Online,
    Listening,
    Reviving,
    Warning,
    Error,
    Idle
}

public sealed record CompanionStatusPresentation(
    CompanionVisualSeverity Severity,
    string TrayTooltip,
    string Headline,
    string Subtitle,
    string AdapterSummary,
    bool HasUnhealthyHidNodes,
    bool HasRepairAttentionDevices,
    int RelevantDeviceCount,
    int EligibleDeviceCount);

public sealed record DeviceBadgePresentation(
    string Label,
    CompanionVisualSeverity Severity,
    bool NeedsRepairAttention,
    bool IsUnhealthyHid);

public static class CompanionPresentationBuilder
{
    public const string ProductDisplayName = "BT 外设助手";
    public static string LocalizedProductDisplayName => L.T("BT 外设助手", "BT Devices Helper");
    public const int MaxTrayTooltipLength = 63;

    public static IReadOnlyList<PairedDevice> GetRelevantDevices(
        IReadOnlyList<PairedDevice> devices,
        CompanionConfig config)
    {
        return devices.Where(d =>
                DeviceFingerprintMatcher.HasHidService(d) ||
                DeviceFingerprintMatcher.HasHidCollection(d) ||
                DeviceFingerprintMatcher.HasTrustedFingerprint(d) ||
                DeviceFingerprintMatcher.IsRevivalEnabled(d, config))
            .ToArray();
    }

    public static DeviceRevivalHealth? GetDeviceHealth(CompanionSnapshot snapshot, string address)
    {
        if (snapshot.DeviceHealth is null) return null;
        string normalized = DeviceFingerprintMatcher.NormalizeAddress(address);
        return snapshot.DeviceHealth.TryGetValue(normalized, out var health) ? health : null;
    }

    public static DeviceBadgePresentation GetDeviceBadge(
        PairedDevice device,
        CompanionConfig config,
        DeviceRevivalHealth? health)
    {
        bool enabled = DeviceFingerprintMatcher.IsRevivalEnabled(device, config);
        var status = DeviceFingerprintMatcher.GetStatus(device);
        var unhealthyService = DeviceFingerprintMatcher.GetUnhealthyHidServices(device).FirstOrDefault();

        if (!enabled)
        {
            return status == DeviceStatus.Online
                ? new DeviceBadgePresentation(L.T("在线（已停用保活）", "Online (Keep-Alive Off)"), CompanionVisualSeverity.Idle, false, false)
                : new DeviceBadgePresentation(L.T("已停用保活", "Keep-Alive Off"), CompanionVisualSeverity.Idle, false, false);
        }

        if (status == DeviceStatus.Online)
            return new DeviceBadgePresentation(L.T("已连接在线", "Connected"), CompanionVisualSeverity.Online, false, false);

        if (status == DeviceStatus.Unhealthy)
        {
            string label = unhealthyService?.ProblemCode is uint code
                ? L.T($"HID 驱动异常 (Code {code})", $"HID Error (Code {code})")
                : L.T("HID 驱动异常", "HID Driver Error");
            return new DeviceBadgePresentation(label, CompanionVisualSeverity.Error, false, true);
        }

        if (health?.NeedsRepairAttention == true)
        {
            string label = health.ConsecutiveTimeouts >= 2
                ? L.T($"连续唤醒超时 ({health.ConsecutiveTimeouts} 次) · 建议重配", $"Wake timed out ({health.ConsecutiveTimeouts}x) · Re-pair")
                : L.T($"连续唤醒失败 ({health.ConsecutiveFailures} 次) · 建议重配", $"Wake failed ({health.ConsecutiveFailures}x) · Re-pair");
            return new DeviceBadgePresentation(label, CompanionVisualSeverity.Warning, true, false);
        }

        return new DeviceBadgePresentation(L.T("待自动唤醒", "Ready to Wake"), CompanionVisualSeverity.Listening, false, false);
    }

    public static CompanionStatusPresentation Build(CompanionSnapshot snapshot, CompanionConfig config)
    {
        var adapter = snapshot.AdapterStatus ?? BluetoothAdapterStatus.Unknown;
        var relevant = GetRelevantDevices(snapshot.Devices, config);
        var enabledDevices = snapshot.Devices
            .Where(d => DeviceFingerprintMatcher.IsRevivalEnabled(d, config))
            .ToArray();

        bool hasUnhealthy = enabledDevices.Any(d =>
            DeviceFingerprintMatcher.GetStatus(d) == DeviceStatus.Unhealthy);
        bool hasRepairAttention = enabledDevices.Any(d =>
            DeviceFingerprintMatcher.GetStatus(d) != DeviceStatus.Online &&
            GetDeviceHealth(snapshot, d.Address)?.NeedsRepairAttention == true);

        string adapterSummary = FormatAdapterSummary(adapter);
        string product = LocalizedProductDisplayName;

        CompanionVisualSeverity severity;
        string tooltip;
        string headline;
        string subtitle;

        if (adapter.Availability == BluetoothRadioAvailability.NoAdapter)
        {
            severity = CompanionVisualSeverity.Error;
            tooltip = L.T($"{product} · 未检测到蓝牙适配器", $"{product} · No Bluetooth Adapter");
            headline = L.T("未检测到蓝牙适配器", "No Bluetooth Adapter Detected");
            subtitle = L.T(
                "请插入支持低功耗蓝牙（BLE）的适配器，或检查设备管理器中的蓝牙驱动状态。",
                "Plug in a Bluetooth Low Energy (BLE) adapter or check Bluetooth drivers in Device Manager.");
        }
        else if (adapter.Availability == BluetoothRadioAvailability.UnsupportedLowEnergy)
        {
            severity = CompanionVisualSeverity.Error;
            tooltip = L.T($"{product} · 适配器不支持低功耗蓝牙", $"{product} · BLE Unsupported");
            headline = L.T("当前蓝牙适配器不支持 BLE", "Bluetooth Adapter Does Not Support BLE");
            subtitle = L.T(
                "BT 外设需要蓝牙 4.0 及以上（BLE）适配器，请更换或启用支持 BLE 的蓝牙网卡。",
                "BT Devices requires Bluetooth 4.0+ (BLE). Please enable or use a BLE-capable adapter.");
        }
        else if (adapter.Availability == BluetoothRadioAvailability.RadioOff)
        {
            severity = CompanionVisualSeverity.Error;
            tooltip = L.T($"{product} · Windows 蓝牙已关闭", $"{product} · Windows Bluetooth Off");
            headline = L.T("Windows 蓝牙已关闭", "Windows Bluetooth Is Off");
            subtitle = L.T(
                "请点击「打开 Windows 蓝牙设置」开启蓝牙开关，开启后助手将自动恢复守护。",
                "Click \"Open Windows Bluetooth Settings\" and turn Bluetooth on. Keep-alive will resume automatically.");
        }
        else if (!snapshot.AutoReconnectEnabled)
        {
            severity = CompanionVisualSeverity.Idle;
            tooltip = L.T($"{product} · 自动重连已暂停", $"{product} · Auto-Reconnect Paused");
            headline = L.T("自动重连已暂停", "Auto-Reconnect Paused");
            subtitle = L.T(
                "你可以重新勾选「自动重连」，或随时点击「立即重新连接」手动触发唤醒。",
                "Re-enable \"Auto-Reconnect\" or click \"Reconnect Now\" at any time to wake manually.");
        }
        else if (snapshot.IsReviving)
        {
            severity = CompanionVisualSeverity.Reviving;
            tooltip = L.T($"{product} · 正在唤醒连接...", $"{product} · Waking Connection...");
            headline = L.T("正在唤醒蓝牙键鼠连接...", "Waking Bluetooth HID Connection...");
            subtitle = L.T(
                "正在请求 Windows 重新枚举手机 HID 服务，请保持 iPhone 上的「BT 外设」在前台。",
                "Asking Windows to re-enumerate the phone's HID service. Keep \"BT Devices\" open on your iPhone.");
        }
        else if (snapshot.OnlineDeviceCount > 0)
        {
            severity = CompanionVisualSeverity.Online;
            tooltip = L.T(
                $"{product} · 已连接 {snapshot.OnlineDeviceCount} 台设备",
                $"{product} · {snapshot.OnlineDeviceCount} Connected");
            headline = L.T(
                $"已连接 · {snapshot.OnlineDeviceCount} 台设备在线",
                $"Connected · {snapshot.OnlineDeviceCount} Online");
            subtitle = hasUnhealthy || hasRepairAttention
                ? L.T(
                    "当前已有设备在线，但仍有其他配对设备存在异常，请在下方设备列表查看。",
                    "A device is online, but another paired device has an issue. Check the device list below.")
                : L.T(
                    "蓝牙键鼠连接正常，电脑休眠唤醒或手机重启 App 后将自动重新拉起连接。",
                    "Bluetooth HID is active. Connection will recover automatically after sleep or app relaunch.");
        }
        else if (hasUnhealthy)
        {
            severity = CompanionVisualSeverity.Error;
            tooltip = L.T($"{product} · HID 驱动异常，点击修复", $"{product} · HID Driver Error");
            headline = L.T("HID 驱动异常（Code 10）", "HID Driver Error (Code 10)");
            subtitle = L.T(
                "Windows 蓝牙 HID 驱动节点启动失败。请点击「重启异常 HID 驱动节点（需管理员）」修复，或双端删除旧配对后重配。",
                "Windows failed to start the BLE HID node. Click \"Restart Unhealthy HID Node (Admin)\" or re-pair on both devices.");
        }
        else if (hasRepairAttention)
        {
            severity = CompanionVisualSeverity.Warning;
            tooltip = L.T($"{product} · 连续唤醒超时，建议双端重配", $"{product} · Wake Timed Out, Re-Pair");
            headline = L.T("连续唤醒失败 · 建议双端删除旧配对重配", "Repeated Wake Failures · Re-Pair Both Sides");
            subtitle = L.T(
                "Windows 多次尝试拉起连接均超时，通常是手机或电脑单边删过配对导致密钥冲突。请按下方指引双端删除旧配对后重新配对。",
                "Repeated wakeups timed out, usually due to a stale pairing key on one side. Follow the two-sided unpair guide below.");
        }
        else if (enabledDevices.Length == 0)
        {
            severity = CompanionVisualSeverity.Idle;
            tooltip = L.T($"{product} · 未检测到已配对的 BT 外设", $"{product} · No Paired BT Devices");
            headline = relevant.Count == 0
                ? L.T("未检测到已配对的 BT 外设", "No Paired BT Devices Found")
                : L.T("暂无启用保活的已配对设备", "No Devices Enabled for Keep-Alive");
            subtitle = relevant.Count == 0
                ? L.T(
                    "请先在 iPhone 打开「BT 外设」→「允许新设备配对」，再点「打开 Windows 蓝牙设置」完成首次配对。",
                    "Open \"BT Devices\" on iPhone -> Allow New Host Pairing, then open Windows Bluetooth Settings to pair.")
                : L.T(
                    "已检测到蓝牙设备，但均未开启保活。你可以在下方设备列表中勾选要守护的设备。",
                    "Bluetooth devices were found, but keep-alive is disabled. Check the devices you want to guard below.");
        }
        else if (snapshot.IsBeaconAdvertising)
        {
            severity = CompanionVisualSeverity.Listening;
            tooltip = L.T($"{product} · 快速唤醒就绪", $"{product} · Fast Wake Ready");
            headline = L.T("快速唤醒就绪 · 等待手机重连", "Fast Wake Ready · Waiting for Phone");
            subtitle = L.T(
                "已开启快速唤醒守护。打开 iPhone「BT 外设」即可自动回连，也可在手机端点击「搜索并唤醒 Windows（保活信标）」。",
                "Reverse-BLE wakeup beacon is active. Open \"BT Devices\" on iPhone to auto-reconnect, or tap Wake Windows on phone.");
        }
        else if (adapter.IsBluetoothReady && !adapter.IsPeripheralRoleSupported)
        {
            severity = CompanionVisualSeverity.Listening;
            tooltip = L.T($"{product} · 等待手机重连（前向模式）", $"{product} · Waiting (Forward Mode)");
            headline = L.T("监听中 · 等待手机重连（仅前向监听）", "Listening · Waiting (Forward-Only Mode)");
            subtitle = L.T(
                "当前蓝牙适配器不支持反向快速唤醒，已自动切换为前向监听模式；如重连较慢，可点击「立即重新连接」。",
                "This adapter doesn't support BLE peripheral role; running in forward-scan mode. Click \"Reconnect Now\" if slow.");
        }
        else
        {
            severity = CompanionVisualSeverity.Listening;
            tooltip = L.T($"{product} · 监听中，等待手机重连", $"{product} · Listening for Phone");
            headline = L.T("监听中 · 等待手机重连", "Listening · Waiting for Phone");
            subtitle = L.T(
                "打开 iPhone「BT 外设」即可自动尝试恢复连接；如需立即拉起，请点击「立即重新连接」。",
                "Open \"BT Devices\" on iPhone to reconnect automatically, or click \"Reconnect Now\" to wake immediately.");
        }

        return new CompanionStatusPresentation(
            severity,
            TruncateTooltip(tooltip),
            headline,
            subtitle,
            adapterSummary,
            hasUnhealthy,
            hasRepairAttention,
            relevant.Count,
            enabledDevices.Length);
    }

    public static string FormatAdapterSummary(BluetoothAdapterStatus adapter)
    {
        string name = string.IsNullOrWhiteSpace(adapter.AdapterName)
            ? L.T("默认蓝牙适配器", "Default Bluetooth Adapter")
            : adapter.AdapterName;
        return adapter.Availability switch
        {
            BluetoothRadioAvailability.NoAdapter => L.T("蓝牙适配器：未检测到可用蓝牙硬件", "Bluetooth Adapter: No hardware detected"),
            BluetoothRadioAvailability.UnsupportedLowEnergy => L.T($"蓝牙适配器：{name}（不支持 BLE）", $"Bluetooth Adapter: {name} (No BLE)"),
            BluetoothRadioAvailability.RadioOff => L.T($"蓝牙适配器：{name}（蓝牙开关已关闭）", $"Bluetooth Adapter: {name} (Radio Off)"),
            BluetoothRadioAvailability.Available when adapter.IsPeripheralRoleSupported =>
                L.T($"蓝牙适配器：{name} · 已开启 · 支持快速唤醒", $"Bluetooth Adapter: {name} · On · Fast Wake Supported"),
            BluetoothRadioAvailability.Available =>
                L.T($"蓝牙适配器：{name} · 已开启 · 仅前向监听", $"Bluetooth Adapter: {name} · On · Forward-Only"),
            _ => L.T("蓝牙适配器：正在检测状态...", "Bluetooth Adapter: Detecting...")
        };
    }

    public static string TruncateTooltip(string text)
    {
        if (string.IsNullOrEmpty(text)) return LocalizedProductDisplayName;
        return text.Length <= MaxTrayTooltipLength
            ? text
            : text[..(MaxTrayTooltipLength - 1)] + "…";
    }
}

public static class DiagnosticReportBuilder
{
    public static string Build(
        CompanionSnapshot snapshot,
        CompanionConfig config,
        string appVersion,
        string osDescription,
        IReadOnlyList<string>? recentLogLines = null)
    {
        var adapter = snapshot.AdapterStatus ?? BluetoothAdapterStatus.Unknown;
        var presentation = CompanionPresentationBuilder.Build(snapshot, config);
        var sb = new StringBuilder();

        sb.AppendLine("=== BT 外设助手 (BT Devices Companion) 诊断报告 ===");
        sb.AppendLine($"生成时间: {DateTimeOffset.Now:yyyy-MM-dd HH:mm:ss zzz}");
        sb.AppendLine($"应用版本: {appVersion}");
        sb.AppendLine($"系统环境: {osDescription}");
        sb.AppendLine($"整体状态: {presentation.Headline}");
        sb.AppendLine($"蓝牙适配: {adapter.Availability} | 名称={adapter.AdapterName ?? "unknown"} | 地址={adapter.BluetoothAddress ?? "unknown"} | BLE={adapter.IsLowEnergySupported} | PeripheralRole={adapter.IsPeripheralRoleSupported}");
        if (!string.IsNullOrWhiteSpace(adapter.Detail))
            sb.AppendLine($"适配详情: {adapter.Detail}");
        sb.AppendLine($"运行配置: AutoReconnect={config.AutoReconnectEnabled} | ActiveScan={config.UseActiveScanning} | BeaconAdvertising={snapshot.IsBeaconAdvertising} | IsReviving={snapshot.IsReviving} | OnboardingCompleted={config.OnboardingCompleted}");
        sb.AppendLine($"设备覆盖: Pinned=[{string.Join(", ", config.PinnedDeviceAddresses)}] | Disabled=[{string.Join(", ", config.DisabledDeviceAddresses)}]");
        sb.AppendLine();
        sb.AppendLine($"已配对 BLE 设备 ({snapshot.Devices.Count}):");
        if (snapshot.Devices.Count == 0)
        {
            sb.AppendLine("  (无)");
        }
        else
        {
            foreach (var device in snapshot.Devices)
            {
                bool enabled = DeviceFingerprintMatcher.IsRevivalEnabled(device, config);
                var status = DeviceFingerprintMatcher.GetStatus(device);
                var health = CompanionPresentationBuilder.GetDeviceHealth(snapshot, device.Address);
                string healthText = health is null
                    ? "timeouts=0 failures=0"
                    : $"timeouts={health.ConsecutiveTimeouts} failures={health.ConsecutiveFailures} repairAttention={health.NeedsRepairAttention}";
                sb.AppendLine($"  - {device.DisplayName} [{device.Address}] status={status} enabled={enabled} {healthText}");
                sb.AppendLine($"    DeviceId: {device.DeviceId}");
                foreach (var node in device.Nodes)
                    sb.AppendLine($"      node present={node.IsPresent} problem={node.ProblemCode?.ToString() ?? "unknown"} id={node.InstanceId}");
            }
        }

        if (recentLogLines is { Count: > 0 })
        {
            sb.AppendLine();
            sb.AppendLine($"最近日志 ({recentLogLines.Count} 行):");
            foreach (string line in recentLogLines)
                sb.AppendLine($"  {line}");
        }

        return sb.ToString();
    }
}
