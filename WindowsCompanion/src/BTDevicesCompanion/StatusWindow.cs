using BTDevicesCompanion.Core;

namespace BTDevicesCompanion;

internal sealed class StatusWindow : Form
{
    private readonly Func<Task<ManualReconnectResult>> onManualReconnect;
    private readonly Action onOpenBluetoothSettings;
    private readonly Func<Task> onRestartUnhealthyHidNodes;
    private readonly Func<string, Task> onToggleDevice;
    private readonly Func<bool, Task> onSetAutoReconnect;
    private readonly Func<bool, Task> onSetOnboardingCompleted;
    private readonly Func<string, Task> onSetLanguage;
    private readonly Action<bool> onSetStartupEnabled;
    private readonly Action onCopyDiagnosticReport;
    private readonly Action onOpenLogFile;
    private readonly Action onOpenDataFolder;
    private readonly Action onRequestExit;

    private readonly Panel scrollHost;
    private readonly TableLayoutPanel contentStack;
    private readonly Panel warningCard;
    private readonly Label warningLabel;
    private readonly Button dismissWarningBtn;

    private readonly Panel heroCard;
    private readonly Panel heroAccentBar;
    private readonly Label heroHeadline;
    private readonly Label heroSubtitle;
    private readonly Label adapterSummaryLabel;
    private readonly Button reconnectButton;
    private readonly Button btSettingsButton;
    private readonly Button restartHidButton;
    private readonly Label feedbackLabel;

    private readonly Panel repairCard;
    private readonly Label repairTitle;
    private readonly Label repairBody;
    private readonly LinkLabel toggleRepairGuideLink;

    private readonly Panel devicesCard;
    private readonly Label devicesHeader;
    private readonly FlowLayoutPanel devicesListPanel;

    private readonly Panel guideCard;
    private readonly Label guideTitle;
    private readonly Label guideBody;
    private readonly CheckBox skipAutoShowCheckBox;

    private readonly CheckBox autoReconnectCheckBox;
    private readonly CheckBox startupCheckBox;
    private readonly Label startupHintLabel;
    private readonly Label languageLabel;
    private readonly ComboBox languageComboBox;
    private readonly Button copyDiagBtn;
    private readonly Button logBtn;
    private readonly Button folderBtn;
    private readonly Button exitBtn;

    private readonly System.Windows.Forms.Timer feedbackClearTimer = new() { Interval = 5000 };
    private readonly Font boldDeviceFont = new("Microsoft YaHei UI", 9.2F, FontStyle.Bold);
    private readonly Font captionFont = new("Microsoft YaHei UI", 8.2F, FontStyle.Regular);
    private readonly Font badgeFont = new("Microsoft YaHei UI", 8.2F, FontStyle.Bold);
    private bool suppressControlEvents;
    private bool userExpandedRepairGuide;
    private bool allowClose;
    private string? lastDevicesSignature;
    private AppLanguageMode? lastRenderedPreference;
    private bool? lastRenderedEnglish;
    private CompanionSnapshot? lastSnapshot;
    private CompanionConfig? lastConfig;

    private static readonly Color PageBg = Color.FromArgb(244, 246, 250);
    private static readonly Color CardBg = Color.White;
    private static readonly Color CardBorder = Color.FromArgb(223, 229, 238);
    private static readonly Color PrimaryText = Color.FromArgb(23, 33, 47);
    private static readonly Color SecondaryText = Color.FromArgb(88, 102, 122);
    private static readonly Color PrimaryBlue = Color.FromArgb(26, 115, 232);
    private static readonly Color DangerRed = Color.FromArgb(217, 45, 52);

