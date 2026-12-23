import BLEHIDCore
import Foundation
import Testing

@Suite("Combo Shortcut Bar Customization & Physical Key Hold")
struct ComboShortcutBarTests {
    @Test("HIDDeviceController.setPhysicalKey supports true 6KRO multi-key down/up and cleans up on background")
    @MainActor
    func physicalKeyHoldReleaseAndRollover() {
        let controller = HIDDeviceController(configuration: HIDDeviceConfiguration(deviceName: "PhysKeyTest"))

        // Press W and Space simultaneously -> both held with zero extra synthetic signals.
        controller.setPhysicalKey(.w, pressed: true)
        controller.setPhysicalKey(.space, pressed: true)
        #expect(controller.physicallyHeldKeyCodes == [.w, .space])

        // Releasing W leaves Space cleanly held.
        controller.setPhysicalKey(.w, pressed: false)
        #expect(controller.physicallyHeldKeyCodes == [.space])

        // Holding a modifier alongside a physical key keeps both active.
        controller.setHeldModifier(.leftShift, pressed: true)
        #expect(controller.heldModifiers.contains(.leftShift))
        #expect(controller.physicallyHeldKeyCodes == [.space])

        // Releasing Space removes only Space.
        controller.setPhysicalKey(.space, pressed: false)
        #expect(controller.physicallyHeldKeyCodes.isEmpty)
        #expect(controller.heldModifiers.contains(.leftShift))

        // Backgrounding clears all physically held keys, modifiers, and Fn/Globe and blocks further input.
        controller.setPhysicalKey(.a, pressed: true)
        controller.setConsumerKey(.acKeyboardLayoutSelect, pressed: true)
        #expect(controller.physicallyHeldConsumerUsage == .acKeyboardLayoutSelect)
        controller.handleAppDidEnterBackground()
        #expect(controller.physicallyHeldKeyCodes.isEmpty)
        #expect(controller.heldModifiers.isEmpty)
        #expect(controller.physicallyHeldConsumerUsage == .none)
        controller.setPhysicalKey(.d, pressed: true)
        controller.setConsumerKey(.acKeyboardLayoutSelect, pressed: true)
        #expect(controller.physicallyHeldKeyCodes.isEmpty)
        #expect(controller.physicallyHeldConsumerUsage == .none)
    }

