import BLEHIDOpenCore
import SwiftUI

/// Unified modal sheet hosting Bluetooth Connections and App Settings,
/// launched from the floating overlay without cluttering the full-screen control layer.
struct ControlCenterSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var selectedSection: ControlCenterDestination

    init(initialSection: ControlCenterDestination) {
        _selectedSection = State(initialValue: initialSection)
    }

    var body: some View {
        NavigationStack {
            Group {
                switch selectedSection {
                case .connections:
                    DevicesView(embeddedInSheet: true)
                case .settings:
                    SettingsView(embeddedInSheet: true)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Picker("控制中心", selection: $selectedSection) {
                        Text("蓝牙连接").tag(ControlCenterDestination.connections)
                        Text("参数设置").tag(ControlCenterDestination.settings)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 200)
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}