    public StatusWindow(
        Icon? appIcon,
        string? initialWarning,
        Func<Task<ManualReconnectResult>> onManualReconnect,
        Action onOpenBluetoothSettings,
        Func<Task> onRestartUnhealthyHidNodes,
        Func<string, Task> onToggleDevice,
        Func<bool, Task> onSetAutoReconnect,
        Func<bool, Task> onSetOnboardingCompleted,
        Func<string, Task> onSetLanguage,
        Action<bool> onSetStartupEnabled,
        Action onCopyDiagnosticReport,
        Action onOpenLogFile,
        Action onOpenDataFolder,
        Action onRequestExit)
    {
        this.onManualReconnect = onManualReconnect;
        this.onOpenBluetoothSettings = onOpenBluetoothSettings;
        this.onRestartUnhealthyHidNodes = onRestartUnhealthyHidNodes;
        this.onToggleDevice = onToggleDevice;
        this.onSetAutoReconnect = onSetAutoReconnect;
        this.onSetOnboardingCompleted = onSetOnboardingCompleted;
        this.onSetLanguage = onSetLanguage;
        this.onSetStartupEnabled = onSetStartupEnabled;
        this.onCopyDiagnosticReport = onCopyDiagnosticReport;
        this.onOpenLogFile = onOpenLogFile;
        this.onOpenDataFolder = onOpenDataFolder;
        this.onRequestExit = onRequestExit;

        Text = L.T("BT 外设助手 (BT Devices Helper)", "BT Devices Helper");
        Icon = appIcon;
        AutoScaleMode = AutoScaleMode.Dpi;
        Font = new Font("Microsoft YaHei UI", 9F, FontStyle.Regular);
        BackColor = PageBg;
        ForeColor = PrimaryText;
        StartPosition = FormStartPosition.CenterScreen;
        MinimumSize = new Size(560, 560);
        Size = new Size(620, 720);
        MaximizeBox = false;

        // Bottom fixed control & utility footer
        var footer = new Panel
        {
            Dock = DockStyle.Bottom,
            BackColor = CardBg,
            Padding = new Padding(16, 10, 16, 12),
            AutoSize = true
        };
        footer.Paint += (_, e) =>
        {
            using var pen = new Pen(CardBorder);
            e.Graphics.DrawLine(pen, 0, 0, footer.Width, 0);
        };

        var footerLayout = new TableLayoutPanel
        {
            Dock = DockStyle.Fill,
            ColumnCount = 1,
            RowCount = 2,
            AutoSize = true
        };

        var togglesRow = new FlowLayoutPanel
        {
            Dock = DockStyle.Fill,
            AutoSize = true,
            WrapContents = true,
            Margin = new Padding(0, 0, 0, 6)
        };
        autoReconnectCheckBox = new CheckBox
        {
            Text = "自动重连",
            AutoSize = true,
            Margin = new Padding(0, 3, 18, 3)
        };
        autoReconnectCheckBox.CheckedChanged += (_, _) =>
        {
            if (suppressControlEvents) return;
            _ = this.onSetAutoReconnect(autoReconnectCheckBox.Checked);
        };

        startupCheckBox = new CheckBox
        {
            Text = "开机自动启动",
            AutoSize = true,
            Margin = new Padding(0, 3, 10, 3)
        };
        startupCheckBox.CheckedChanged += (_, _) =>
        {
            if (suppressControlEvents) return;
            this.onSetStartupEnabled(startupCheckBox.Checked);
            RefreshStartupCheckBox();
        };

        startupHintLabel = new Label
        {
            AutoSize = true,
            ForeColor = Color.FromArgb(180, 83, 9),
            Font = new Font("Microsoft YaHei UI", 8.2F),
            Margin = new Padding(0, 5, 0, 3),
            Visible = false
        };
        languageLabel = new Label
        {
            Text = L.T("语言:", "Language:"),
            AutoSize = true,
            ForeColor = SecondaryText,
            Margin = new Padding(10, 5, 4, 3)
        };
        languageComboBox = new ComboBox
        {
            DropDownStyle = ComboBoxStyle.DropDownList,
            Width = 118,
            Margin = new Padding(0, 1, 0, 2)
        };
        languageComboBox.SelectedIndexChanged += (_, _) =>
        {
            if (suppressControlEvents) return;
            string code = languageComboBox.SelectedIndex switch
            {
                1 => "zh-Hans",
                2 => "en",
                _ => "system"
            };
            _ = this.onSetLanguage(code);
        };
        togglesRow.Controls.Add(autoReconnectCheckBox);
        togglesRow.Controls.Add(startupCheckBox);
        togglesRow.Controls.Add(languageLabel);
        togglesRow.Controls.Add(languageComboBox);
        togglesRow.Controls.Add(startupHintLabel);

        var actionsBar = new TableLayoutPanel
        {
            Dock = DockStyle.Fill,
            ColumnCount = 2,
            RowCount = 1,
            AutoSize = true,
            Margin = Padding.Empty
        };
        actionsBar.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100F));
        actionsBar.ColumnStyles.Add(new ColumnStyle(SizeType.AutoSize));

        var toolsFlow = new FlowLayoutPanel
        {
            Dock = DockStyle.Fill,
            AutoSize = true,
            WrapContents = true,
            Margin = Padding.Empty
        };
        copyDiagBtn = CreateSubtleButton(L.T("复制诊断报告", "Copy Report"));
        copyDiagBtn.Click += (_, _) =>
        {
            this.onCopyDiagnosticReport();
            ShowFeedback(
                L.T("诊断报告已复制到剪贴板，可直接粘贴到 Issue 或发给开发者排查。", "Diagnostic report copied to clipboard."),
                isError: false);
        };
        logBtn = CreateSubtleButton(L.T("查看日志", "View Log"));
        logBtn.Click += (_, _) => this.onOpenLogFile();
        folderBtn = CreateSubtleButton(L.T("打开日志目录", "Log Folder"));
        folderBtn.Click += (_, _) => this.onOpenDataFolder();

        var versionLink = new LinkLabel
        {
            Text = $"v{AppPathsAndStartup.GetAppVersion()} · GitHub",
            AutoSize = true,
            LinkColor = SecondaryText,
            ActiveLinkColor = PrimaryBlue,
            LinkBehavior = LinkBehavior.HoverUnderline,
            Font = new Font("Microsoft YaHei UI", 8.5F),
            Margin = new Padding(8, 7, 4, 0)
        };
        versionLink.LinkClicked += (_, _) =>
        {
            try { AppPathsAndStartup.OpenUrl(AppPathsAndStartup.RepositoryUrl); }
            catch { }
        };

        toolsFlow.Controls.Add(copyDiagBtn);
        toolsFlow.Controls.Add(logBtn);
        toolsFlow.Controls.Add(folderBtn);
        toolsFlow.Controls.Add(versionLink);

        exitBtn = CreateSubtleButton(L.T("退出程序", "Exit"));
        exitBtn.ForeColor = DangerRed;
        exitBtn.Margin = new Padding(8, 0, 0, 0);
        exitBtn.Click += (_, _) => this.onRequestExit();

        actionsBar.Controls.Add(toolsFlow, 0, 0);
        actionsBar.Controls.Add(exitBtn, 1, 0);

        footerLayout.Controls.Add(togglesRow, 0, 0);
        footerLayout.Controls.Add(actionsBar, 0, 1);
        footer.Controls.Add(footerLayout);

        // Scrollable card stack
        scrollHost = new Panel
        {
            Dock = DockStyle.Fill,
            AutoScroll = true,
            Padding = new Padding(16, 14, 16, 14),
            BackColor = PageBg
        };

        contentStack = new TableLayoutPanel
        {
            Dock = DockStyle.Top,
            ColumnCount = 1,
            AutoSize = true,
            AutoSizeMode = AutoSizeMode.GrowAndShrink,
            Margin = Padding.Empty,
            Padding = Padding.Empty
        };
        contentStack.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100F));

        // 0. Optional config warning banner
        warningCard = CreateCardPanel(Color.FromArgb(255, 247, 237), Color.FromArgb(251, 146, 60));
        warningCard.Visible = !string.IsNullOrWhiteSpace(initialWarning);
        var warningLayout = new TableLayoutPanel { Dock = DockStyle.Fill, ColumnCount = 2, AutoSize = true };
        warningLayout.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100F));
        warningLayout.ColumnStyles.Add(new ColumnStyle(SizeType.AutoSize));
        warningLabel = new Label
        {
            Text = initialWarning ?? string.Empty,
            AutoSize = true,
            ForeColor = Color.FromArgb(154, 52, 18),
            Margin = new Padding(0, 2, 8, 2)
        };
        dismissWarningBtn = CreateSubtleButton(L.T("知道了", "Got It"));
        dismissWarningBtn.Click += (_, _) => warningCard.Visible = false;
        warningLayout.Controls.Add(warningLabel, 0, 0);
        warningLayout.Controls.Add(dismissWarningBtn, 1, 0);
        warningCard.Controls.Add(warningLayout);

        // 1. Hero status card
        heroCard = CreateCardPanel(CardBg, CardBorder);
        heroCard.Padding = new Padding(0);
        var heroOuter = new TableLayoutPanel
        {
            Dock = DockStyle.Fill,
            ColumnCount = 2,
            AutoSize = true,
            Margin = Padding.Empty,
            Padding = Padding.Empty
        };
        heroOuter.ColumnStyles.Add(new ColumnStyle(SizeType.Absolute, 6F));
        heroOuter.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100F));

        heroAccentBar = new Panel { Dock = DockStyle.Fill, BackColor = PrimaryBlue, Margin = Padding.Empty };
        var heroBody = new TableLayoutPanel
        {
            Dock = DockStyle.Fill,
            ColumnCount = 1,
            AutoSize = true,
            Padding = new Padding(14, 12, 14, 12),
            Margin = Padding.Empty
        };
        heroBody.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100F));

        heroHeadline = new Label
        {
            Text = "正在初始化...",
            Font = new Font("Microsoft YaHei UI", 12F, FontStyle.Bold),
            ForeColor = PrimaryText,
            AutoSize = true,
            Margin = new Padding(0, 0, 0, 4)
        };
        heroSubtitle = new Label
        {
            Text = string.Empty,
            ForeColor = SecondaryText,
            AutoSize = true,
            Margin = new Padding(0, 0, 0, 8)
        };
        adapterSummaryLabel = new Label
        {
            Text = "蓝牙适配器：正在检测状态...",
            Font = new Font("Microsoft YaHei UI", 8.5F),
            ForeColor = Color.FromArgb(51, 65, 85),
            BackColor = Color.FromArgb(241, 245, 249),
            Padding = new Padding(8, 4, 8, 4),
            AutoSize = true,
            Margin = new Padding(0, 0, 0, 10)
        };

        var primaryButtons = new FlowLayoutPanel
        {
            Dock = DockStyle.Fill,
            AutoSize = true,
            WrapContents = true,
            Margin = new Padding(0, 0, 0, 4)
        };
        reconnectButton = CreatePrimaryButton("立即重新连接", PrimaryBlue);
        reconnectButton.Click += async (_, _) => await HandleManualReconnectClickAsync();

        btSettingsButton = CreateSecondaryButton("打开 Windows 蓝牙设置");
        btSettingsButton.Click += (_, _) => this.onOpenBluetoothSettings();

        restartHidButton = CreatePrimaryButton("重启异常 HID 驱动节点（需管理员）", DangerRed);
        restartHidButton.Visible = false;
        restartHidButton.Click += async (_, _) =>
        {
            restartHidButton.Enabled = false;
            try { await this.onRestartUnhealthyHidNodes(); }
            finally { if (!IsDisposed) restartHidButton.Enabled = true; }
        };

        primaryButtons.Controls.Add(reconnectButton);
        primaryButtons.Controls.Add(btSettingsButton);
        primaryButtons.Controls.Add(restartHidButton);

        feedbackLabel = new Label
        {
            AutoSize = true,
            Font = new Font("Microsoft YaHei UI", 8.5F, FontStyle.Bold),
            ForeColor = PrimaryBlue,
            Margin = new Padding(0, 4, 0, 0),
            Visible = false
        };
        feedbackClearTimer.Tick += (_, _) =>
        {
            feedbackClearTimer.Stop();
            feedbackLabel.Visible = false;
        };

        toggleRepairGuideLink = new LinkLabel
        {
            Text = "断连连不上？查看双端删除旧配对重配指引 ▾",
            AutoSize = true,
            LinkColor = Color.FromArgb(180, 83, 9),
            ActiveLinkColor = Color.FromArgb(154, 52, 18),
            LinkBehavior = LinkBehavior.HoverUnderline,
            Font = new Font("Microsoft YaHei UI", 8.5F),
            Margin = new Padding(0, 6, 0, 0)
        };
        toggleRepairGuideLink.LinkClicked += (_, _) =>
        {
            userExpandedRepairGuide = !userExpandedRepairGuide;
            UpdateRepairCardVisibility();
        };

        heroBody.Controls.Add(heroHeadline, 0, 0);
        heroBody.Controls.Add(heroSubtitle, 0, 1);
        heroBody.Controls.Add(adapterSummaryLabel, 0, 2);
        heroBody.Controls.Add(primaryButtons, 0, 3);
        heroBody.Controls.Add(feedbackLabel, 0, 4);
        heroBody.Controls.Add(toggleRepairGuideLink, 0, 5);

        heroOuter.Controls.Add(heroAccentBar, 0, 0);
        heroOuter.Controls.Add(heroBody, 1, 0);
        heroCard.Controls.Add(heroOuter);

        // 2. Two-sided unpair & recovery card (auto-shown on NeedsRepairAttention / Unhealthy)
        repairCard = CreateCardPanel(Color.FromArgb(255, 248, 235), Color.FromArgb(245, 158, 11));
        repairCard.Visible = false;
        var repairLayout = new TableLayoutPanel
        {
            Dock = DockStyle.Fill,
            ColumnCount = 1,
            AutoSize = true,
            Margin = Padding.Empty
        };
        repairLayout.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100F));
        repairTitle = new Label
        {
            Text = "断开连不上？请按顺序「双端删除旧配对」再重配",
            Font = new Font("Microsoft YaHei UI", 9.8F, FontStyle.Bold),
            ForeColor = Color.FromArgb(154, 52, 18),
            AutoSize = true,
            Margin = new Padding(0, 0, 0, 6)
        };
        repairBody = new Label
        {
            Text =
                "1. 点击上方「打开 Windows 蓝牙设置」，找到旧的 BT Devices / iPhone 设备并点击「删除设备」；\r\n" +
                "2. 同时在 iPhone 系统「设置 → 蓝牙」找到本电脑，点右侧 ⓘ →「忽略此设备」（单边删除会导致 Windows 认证失败无法恢复）；\r\n" +
                "3. 回到 iPhone「BT 外设」点击「允许新设备配对」（或排错页「删完旧配对？开启新设备配对广播（60 秒）」），再在 Windows 蓝牙中重新添加即可。",
            ForeColor = Color.FromArgb(124, 45, 18),
            AutoSize = true,
            Margin = Padding.Empty
        };
        repairLayout.Controls.Add(repairTitle, 0, 0);
        repairLayout.Controls.Add(repairBody, 0, 1);
        repairCard.Controls.Add(repairLayout);

        // 3. Paired devices card
        devicesCard = CreateCardPanel(CardBg, CardBorder);
        var devicesLayout = new TableLayoutPanel
        {
            Dock = DockStyle.Fill,
            ColumnCount = 1,
            AutoSize = true,
            Margin = Padding.Empty
        };
        devicesLayout.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100F));
        devicesHeader = new Label
        {
            Text = L.T("已配对设备（勾选即开启自动唤醒守护）", "Paired Devices (check to enable auto-reconnect guard)"),
            Font = new Font("Microsoft YaHei UI", 9.8F, FontStyle.Bold),
            ForeColor = PrimaryText,
            AutoSize = true,
            Margin = new Padding(0, 0, 0, 8)
        };
        devicesListPanel = new FlowLayoutPanel
        {
            Dock = DockStyle.Fill,
            FlowDirection = FlowDirection.TopDown,
            WrapContents = false,
            AutoSize = true,
            Margin = Padding.Empty,
            Padding = Padding.Empty
        };
        devicesLayout.Controls.Add(devicesHeader, 0, 0);
        devicesLayout.Controls.Add(devicesListPanel, 0, 1);
        devicesCard.Controls.Add(devicesLayout);

        // 4. First-run 3-step onboarding card
        guideCard = CreateCardPanel(CardBg, CardBorder);
        var guideLayout = new TableLayoutPanel
        {
            Dock = DockStyle.Fill,
            ColumnCount = 1,
            AutoSize = true,
            Margin = Padding.Empty
        };
        guideLayout.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100F));
        guideTitle = new Label
        {
            Text = L.T("首次配对与使用引导（与 iPhone「BT 外设」配套）", "First-Time Pairing Guide (with iPhone \"BT Devices\")"),
            Font = new Font("Microsoft YaHei UI", 9.8F, FontStyle.Bold),
            ForeColor = PrimaryText,
            AutoSize = true,
            Margin = new Padding(0, 0, 0, 6)
        };
        guideBody = new Label
        {
            Text =
                "1. 在 iPhone 打开「BT 外设」→ 顶栏点「连接设备」，查看本机蓝牙名（默认 BT Devices）并点「允许新设备配对」（60 秒广播）；\r\n" +
                "2. 点击上方「打开 Windows 蓝牙设置」→「添加设备」→「蓝牙」，搜索并完成配对；\r\n" +
                "3. 配对完成后可关闭此窗口，助手将常驻右下角系统托盘自动唤醒重连（建议将托盘图标拖动固定到任务栏；手机端也可点「搜索并唤醒 Windows（保活信标）」主动拉起）。",
            ForeColor = SecondaryText,
            AutoSize = true,
            Margin = new Padding(0, 0, 0, 8)
        };
        skipAutoShowCheckBox = new CheckBox
        {
            Text = "下次启动时不再自动弹出此窗口（可在系统托盘随时点开）",
            AutoSize = true,
            ForeColor = SecondaryText,
            Margin = Padding.Empty
        };
        skipAutoShowCheckBox.CheckedChanged += (_, _) =>
        {
            if (suppressControlEvents) return;
            _ = this.onSetOnboardingCompleted(skipAutoShowCheckBox.Checked);
        };
        guideLayout.Controls.Add(guideTitle, 0, 0);
        guideLayout.Controls.Add(guideBody, 0, 1);
        guideLayout.Controls.Add(skipAutoShowCheckBox, 0, 2);
        guideCard.Controls.Add(guideLayout);

        contentStack.Controls.Add(warningCard, 0, 0);
        contentStack.Controls.Add(heroCard, 0, 1);
        contentStack.Controls.Add(repairCard, 0, 2);
        contentStack.Controls.Add(devicesCard, 0, 3);
        contentStack.Controls.Add(guideCard, 0, 4);

        scrollHost.Controls.Add(contentStack);
        Controls.Add(scrollHost);
        Controls.Add(footer);

        Resize += (_, _) => UpdateWrapWidths();
        Shown += (_, _) => UpdateWrapWidths();
        ApplyLocalizedChrome();
    }

    public void ApplyLocalizedChrome()
    {
        Text = L.T("BT 外设助手 (BT Devices Helper)", "BT Devices Helper");
        autoReconnectCheckBox.Text = L.T("自动重连", "Auto-Reconnect");
        startupCheckBox.Text = L.T("开机自动启动", "Launch at Login");
        languageLabel.Text = L.T("语言:", "Language:");
        copyDiagBtn.Text = L.T("复制诊断报告", "Copy Report");
        logBtn.Text = L.T("查看日志", "View Log");
        folderBtn.Text = L.T("打开日志目录", "Log Folder");
        exitBtn.Text = L.T("退出程序", "Exit");
        dismissWarningBtn.Text = L.T("知道了", "Got It");
        reconnectButton.Text = L.T("立即重新连接", "Reconnect Now");
        btSettingsButton.Text = L.T("打开 Windows 蓝牙设置", "Open Windows Bluetooth Settings");
        restartHidButton.Text = L.T("重启异常 HID 驱动节点（需管理员）", "Restart Unhealthy HID Node (Admin)");
        repairTitle.Text = L.T(
            "断开连不上？请按顺序「双端删除旧配对」再重配",
            "Won't Reconnect? Unpair Both Sides & Pair Again");
        repairBody.Text = L.T(
            "1. 点击上方「打开 Windows 蓝牙设置」，找到旧的 BT Devices / iPhone 设备并点击「删除设备」；\r\n" +
            "2. 同时在 iPhone 系统「设置 → 蓝牙」找到本电脑，点右侧 ⓘ →「忽略此设备」（单边删除会导致 Windows 认证失败无法恢复）；\r\n" +
            "3. 回到 iPhone「BT 外设」点击「允许新设备配对」（或排错页「删完旧配对？开启新设备配对广播（60 秒）」），再在 Windows 蓝牙中重新添加即可。",
            "1. Click \"Open Windows Bluetooth Settings\" above, find the old BT Devices / iPhone entry, and choose Remove Device.\r\n" +
            "2. On your iPhone, open Settings -> Bluetooth, tap (i) next to this PC, and choose Forget This Device (removing on only one side causes key mismatch).\r\n" +
            "3. Return to \"BT Devices\" on iPhone, tap Allow New Host Pairing (60s), then add it again in Windows Bluetooth Settings.");
        devicesHeader.Text = L.T("已配对设备（勾选即开启自动唤醒守护）", "Paired Devices (check to enable auto-reconnect guard)");
        guideTitle.Text = L.T("首次配对与使用引导（与 iPhone「BT 外设」配套）", "First-Time Pairing Guide (with iPhone \"BT Devices\")");
        guideBody.Text = L.T(
            "1. 在 iPhone 打开「BT 外设」→ 顶栏点「连接设备」，查看本机蓝牙名（默认 BT Devices）并点「允许新设备配对」（60 秒广播）；\r\n" +
            "2. 点击上方「打开 Windows 蓝牙设置」→「添加设备」→「蓝牙」，搜索并完成配对；\r\n" +
            "3. 配对完成后可关闭此窗口，助手将常驻右下角系统托盘自动唤醒重连（建议将托盘图标拖动固定到任务栏；手机端也可点「搜索并唤醒 Windows（保活信标）」主动拉起）。",
            "1. Open \"BT Devices\" on iPhone -> tap Connect at the top bar -> tap Allow New Host Pairing (60s broadcast, default name BT Devices).\r\n" +
            "2. Click \"Open Windows Bluetooth Settings\" above -> Add Device -> Bluetooth, then pair with your iPhone.\r\n" +
            "3. Once paired, you can close this window — the helper stays in the system tray to auto-wake your BLE HID link.");
        skipAutoShowCheckBox.Text = L.T(
            "下次启动时不再自动弹出此窗口（可在系统托盘随时点开）",
            "Don't auto-open this window on next launch (accessible from system tray)");

        bool prev = suppressControlEvents;
        suppressControlEvents = true;
        try
        {
            string followLabel = L.T("跟随系统", "Follow System");
            languageComboBox.Items.Clear();
            languageComboBox.Items.Add(followLabel);
            languageComboBox.Items.Add("简体中文");
            languageComboBox.Items.Add("English");
            languageComboBox.SelectedIndex = AppLocalization.CurrentPreference switch
            {
                AppLanguageMode.ZhHans => 1,
                AppLanguageMode.En => 2,
                _ => 0
            };
        }
        finally
        {
            suppressControlEvents = prev;
        }

        lastDevicesSignature = null;
        UpdateRepairCardVisibility();
        RefreshStartupCheckBox();
    }

    public void PrepareForApplicationExit() => allowClose = true;

    public void ShowAndBringToFront(bool expandRepairGuide = false)
    {
        if (expandRepairGuide)
        {
            userExpandedRepairGuide = true;
            UpdateRepairCardVisibility();
        }
        RefreshStartupCheckBox();
        if (!Visible) Show();
        if (WindowState == FormWindowState.Minimized)
            WindowState = FormWindowState.Normal;
        Activate();
        BringToFront();
        UpdateWrapWidths();
    }

    public void ApplyState(CompanionSnapshot snapshot, CompanionConfig config)
    {
        lastSnapshot = snapshot;
        lastConfig = config;
        if (lastRenderedPreference != AppLocalization.CurrentPreference || lastRenderedEnglish != AppLocalization.IsEnglish)
        {
            lastRenderedPreference = AppLocalization.CurrentPreference;
            lastRenderedEnglish = AppLocalization.IsEnglish;
            ApplyLocalizedChrome();
        }

        var presentation = CompanionPresentationBuilder.Build(snapshot, config);
        Color accent = TrayIconRenderer.GetStatusColor(presentation.Severity);

        heroAccentBar.BackColor = accent;
        heroHeadline.Text = presentation.Headline;
        heroSubtitle.Text = presentation.Subtitle;
        adapterSummaryLabel.Text = presentation.AdapterSummary;
        restartHidButton.Visible = presentation.HasUnhealthyHidNodes;
        reconnectButton.Enabled = !snapshot.IsReviving;

        UpdateRepairCardVisibility();

        suppressControlEvents = true;
        try
        {
            autoReconnectCheckBox.Checked = snapshot.AutoReconnectEnabled;
            skipAutoShowCheckBox.Checked = config.OnboardingCompleted;
            RefreshStartupCheckBox();
        }
        finally
        {
            suppressControlEvents = false;
        }

        RenderDevices(snapshot, config);
        UpdateWrapWidths();
    }

    public void ShowFeedback(string message, bool isError)
    {
        feedbackLabel.Text = message;
        feedbackLabel.ForeColor = isError ? DangerRed : Color.FromArgb(22, 120, 62);
        feedbackLabel.Visible = true;
        feedbackClearTimer.Stop();
        feedbackClearTimer.Start();
    }

    private async Task HandleManualReconnectClickAsync()
    {
        reconnectButton.Enabled = false;
        try
        {
            var result = await onManualReconnect();
            switch (result.Outcome)
            {
                case ManualReconnectOutcome.Triggered:
                    ShowFeedback(L.T(
                        $"已开始唤醒 {result.TargetCount} 台设备，请保持 iPhone「BT 外设」在前台。",
                        $"Waking {result.TargetCount} device(s). Keep \"BT Devices\" open on iPhone."), isError: false);
                    break;
                case ManualReconnectOutcome.AlreadyOnline:
                    ShowFeedback(L.T(
                        $"已有 {result.TargetCount} 台设备处于在线状态，无需重新连接。",
                        $"{result.TargetCount} device(s) already online — no reconnect needed."), isError: false);
                    break;
                case ManualReconnectOutcome.AlreadyInProgress:
                    ShowFeedback(L.T("正在执行唤醒流程，请稍候...", "Wakeup already in progress, please wait..."), isError: false);
                    break;
                case ManualReconnectOutcome.BluetoothUnavailable:
                    ShowFeedback(L.T(
                        "Windows 蓝牙当前不可用，请先点击「打开 Windows 蓝牙设置」开启蓝牙。",
                        "Windows Bluetooth is unavailable. Open Windows Bluetooth Settings to enable it."), isError: true);
                    break;
                case ManualReconnectOutcome.UnhealthyNeedsNodeRestart:
                    ShowFeedback(L.T(
                        $"设备「{result.DeviceDisplayName}」存在 HID 驱动异常，请点击「重启异常 HID 驱动节点（需管理员）」。",
                        $"\"{result.DeviceDisplayName}\" has an HID driver error. Click \"Restart Unhealthy HID Node (Admin)\"."), isError: true);
                    break;
                default:
                    ShowFeedback(L.T(
                        "暂未发现需要唤醒的已配对设备，请先在下方确认已配对并勾选你的手机。",
                        "No paired devices need waking. Make sure your phone is paired and checked below."), isError: true);
                    break;
            }
        }
        finally
        {
            if (!IsDisposed && lastSnapshot is { IsReviving: false })
                reconnectButton.Enabled = true;
        }
    }

    private void RenderDevices(CompanionSnapshot snapshot, CompanionConfig config)
    {
        var relevant = CompanionPresentationBuilder.GetRelevantDevices(snapshot.Devices, config);
        string signature = BuildDevicesSignature(relevant, snapshot, config);
        if (string.Equals(signature, lastDevicesSignature, StringComparison.Ordinal))
            return;
        lastDevicesSignature = signature;

        devicesListPanel.SuspendLayout();
        try
        {
            while (devicesListPanel.Controls.Count > 0)
            {
                var old = devicesListPanel.Controls[0];
                devicesListPanel.Controls.RemoveAt(0);
                old.Dispose();
            }

            if (relevant.Count == 0)
            {
                devicesListPanel.Controls.Add(new Label
                {
                    Text = L.T(
                        "暂未检测到已配对的 BT 外设或蓝牙键鼠。完成下方首次配对后，设备会自动显示在这里。",
                        "No paired BT Devices or BLE HID peripherals detected yet. Follow the guide below to pair."),
                    ForeColor = SecondaryText,
                    AutoSize = true,
                    Margin = new Padding(0, 2, 0, 2)
                });
                return;
            }

            foreach (var device in relevant)
            {
                bool enabled = DeviceFingerprintMatcher.IsRevivalEnabled(device, config);
                bool trusted = DeviceFingerprintMatcher.HasTrustedFingerprint(device);
                var health = CompanionPresentationBuilder.GetDeviceHealth(snapshot, device.Address);
                var badge = CompanionPresentationBuilder.GetDeviceBadge(device, config, health);
                string suffix = device.Address.Length >= 4 ? device.Address[^4..] : device.Address;

                var row = new TableLayoutPanel
                {
                    ColumnCount = 3,
                    RowCount = 1,
                    AutoSize = true,
                    BackColor = Color.FromArgb(248, 250, 252),
                    Padding = new Padding(10, 8, 10, 8),
                    Margin = new Padding(0, 0, 0, 6)
                };
                row.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100F));
                row.ColumnStyles.Add(new ColumnStyle(SizeType.AutoSize));
                row.ColumnStyles.Add(new ColumnStyle(SizeType.AutoSize));

                var leftBox = new FlowLayoutPanel
                {
                    FlowDirection = FlowDirection.TopDown,
                    WrapContents = false,
                    AutoSize = true,
                    Margin = Padding.Empty
                };
                leftBox.Controls.Add(new Label
                {
                    Text = device.DisplayName,
                    Font = boldDeviceFont,
                    ForeColor = PrimaryText,
                    AutoSize = true,
                    Margin = Padding.Empty
                });
                leftBox.Controls.Add(new Label
                {
                    Text = L.T(
                        $"尾号 ····{suffix} · {(trusted ? "自动识别" : "手动固定")}",
                        $"ID ····{suffix} · {(trusted ? "Auto-Detected" : "Pinned")}"),
                    Font = captionFont,
                    ForeColor = SecondaryText,
                    AutoSize = true,
                    Margin = new Padding(0, 2, 0, 0)
                });

                var badgeColor = TrayIconRenderer.GetStatusColor(badge.Severity);
                var badgeLabel = new Label
                {
                    Text = badge.Label,
                    Font = badgeFont,
                    ForeColor = badgeColor,
                    BackColor = Color.FromArgb(
                        Math.Min(255, badgeColor.R + (255 - badgeColor.R) * 88 / 100),
                        Math.Min(255, badgeColor.G + (255 - badgeColor.G) * 88 / 100),
                        Math.Min(255, badgeColor.B + (255 - badgeColor.B) * 88 / 100)),
                    Padding = new Padding(8, 3, 8, 3),
                    AutoSize = true,
                    Anchor = AnchorStyles.Right,
                    Margin = new Padding(8, 6, 10, 0)
                };

                string targetAddress = device.Address;
                var toggle = new CheckBox
                {
                    Text = L.T("保活", "Guard"),
                    Checked = enabled,
                    AutoSize = true,
                    Anchor = AnchorStyles.Right,
                    Margin = new Padding(0, 6, 0, 0)
                };
                toggle.CheckedChanged += (_, _) => _ = onToggleDevice(targetAddress);

                row.Controls.Add(leftBox, 0, 0);
                row.Controls.Add(badgeLabel, 1, 0);
                row.Controls.Add(toggle, 2, 0);
                devicesListPanel.Controls.Add(row);
            }
        }
        finally
        {
            devicesListPanel.ResumeLayout();
        }
    }

    private static string BuildDevicesSignature(
        IReadOnlyList<PairedDevice> relevant,
        CompanionSnapshot snapshot,
        CompanionConfig config)
    {
        if (relevant.Count == 0) return "empty";
        var parts = new string[relevant.Count];
        for (int i = 0; i < relevant.Count; i++)
        {
            var d = relevant[i];
            bool enabled = DeviceFingerprintMatcher.IsRevivalEnabled(d, config);
            bool trusted = DeviceFingerprintMatcher.HasTrustedFingerprint(d);
            var health = CompanionPresentationBuilder.GetDeviceHealth(snapshot, d.Address);
            var badge = CompanionPresentationBuilder.GetDeviceBadge(d, config, health);
            parts[i] = $"{d.Address}|{d.DisplayName}|{enabled}|{trusted}|{badge.Label}|{badge.Severity}";
        }
        return string.Join(";", parts);
    }

    private void UpdateRepairCardVisibility()
    {
        bool autoNeeded = false;
        if (lastSnapshot is not null && lastConfig is not null)
        {
            var pres = CompanionPresentationBuilder.Build(lastSnapshot, lastConfig);
            autoNeeded = pres.HasRepairAttentionDevices || pres.HasUnhealthyHidNodes;
        }

        bool show = autoNeeded || userExpandedRepairGuide;
        repairCard.Visible = show;
        toggleRepairGuideLink.Visible = !autoNeeded;
        toggleRepairGuideLink.Text = show
            ? L.T("收起双端删除旧配对重配指引 ▴", "Hide two-sided re-pairing guide ▴")
            : L.T("断连连不上？查看双端删除旧配对重配指引 ▾", "Won't reconnect? View two-sided re-pairing guide ▾");
    }

    private void RefreshStartupCheckBox()
    {
        var state = AppPathsAndStartup.GetStartupState(out _);
        bool prev = suppressControlEvents;
        suppressControlEvents = true;
        try
        {
            startupCheckBox.Checked = state == StartupRegistryState.EnabledCurrentPath;
            startupHintLabel.Visible = state == StartupRegistryState.EnabledDifferentPath;
            if (state == StartupRegistryState.EnabledDifferentPath)
                startupHintLabel.Text = L.T(
                    "（旧位置已注册自启动，勾选将更新为当前程序路径）",
                    "(Startup points to an older path; check to update)");
        }
        finally
        {
            suppressControlEvents = prev;
        }
    }

    private void UpdateWrapWidths()
    {
        int available = Math.Max(360, scrollHost.ClientSize.Width - scrollHost.Padding.Horizontal - SystemInformation.VerticalScrollBarWidth - 6);
        contentStack.MaximumSize = new Size(available, 0);
        contentStack.Width = available;

        int innerCardWidth = Math.Max(300, available - 36);
        warningLabel.MaximumSize = new Size(Math.Max(220, innerCardWidth - 90), 0);
        heroHeadline.MaximumSize = new Size(innerCardWidth - 10, 0);
        heroSubtitle.MaximumSize = new Size(innerCardWidth - 10, 0);
        adapterSummaryLabel.MaximumSize = new Size(innerCardWidth - 10, 0);
        feedbackLabel.MaximumSize = new Size(innerCardWidth - 10, 0);
        repairTitle.MaximumSize = new Size(innerCardWidth, 0);
        repairBody.MaximumSize = new Size(innerCardWidth, 0);
        guideBody.MaximumSize = new Size(innerCardWidth, 0);

        foreach (Control child in devicesListPanel.Controls)
        {
            if (child is TableLayoutPanel row)
                row.MinimumSize = new Size(innerCardWidth, 0);
            else if (child is Label lbl)
                lbl.MaximumSize = new Size(innerCardWidth, 0);
        }
    }

    protected override void OnFormClosing(FormClosingEventArgs e)
    {
        if (!allowClose && e.CloseReason == CloseReason.UserClosing)
        {
            e.Cancel = true;
            Hide();
            if (lastConfig is { OnboardingCompleted: false })
                _ = onSetOnboardingCompleted(true);
            return;
        }
        base.OnFormClosing(e);
    }

    protected override void Dispose(bool disposing)
    {
        if (disposing)
        {
            feedbackClearTimer.Dispose();
            boldDeviceFont.Dispose();
            captionFont.Dispose();
            badgeFont.Dispose();
        }
        base.Dispose(disposing);
    }

    private static Panel CreateCardPanel(Color backColor, Color borderColor)
    {
        var panel = new Panel
        {
            Dock = DockStyle.Top,
            BackColor = backColor,
            Padding = new Padding(14, 12, 14, 12),
            Margin = new Padding(0, 0, 0, 10),
            AutoSize = true,
            AutoSizeMode = AutoSizeMode.GrowAndShrink
        };
        panel.Paint += (_, e) =>
        {
            using var pen = new Pen(borderColor);
            e.Graphics.DrawRectangle(pen, 0, 0, panel.Width - 1, panel.Height - 1);
        };
        return panel;
    }

    private static Button CreatePrimaryButton(string text, Color backColor)
    {
        var button = new Button
        {
            Text = text,
            AutoSize = true,
            AutoSizeMode = AutoSizeMode.GrowAndShrink,
            FlatStyle = FlatStyle.Flat,
            BackColor = backColor,
            ForeColor = Color.White,
            Font = new Font("Microsoft YaHei UI", 9F, FontStyle.Bold),
            Padding = new Padding(12, 5, 12, 5),
            Margin = new Padding(0, 0, 8, 6),
            Cursor = Cursors.Hand
        };
        button.FlatAppearance.BorderSize = 0;
        return button;
    }

    private static Button CreateSecondaryButton(string text)
    {
        var button = new Button
        {
            Text = text,
            AutoSize = true,
            AutoSizeMode = AutoSizeMode.GrowAndShrink,
            FlatStyle = FlatStyle.Flat,
            BackColor = Color.FromArgb(241, 245, 249),
            ForeColor = PrimaryText,
            Font = new Font("Microsoft YaHei UI", 9F, FontStyle.Regular),
            Padding = new Padding(12, 5, 12, 5),
            Margin = new Padding(0, 0, 8, 6),
            Cursor = Cursors.Hand
        };
        button.FlatAppearance.BorderColor = CardBorder;
        button.FlatAppearance.BorderSize = 1;
        return button;
    }

    private static Button CreateSubtleButton(string text)
    {
        var button = new Button
        {
            Text = text,
            AutoSize = true,
            AutoSizeMode = AutoSizeMode.GrowAndShrink,
            FlatStyle = FlatStyle.Flat,
            BackColor = Color.White,
            ForeColor = SecondaryText,
            Font = new Font("Microsoft YaHei UI", 8.5F),
            Padding = new Padding(8, 3, 8, 3),
            Margin = new Padding(0, 0, 6, 0),
            Cursor = Cursors.Hand
        };
        button.FlatAppearance.BorderColor = CardBorder;
        button.FlatAppearance.BorderSize = 1;
        return button;
    }
}