    @Test("ComboBarLayoutStore persists per-OS 10-slot assignments, swaps slots, and resets cleanly")
    @MainActor
    func comboBarLayoutStoreAssignSwapAndPersist() {
        let suite = "test.combo.bar.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = ComboBarLayoutStore(defaults: defaults)

        // Every HostDeviceType provides exact 10 default slots.
        for os in HostDeviceType.allCases {
            #expect(store.slots(for: os).count == ComboBarCatalog.slotCount)
        }

        // Every catalog item round-trips losslessly through its drag-and-drop storageID.
        for category in ComboBarCategory.allCases {
            for item in ComboBarCatalog.items(in: category) {
                #expect(ComboBarItem(storageID: item.id) == item)
            }
        }

        // Plain keys, modifiers, and Fn/Globe are classified as physical press/release keys; shortcuts/media/modules are not.
        #expect(ComboBarItem.plainKey(HIDKeyCode.space.rawValue).isPlainPhysicalKey)
        #expect(ComboBarItem.plainModifier(KeyboardModifiers.leftShift.rawValue).isPlainPhysicalKey)
        #expect(ComboBarItem.plainFn.isPlainPhysicalKey)
        #expect(ComboBarItem(storageID: ComboBarItem.plainFn.id) == .plainFn)
        #expect(!ComboBarItem.shortcut(.copy).isPlainPhysicalKey)
        #expect(!ComboBarItem.media(.playPause).isPlainPhysicalKey)
        #expect(!ComboBarItem.openKeyboard.isPlainPhysicalKey)
        #expect(!ComboBarItem.customModule(.openDevices).isPlainPhysicalKey)

        // Custom Feature Modules category ("自定义功能模块") includes Full Keyboard and BLE app modules.
        #expect(ComboBarCategory.customModules.title == "自定义功能模块")
        let moduleItems = ComboBarCatalog.items(in: .customModules)
        #expect(moduleItems.first == .openKeyboard)
        #expect(moduleItems.contains(.customModule(.openDevices)))
        #expect(moduleItems.allSatisfy { $0.isCustomModuleItem })

        // Assign plain Space key to slot 0 and swap slot 0 with slot 9 on macOS.
        let spaceItem = ComboBarItem.plainKey(HIDKeyCode.space.rawValue)
        let originalSlot9 = store.slots(for: .macOS)[9]
        store.assign(spaceItem, toSlot: 0, for: .macOS)
        #expect(store.slots(for: .macOS)[0] == spaceItem)

        store.swapSlots(0, 9, for: .macOS)
        #expect(store.slots(for: .macOS)[9] == spaceItem)
        #expect(store.slots(for: .macOS)[0] == originalSlot9)

        // Persists across instances without affecting Windows layout.
        let reloaded = ComboBarLayoutStore(defaults: defaults)
        #expect(reloaded.slots(for: .macOS)[9] == spaceItem)
        #expect(reloaded.slots(for: .windows) == ComboBarCatalog.defaultSlots(for: .windows))

        // Reset restores defaults cleanly.
        reloaded.resetToDefault(for: .macOS)
        #expect(reloaded.slots(for: .macOS) == ComboBarCatalog.defaultSlots(for: .macOS))
    }

    @Test("ComboGridLayout enforces fixed 1x1 bottom-right Customize cell on 4x5 grid, supports A×B drag-resize, and persists per OS")
    @MainActor
    func comboGridLayoutResizeRelocateAndPersist() {
        let suite = "test.combo.grid.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = ComboGridLayoutStore(defaults: defaults)
        #expect(ComboGridLayout.rows == 4)
        #expect(ComboGridLayout.columns == 5)
        #expect(ComboGridLayout.customizeRow == 3)
        #expect(ComboGridLayout.customizeCol == 4)

        // Default 4x5 layout for every OS is valid, non-overlapping, and never touches reserved (3, 4).
        for os in HostDeviceType.allCases {
            let layout = store.layout(for: os)
            #expect(layout.button(atRow: ComboGridLayout.customizeRow, col: ComboGridLayout.customizeCol) == nil)
            for i in 0..<layout.buttons.count {
                for j in (i + 1)..<layout.buttons.count {
                    #expect(!layout.buttons[i].overlaps(layout.buttons[j]))
                }
            }
        }

        // Resize the Fn button at (3, 0) to a giant 3×2 physical key pad (A×B).
        var macLayout = store.layout(for: .macOS)
        let fnBtn = macLayout.button(atRow: 3, col: 0)!
        #expect(fnBtn.item == .plainFn)
        let preview = macLayout.resolvedResizeRect(id: fnBtn.id, colSpan: 3, rowSpan: 2)
        #expect(preview?.colSpan == 3)
        #expect(preview?.rowSpan == 2)
        let didResize = macLayout.resizeButton(id: fnBtn.id, colSpan: 3, rowSpan: 2)
        #expect(didResize)

        let resizedFn = macLayout.button(withID: fnBtn.id)!
        #expect(resizedFn.colSpan == 3)
        #expect(resizedFn.rowSpan == 2)
        // Reserved 1×1 bottom-right Customize cell (3, 4) is still untouched.
        #expect(macLayout.button(atRow: ComboGridLayout.customizeRow, col: ComboGridLayout.customizeCol) == nil)

        // Cannot assign or move onto reserved cell (3, 4).
        let assignReserved = macLayout.assign(.openKeyboard, atRow: 3, col: 4)
        let moveReserved = macLayout.moveOrSwapButton(id: fnBtn.id, toRow: 3, toCol: 4)
        #expect(assignReserved == nil)
        #expect(!moveReserved)

        // Removing a button opens empty cells; assigning into an empty cell creates a new 1×1 button.
        macLayout.removeButton(id: fnBtn.id)
        #expect(!macLayout.emptyCells().isEmpty)
        let firstEmpty = macLayout.emptyCells().first!
        let insertedID = macLayout.assign(.plainKey(HIDKeyCode.w.rawValue), atRow: firstEmpty.row, col: firstEmpty.col)
        #expect(insertedID != nil)
        #expect(macLayout.button(atRow: firstEmpty.row, col: firstEmpty.col)?.item == .plainKey(HIDKeyCode.w.rawValue))

        // Persist modified layout to store and verify round-trip without touching Windows layout.
        store.updateLayout(for: .macOS) { layout in
            layout = macLayout
        }
        let reloaded = ComboGridLayoutStore(defaults: defaults)
        #expect(reloaded.layout(for: .macOS) == macLayout)
        #expect(reloaded.layout(for: .windows) == ComboGridLayout.defaultLayout(for: .windows))

        // Reset restores defaults cleanly.
        reloaded.resetToDefault(for: .macOS)
        #expect(reloaded.layout(for: .macOS) == ComboGridLayout.defaultLayout(for: .macOS))
    }

