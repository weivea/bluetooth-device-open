import Foundation
import Testing
@testable import BLEHIDOpenCore

@Suite("Open Edition ModularPanelCatalog, Subpanels & Cross-OS Custom Panels")
struct ModularPanelCatalogTests {
    @Test("Trackpad built-in presets remove redundant mouse buttons and upgrade legacy quickShortcutsMenu to subpanel")
    @MainActor
    func rev4BuiltInTrackpadPresetsAndSubpanelMigration() {
        let suite = "test.open.rev4.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = ModularPanelStore(defaults: defaults, keyPrefix: "test.open.", screenClass: .compact)
        for sc in ModularScreenClass.allCases {
            let trackpadIDs = [
                ModularPanelPreset.comboBuiltInID,
                ModularPanelPreset.comboLandscapeBuiltInID,
                ModularPanelPreset.creativeDialBuiltInID,
                ModularPanelPreset.iPadBuiltInID,
                ModularPanelPreset.androidTabletBuiltInID
            ]
            for id in trackpadIDs {
                let preset = store.preset(id: id, for: .macOS, screenClass: sc)
                #expect(preset.widgets.contains { $0.item == .interactive(.trackpad) })
                #expect(!preset.widgets.contains { $0.item == .interactive(.mouseLeft) })
                #expect(!preset.widgets.contains { $0.item == .interactive(.mouseRight) })
                #expect(!preset.widgets.contains { $0.item == .module(.quickShortcutsMenu) })
            }
            let combo = store.preset(id: ModularPanelPreset.comboBuiltInID, for: .macOS, screenClass: sc)
            #expect(combo.widgets.contains { $0.item.isSubpanel })
            #expect(combo.widgets.contains { $0.item == .plainFn })
        }
    }

    @Test("Custom panels migrate losslessly to cross-OS shared storage and support optional OS exclusivity badges")
    @MainActor
    func crossOSCustomPanelSharingAndBadges() throws {
        let suite = "test.open.shared.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let legacyCustom = ModularPanelPreset(
            id: "custom.legacy.desk",
            name: "我的工作台",
            isBuiltIn: false,
            group: "效率",
            subgroup: "剪辑",
            widgets: [
                ModularWidgetPlacement(item: .shortcut(.copy), row: 0, col: 0),
                ModularWidgetPlacement(item: .module(.quickShortcutsMenu), row: 0, col: 1)
            ]
        )
        let legacyData = try JSONEncoder().encode([ModularPanelPreset.defaultComboPreset(for: .macOS, screenClass: .expanded), legacyCustom])
        defaults.set(legacyData, forKey: "test.open.shared.macOS.expanded")

        let store = ModularPanelStore(defaults: defaults, keyPrefix: "test.open.shared.", screenClass: .expanded)
        let winCustom = try #require(store.presets(for: .windows, screenClass: .expanded).first { $0.id == legacyCustom.id })
        #expect(winCustom.resolvedGroup == "效率")
        #expect(winCustom.resolvedSubgroup == "剪辑")
        // Legacy quickShortcutsMenu migrated automatically to a subpanel
        #expect(winCustom.widgets.contains { $0.item.isSubpanel })
        #expect(winCustom.isUniversalCompatibility == true)
        #expect(winCustom.compatibilityBadgeTitle == nil)

        store.setCompatibleDeviceTypes([.macOS], forPresetID: legacyCustom.id, for: .windows, screenClass: .expanded)
        let macTagged = store.preset(id: legacyCustom.id, for: .windows, screenClass: .expanded)
        AppLocalization.withOverride(.zhHans) {
            #expect(macTagged.compatibilityBadgeTitle == "Mac 专用")
        }
        #expect(macTagged.isCompatible(with: .macOS) == true)
        #expect(macTagged.isCompatible(with: .windows) == false)

        store.setPinned(true, forPresetID: legacyCustom.id, for: .macOS, screenClass: .expanded)
        let pinned = ModularPanelCatalog.pinnedPresets(from: store.presets(for: .windows, screenClass: .expanded))
        #expect(pinned.first?.id == legacyCustom.id)

        // Subpanel strictly enforces depth-1 (rejects nested subpanels)
        var sub = ModularSubpanelDefinition.defaultQuickToolsSubpanel()
        let nested = sub.insert(.subpanel(ModularSubpanelDefinition(title: "嵌套")), atRow: 0, col: 0)
        #expect(nested == nil)
    }
}
