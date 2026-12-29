import BLEHIDOpenCore
import SwiftUI

/// Unified 3-pillar Control Center modal sheet ("设备 | 面板 | 设置") mirroring Pro's responsive architecture:
/// - iPhone (compact width): Top 3-segment switcher inside `NavigationStack`
/// - iPad (regular width): Native Apple iPadOS `NavigationSplitView` sidebar + spacious detail canvas
/// Strictly pure foreground BLE HID (zero Companion / Agent Panel / Audio Bridge clutter).
struct ControlCenterSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @EnvironmentObject private var controller: HIDDeviceController
    @EnvironmentObject private var panelStore: ModularPanelStore
    @EnvironmentObject private var updateManager: AppUpdateManager

    let activePresetID: String
    let onSelectPreset: (String) -> Void
    let onCreateCustomPanel: () -> Void
    let onEditActivePanel: () -> Void

    @AppStorage(AppSettingsKey.shortcutPlatform) private var shortcutPlatformRaw = AppSettingsDefault.shortcutPlatform

    @State private var selectedSection: ControlCenterDestination
    @State private var selectedSidebarItem: SidebarItem?
    @State private var proShowcaseSlide: ProUpgradeSlide?

    private enum SidebarItem: String, Hashable, Identifiable {
        case devices
        case panelsLibrary
        case trackpadKeyboard
        case airMouse
        case gamepad
        case generalDiagnostics

        var id: String { rawValue }
    }

    init(
        initialSection: ControlCenterDestination,
        activePresetID: String,
        onSelectPreset: @escaping (String) -> Void,
        onCreateCustomPanel: @escaping () -> Void,
        onEditActivePanel: @escaping () -> Void
    ) {
        self.activePresetID = activePresetID
        self.onSelectPreset = onSelectPreset
        self.onCreateCustomPanel = onCreateCustomPanel
        self.onEditActivePanel = onEditActivePanel

        _selectedSection = State(initialValue: initialSection)
        let defaultSidebar: SidebarItem = switch initialSection {
        case .connections: .devices
        case .panels: .panelsLibrary
        case .settings: .trackpadKeyboard
        }
        _selectedSidebarItem = State(initialValue: defaultSidebar)
    }

    private var deviceType: HostDeviceType {
        controller.resolvedDeviceType(fallbackRaw: shortcutPlatformRaw)
    }

    private var totalPresetsCount: Int {
        _ = panelStore.version
        return panelStore.presets(for: deviceType).count
    }

    private var connectedDevicesCount: Int {
        controller.connectedHosts.filter(\.isSubscribedToHID).count
    }

    var body: some View {
        Group {
            if horizontalSizeClass == .regular {
                iPadSplitLayout
            } else {
                iPhoneSegmentedLayout
            }
        }
        .sheet(item: $proShowcaseSlide) { slide in
            ProUpgradeShowcaseSheet(initialSlide: slide)
        }
    }

    // MARK: - iPhone: Compact 3-Pillar Segmented Hub

    private var iPhoneSegmentedLayout: some View {
        NavigationStack {
            Group {
                switch selectedSection {
                case .connections:
                    DevicesView(
                        embeddedInSheet: true,
                        onOpenProShowcase: { slide in proShowcaseSlide = slide }
                    )
                case .panels:
                    PanelsHubView(
                        activePresetID: activePresetID,
                        onSelectPreset: { presetID in
                            onSelectPreset(presetID)
                            dismiss()
                        },
                        onCreateCustomPanel: {
                            dismiss()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
                                onCreateCustomPanel()
                            }
                        },
                        onEditActivePanel: {
                            dismiss()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
                                onEditActivePanel()
                            }
                        },
                        onOpenProShowcase: { slide in proShowcaseSlide = slide }
                    )
                case .settings:
                    SettingsView(
                        embeddedInSheet: true,
                        onOpenProShowcase: { slide in proShowcaseSlide = slide }
                    )
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Picker("控制中心", selection: $selectedSection) {
                        Text("设备").tag(ControlCenterDestination.connections)
                        Text("面板").tag(ControlCenterDestination.panels)
                        Text("设置").tag(ControlCenterDestination.settings)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 210)
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
    }

    // MARK: - iPad: Native NavigationSplitView Hub

    private var iPadSplitLayout: some View {
        let gold = Color(red: 0.84, green: 0.67, blue: 0.34)
        return NavigationSplitView {
            List(selection: $selectedSidebarItem) {
                Section("连接与面板") {
                    sidebarRow(
                        item: .devices,
                        title: AppL10n.tr("我的设备"),
                        icon: "laptopcomputer.and.iphone",
                        color: .blue,
                        badge: connectedDevicesCount > 0 ? AppL10n.tr("%@ 已连", "\(connectedDevicesCount)") : nil,
                        badgeColor: .green
                    )
                    sidebarRow(
                        item: .panelsLibrary,
                        title: AppL10n.tr("面板库"),
                        icon: "square.grid.2x2.fill",
                        color: .indigo,
                        badge: "\(totalPresetsCount)",
                        badgeColor: .indigo
                    )
                }

                Section("输入引擎与诊断") {
                    sidebarRow(item: .trackpadKeyboard, title: AppL10n.tr("触控板与键盘"), icon: "hand.draw.fill", color: .blue)
                    sidebarRow(item: .airMouse, title: AppL10n.tr("飞行空鼠"), icon: "scope", color: .cyan)
                    sidebarRow(item: .gamepad, title: AppL10n.tr("游戏手柄"), icon: "gamecontroller.fill", color: .green)
                    sidebarRow(
                        item: .generalDiagnostics,
                        title: AppL10n.tr("通用与诊断"),
                        icon: "waveform.path.ecg",
                        color: .gray,
                        badge: updateManager.hasUnignoredUpdate ? AppL10n.tr("新") : nil,
                        badgeColor: .accentColor
                    )
                }

                Section {
                    Button {
                        HapticFeedback.selection()
                        proShowcaseSlide = .whiteboardAndOverlay
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "crown.fill")
                                .foregroundStyle(gold)
                            Text("探索 BT 外设 Pro")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                            Spacer()
                            Image(systemName: "arrow.up.right")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(gold)
                        }
                    }
                }
            }
            .navigationTitle("控制中心")
            .navigationBarTitleDisplayMode(.inline)
        } detail: {
            NavigationStack {
                Group {
                    switch selectedSidebarItem ?? .devices {
                    case .devices:
                        DevicesView(
                            embeddedInSheet: true,
                            onOpenProShowcase: { slide in proShowcaseSlide = slide }
                        )
                        .navigationTitle("我的设备")
                    case .panelsLibrary:
                        PanelsHubView(
                            activePresetID: activePresetID,
                            onSelectPreset: { presetID in
                                onSelectPreset(presetID)
                                dismiss()
                            },
                            onCreateCustomPanel: {
                                dismiss()
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
                                    onCreateCustomPanel()
                                }
                            },
                            onEditActivePanel: {
                                dismiss()
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
                                    onEditActivePanel()
                                }
                            },
                            onOpenProShowcase: { slide in proShowcaseSlide = slide }
                        )
                        .navigationTitle("面板库")
                    case .trackpadKeyboard:
                        TrackpadKeyboardSettingsView()
                    case .airMouse:
                        AirMouseSettingsView()
                    case .gamepad:
                        GamepadSettingsView()
                    case .generalDiagnostics:
                        GeneralAndDiagnosticsView(onOpenProShowcase: { slide in proShowcaseSlide = slide })
                    }
                }
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("完成") { dismiss() }
                            .fontWeight(.semibold)
                    }
                }
            }
        }
        .navigationSplitViewStyle(.balanced)
    }

    private func sidebarRow(
        item: SidebarItem,
        title: String,
        icon: String,
        color: Color,
        badge: String? = nil,
        badgeColor: Color = .secondary
    ) -> some View {
        let isSelected = (selectedSidebarItem == item)
        return HStack(spacing: 10) {
            SettingsCategoryIconBadge(symbol: icon, color: color)
            Text(title)
                .font(.subheadline.weight(.medium))
            Spacer(minLength: 4)
            if let badge {
                Text(badge)
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(isSelected ? Color.white.opacity(0.24) : badgeColor.opacity(0.15)))
                    .foregroundStyle(isSelected ? .white : badgeColor)
            }
        }
        .tag(item)
    }
}