    @Test("SurfaceBlueprintLayout supports 5x12 full-screen height tuning, lossless overflow hiding, A×B resize, and cross-surface isolation")
    @MainActor
    func surfaceBlueprintHeightResizeOverflowAndCopy() {
        let suite = "test.surface.blueprint.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = SurfaceBlueprintStore(defaults: defaults)

        // 1. Verify defaults for both Combo (6+1+5=12) and AirMouse (3+2+5=10) across every OS.
        for kind in SurfaceBlueprintKind.allCases {
            for os in HostDeviceType.allCases {
                let bp = store.layout(for: kind, deviceType: os)
                #expect(bp.canvasRows + bp.mouseRows + bp.customRows == kind.totalRows)
                #expect(bp.visibleButton(atRow: bp.customizeRow, col: bp.customizeCol) == nil)
                for i in 0..<bp.visibleButtons.count {
                    for j in (i + 1)..<bp.visibleButtons.count {
                        #expect(!bp.visibleButtons[i].overlaps(bp.visibleButtons[j]))
                    }
                }
            }
        }

        // 2. Increasing canvasRows shrinks customRows and hides bottom buttons WITHOUT deleting them.
        var combo = store.layout(for: .combo, deviceType: .macOS)
        let originalTotalButtons = combo.buttons.count
        #expect(combo.customRows == 5)
        #expect(combo.hiddenOverflowCount == 0)

        let grewCanvas = combo.setCanvasRows(8) // 8 + 1 + 3 = 12
        #expect(grewCanvas)
        #expect(combo.customRows == 3)
        #expect(combo.hiddenOverflowCount > 0)
        #expect(combo.buttons.count == originalTotalButtons)
        #expect(combo.visibleButton(atRow: combo.customizeRow, col: combo.customizeCol) == nil)

        // Shrinking canvas back restores every hidden button at its exact original coordinates.
        _ = combo.setCanvasRows(6)
        #expect(combo.customRows == 5)
        #expect(combo.hiddenOverflowCount == 0)
        #expect(combo.visibleButtons.count == originalTotalButtons)

        // 3. Mouse height tuning (1..4 on AirMouse) & A×B button drag-resize.
        var air = store.layout(for: .airMouse, deviceType: .macOS)
        let didGrowMouse = air.setMouseRows(3)
        #expect(didGrowMouse)
        #expect(air.mouseRows == 3)
        #expect(air.customRows == 4)

        let fnBtn = air.buttons.first { $0.item == .plainFn }!
        // Bring customRows back to 5 so Fn (at row 3, rowSpan 2) is visible, then resize to 3×2.
        _ = air.setMouseRows(2)
        let resized = air.resizeButton(id: fnBtn.id, colSpan: 3, rowSpan: 2)
        #expect(resized)
        let afterResize = air.visibleButton(withID: fnBtn.id)!
        #expect(afterResize.colSpan == 3 && afterResize.rowSpan == 2)
        #expect(air.visibleButton(atRow: air.customizeRow, col: air.customizeCol) == nil)

        // 4. Independent persistence per surface + one-tap copy between Combo and AirMouse.
        store.updateLayout(for: .airMouse, deviceType: .macOS) { $0 = air }
        let reloadedAir = store.layout(for: .airMouse, deviceType: .macOS)
        let reloadedCombo = store.layout(for: .combo, deviceType: .macOS)
        #expect(reloadedAir == air)
        #expect(reloadedCombo.mouseRows == SurfaceBlueprintKind.combo.defaultMouseRows)

        store.copyButtons(from: .airMouse, to: .combo, deviceType: .macOS)
        let copiedCombo = store.layout(for: .combo, deviceType: .macOS)
        #expect(copiedCombo.buttons == air.buttons)
        #expect(copiedCombo.canvasRows == SurfaceBlueprintKind.combo.defaultCanvasRows)

        // 5. Air Mouse 4-direction radar swipe customization persists per OS and defaults cleanly.
        #expect(reloadedAir.effectiveRadarSwipes == .default)
        store.updateLayout(for: .airMouse, deviceType: .macOS) { bp in
            bp.setRadarSwipe(.shortcut(.screenshot), for: .down)
            bp.setRadarSwipe(.none, for: .left)
        }
        let reloadedSwipes = SurfaceBlueprintStore(defaults: defaults).layout(for: .airMouse, deviceType: .macOS).effectiveRadarSwipes
        #expect(reloadedSwipes.up == .missionControl)
        #expect(reloadedSwipes.down == .shortcut(.screenshot))
        #expect(reloadedSwipes.left == .none)
        #expect(reloadedSwipes.right == .previousSpace)
    }

    @Test("ModularPanelPreset & ModularPanelStore support unified 5x12 widgets, min-size enforcement, A×B resize, and custom panels")
    @MainActor
    func modularPanelUnifiedWidgetsAndMultiPresets() {
        let suite = "test.modular.panel.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = ModularPanelStore(defaults: defaults)

        // 1. All 6 built-in presets (Combo, AirMouse, MediaPresenter + 3 full-screen landscape Console Gamepads)
        for os in HostDeviceType.allCases {
            let combo = store.preset(id: ModularPanelPreset.comboBuiltInID, for: os)
            let air = store.preset(id: ModularPanelPreset.airMouseBuiltInID, for: os)
            let media = store.preset(id: ModularPanelPreset.mediaPresenterBuiltInID, for: os)
            let xbox = store.preset(id: ModularPanelPreset.xboxGamepadBuiltInID, for: os)
            let nintendo = store.preset(id: ModularPanelPreset.switchGamepadBuiltInID, for: os)
            let psp = store.preset(id: ModularPanelPreset.pspGamepadBuiltInID, for: os)

            #expect(combo.hasTrackpadWidget)
            #expect(combo.widgets.contains { $0.item == .module(.fullKeyboard) })
            #expect(combo.widgets.contains { $0.item == .module(.openDevices) })
            #expect(!combo.requiresAirMouseSensor && !combo.requiresGamepadCapability && !combo.requiresLandscapeOnly)
            #expect(air.requiresAirMouseSensor && !air.hasTrackpadWidget && !air.requiresGamepadCapability)
            #expect(air.widgets.contains { $0.item == .module(.fullKeyboard) })
            #expect(air.widgets.contains { $0.item == .module(.openDevices) })
            #expect(!media.requiresAirMouseSensor && !media.requiresGamepadCapability)

            #expect(xbox.fullScreenGamepadConsole == .xboxController && xbox.requiresLandscapeOnly)
            #expect(nintendo.fullScreenGamepadConsole == .switchJoyConController && nintendo.requiresLandscapeOnly)
            #expect(psp.fullScreenGamepadConsole == .pspController && psp.requiresLandscapeOnly)

            for preset in [combo, air, media] {
                #expect(preset.widget(atRow: ModularPanelPreset.customizeRow, col: ModularPanelPreset.customizeCol) == nil)
                for i in 0..<preset.widgets.count {
                    for j in (i + 1)..<preset.widgets.count {
                        #expect(!preset.widgets[i].overlaps(preset.widgets[j]))
                    }
                }
            }
            for consolePreset in [xbox, nintendo, psp] {
                #expect(consolePreset.widgets.count == 1)
                #expect(consolePreset.widgets[0].colSpan == ModularPanelPreset.columns)
                #expect(consolePreset.widgets[0].rowSpan == ModularPanelPreset.rows)
            }
        }

        // Pure-BLE edition exposes only BLE-capable modules in customModules catalog.
        #expect(ModularComponentCatalog.items(in: .customModules) == [
            .module(.fullKeyboard),
            .module(.quickShortcutsMenu),
            .module(.openDevices)
        ])

        // 2. Trackpad enforces min 3×2 size while expanding/shrinking cleanly on the 5×12 grid.
        var combo = store.preset(id: ModularPanelPreset.comboBuiltInID, for: .macOS)
        let trackpad = combo.widgets.first { $0.item == .interactive(.trackpad) }!
        let didShrink = combo.resizeWidget(id: trackpad.id, colSpan: 1, rowSpan: 1)
        #expect(didShrink)
        let afterShrink = combo.widget(withID: trackpad.id)!
        #expect(afterShrink.colSpan == 3)
        #expect(afterShrink.rowSpan == 2)

        // 3. Adding Air Mouse Radar onto a panel dynamically turns on `requiresAirMouseSensor`.
        let insertedRadar = combo.insert(.interactive(.airMouseRadar), atRow: 0, col: 0)
        #expect(insertedRadar != nil)
        #expect(combo.requiresAirMouseSensor)
        #expect(combo.widget(atRow: ModularPanelPreset.customizeRow, col: ModularPanelPreset.customizeCol) == nil)

        // 4. Cannot place or move any widget onto reserved 1×1 cell (11, 4).
        let insertReserved = combo.insert(.plainFn, atRow: 11, col: 4)
        let moveReserved = combo.moveOrSwapWidget(id: trackpad.id, toRow: 11, toCol: 4)
        #expect(insertReserved == nil)
        #expect(!moveReserved)

        // 5. Creating, duplicating, renaming, and deleting user custom panels persists cleanly.
        let custom = store.createCustomPreset(name: "剪辑工作台", duplicating: ModularPanelPreset.comboBuiltInID, for: .macOS)
        #expect(!custom.isBuiltIn)
        #expect(store.customPresets(for: .macOS).count == 1)

        store.renamePreset(id: custom.id, to: "达芬奇控制台", for: .macOS)
        let reloaded = ModularPanelStore(defaults: defaults)
        #expect(reloaded.preset(id: custom.id, for: .macOS).name == "达芬奇控制台")

        reloaded.deleteCustomPreset(id: custom.id, for: .macOS)
        #expect(reloaded.customPresets(for: .macOS).isEmpty)
        // Built-in presets cannot be deleted.
        reloaded.deleteCustomPreset(id: ModularPanelPreset.comboBuiltInID, for: .macOS)
        #expect(reloaded.presets(for: .macOS).contains(where: { $0.id == ModularPanelPreset.comboBuiltInID }))
    }
}
