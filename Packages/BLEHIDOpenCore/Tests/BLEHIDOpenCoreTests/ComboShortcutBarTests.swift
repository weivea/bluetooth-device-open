import BLEHIDOpenCore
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

        // Custom Feature Modules category ("功能模块") includes Full Keyboard and BLE app modules.
        AppLocalization.withOverride(.zhHans) {
            #expect(ComboBarCategory.customModules.title == "功能模块")
        }
        let moduleItems = ComboBarCatalog.items(in: .customModules)
        #expect(moduleItems.first == .openKeyboard)
        #expect(moduleItems.contains(.customModule(.openDevices)))
        #expect(moduleItems.allSatisfy { $0.isCustomModuleItem })

        // Every shortcut, media control, feature module, and key appears exactly once across categories (zero duplicates).
        let allComboItems = ComboBarCategory.allCases.flatMap { ComboBarCatalog.items(in: $0) }
        #expect(Set(allComboItems).count == allComboItems.count)
        for shortcut in ComboShortcutAction.allCases {
            #expect(allComboItems.contains(.shortcut(shortcut)))
        }
        for media in ComboMediaAction.allCases {
            #expect(allComboItems.contains(.media(media)))
        }

        let allModularItems = ModularComponentCategory.allCases.flatMap { ModularComponentCatalog.items(in: $0) }
        #expect(Set(allModularItems).count == allModularItems.count)
        for module in ModularFeatureModule.allCases where module != .quickShortcutsMenu {
            #expect(allModularItems.contains(.module(module)))
        }
        for shortcut in ComboShortcutAction.allCases {
            #expect(allModularItems.contains(.shortcut(shortcut)))
        }
        for presenter in ModularPresenterAction.allCases {
            #expect(allModularItems.contains(.presenter(presenter)))
        }
        #expect(ComboBarCatalog.letterKeys.first == .plainKey(HIDKeyCode.a.rawValue))
        #expect(ComboBarCatalog.letterKeys.last == .plainKey(HIDKeyCode.z.rawValue))
        #expect(ComboBarCatalog.symbolKeys.count == 11)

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

        // 1. All 10 built-in presets (Portrait & Landscape Combo/AirMouse, MediaPresenter + 5 full-screen Console Gamepads)
        for os in HostDeviceType.allCases {
            let combo = store.preset(id: ModularPanelPreset.comboBuiltInID, for: os)
            let comboLand = store.preset(id: ModularPanelPreset.comboLandscapeBuiltInID, for: os)
            let air = store.preset(id: ModularPanelPreset.airMouseBuiltInID, for: os)
            let airLand = store.preset(id: ModularPanelPreset.airMouseLandscapeBuiltInID, for: os)
            let media = store.preset(id: ModularPanelPreset.mediaPresenterBuiltInID, for: os)
            let xbox = store.preset(id: ModularPanelPreset.xboxGamepadBuiltInID, for: os)
            let nintendo = store.preset(id: ModularPanelPreset.switchGamepadBuiltInID, for: os)
            let joyConL = store.preset(id: ModularPanelPreset.joyConLeftGamepadBuiltInID, for: os)
            let joyConR = store.preset(id: ModularPanelPreset.joyConRightGamepadBuiltInID, for: os)
            let psp = store.preset(id: ModularPanelPreset.pspGamepadBuiltInID, for: os)

            #expect(combo.hasTrackpadWidget)
            #expect(comboLand.hasTrackpadWidget && comboLand.effectiveOrientationLock == .landscape)
            #expect(comboLand.gridColumns == 12 && comboLand.gridRows == 5)
            #expect(combo.widgets.contains { $0.item == .module(.fullKeyboard) && $0.colSpan >= 2 })
            #expect(!combo.emptyCells().isEmpty)
            #expect(!combo.requiresAirMouseSensor && !combo.requiresGamepadCapability && !combo.requiresLandscapeOnly)
            #expect(air.requiresAirMouseSensor && !air.hasTrackpadWidget && !air.requiresGamepadCapability)
            #expect(airLand.requiresAirMouseSensor && !airLand.hasTrackpadWidget && airLand.effectiveOrientationLock == .landscape)
            #expect(airLand.gridColumns == 12 && airLand.gridRows == 5)
            #expect(air.widgets.contains { $0.item == .module(.fullKeyboard) && $0.colSpan >= 2 })
            #expect(!air.emptyCells().isEmpty)
            #expect(!media.requiresAirMouseSensor && !media.requiresGamepadCapability)

            #expect(xbox.fullScreenGamepadConsole == .xboxController && xbox.requiresLandscapeOnly)
            #expect(nintendo.fullScreenGamepadConsole == .switchJoyConController && nintendo.requiresLandscapeOnly)
            #expect(joyConL.fullScreenGamepadConsole == .joyConLeftController && joyConL.supportsFlexibleOrientation && !joyConL.requiresLandscapeOnly)
            #expect(joyConR.fullScreenGamepadConsole == .joyConRightController && joyConR.supportsFlexibleOrientation && !joyConR.requiresLandscapeOnly)
            #expect(psp.fullScreenGamepadConsole == .pspController && psp.requiresLandscapeOnly)

            for preset in [combo, comboLand, air, airLand, media] {
                #expect(preset.widget(atRow: preset.customizeRow, col: preset.customizeCol) == nil)
                for i in 0..<preset.widgets.count {
                    #expect(preset.isValidRect(
                        row: preset.widgets[i].row,
                        col: preset.widgets[i].col,
                        colSpan: preset.widgets[i].colSpan,
                        rowSpan: preset.widgets[i].rowSpan
                    ))
                    for j in (i + 1)..<preset.widgets.count {
                        #expect(!preset.widgets[i].overlaps(preset.widgets[j]))
                    }
                }
            }
            for consolePreset in [xbox, nintendo, joyConL, joyConR, psp] {
                #expect(consolePreset.widgets.count == 1)
                #expect(consolePreset.widgets[0].colSpan == ModularPanelPreset.columns)
                #expect(consolePreset.widgets[0].rowSpan == ModularPanelPreset.rows)
            }
        }

        // Pure-BLE edition exposes subpanels and BLE-capable modules in customModules catalog.
        let moduleItems = ModularComponentCatalog.items(in: .customModules)
        #expect(moduleItems.contains { $0.isSubpanel })
        #expect(moduleItems.contains(.module(.fullKeyboard)))
        #expect(moduleItems.contains(.module(.openDevices)))
        #expect(!moduleItems.contains(.module(.quickShortcutsMenu)))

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

    @Test("Custom panels lock orientation immutably at creation time and support snapshot rollback on cancel")
    @MainActor
    func customPanelOrientationLockAndCancelRollback() throws {
        let suite = "test.custom.orientation.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = ModularPanelStore(defaults: defaults)

        let portraitCustom = store.createCustomPreset(
            name: "竖屏工具台",
            duplicating: nil,
            orientation: .portrait,
            for: .macOS
        )
        #expect(portraitCustom.lockedOrientation == .portrait)
        #expect(portraitCustom.effectiveOrientationLock == .portrait)
        #expect(!portraitCustom.requiresLandscapeOnly)

        let landscapeCustom = store.createCustomPreset(
            name: "横屏剪辑台",
            duplicating: nil,
            orientation: .landscape,
            for: .macOS
        )
        #expect(landscapeCustom.lockedOrientation == .landscape)
        #expect(landscapeCustom.effectiveOrientationLock == .landscape)
        #expect(landscapeCustom.requiresLandscapeOnly)
        #expect(landscapeCustom.gridColumns == 12)
        #expect(landscapeCustom.gridRows == 5)
        #expect(landscapeCustom.customizeRow == 4 && landscapeCustom.customizeCol == 11)
        #expect(landscapeCustom.widget(atRow: 4, col: 11) == nil)

        // Adaptive grid dimensions across iPhone portrait/landscape, iPad portrait/landscape, and Duo/foldable screens.
        let iPhonePortrait = ModularPanelGridDimensions.recommended(canvasWidth: 373, canvasHeight: 720, orientation: .portrait)
        #expect(iPhonePortrait == ModularPanelGridDimensions(columns: 5, rows: 12))
        let iPhoneLandscape = ModularPanelGridDimensions.recommended(canvasWidth: 373, canvasHeight: 720, orientation: .landscape)
        #expect(iPhoneLandscape == ModularPanelGridDimensions(columns: 12, rows: 5))
        let iPhoneLandscapeWide = ModularPanelGridDimensions.recommended(canvasWidth: 714, canvasHeight: 330, orientation: .landscape)
        #expect(iPhoneLandscapeWide == ModularPanelGridDimensions(columns: 12, rows: 5))
        let iPadPortrait = ModularPanelGridDimensions.recommended(canvasWidth: 800, canvasHeight: 1080, orientation: .portrait)
        #expect(iPadPortrait.columns >= 8 && iPadPortrait.rows >= 11 && iPadPortrait.rows > iPadPortrait.columns)
        let iPadLandscape = ModularPanelGridDimensions.recommended(canvasWidth: 800, canvasHeight: 1080, orientation: .landscape)
        #expect(iPadLandscape.columns >= 11 && iPadLandscape.rows >= 8 && iPadLandscape.columns > iPadLandscape.rows)
        let duoScreen = ModularPanelGridDimensions.recommended(canvasWidth: 640, canvasHeight: 720, orientation: .portrait)
        #expect(duoScreen.columns >= 6 && duoScreen.rows >= 7)

        // Duplicating a 5×12 portrait panel into a 12×5 landscape custom panel repacks widgets without collisions or reserved-cell overlap.
        let duplicatedToLandscape = store.createCustomPreset(
            name: "横屏键鼠台",
            duplicating: ModularPanelPreset.comboBuiltInID,
            orientation: .landscape,
            gridDimensions: .defaultLandscape,
            for: .macOS
        )
        #expect(duplicatedToLandscape.gridColumns == 12 && duplicatedToLandscape.gridRows == 5)
        #expect(!duplicatedToLandscape.widgets.isEmpty)
        #expect(duplicatedToLandscape.widget(atRow: 4, col: 11) == nil)
        for i in 0..<duplicatedToLandscape.widgets.count {
            let w = duplicatedToLandscape.widgets[i]
            #expect(duplicatedToLandscape.isValidRect(row: w.row, col: w.col, colSpan: w.colSpan, rowSpan: w.rowSpan))
            for j in (i + 1)..<duplicatedToLandscape.widgets.count {
                #expect(!w.overlaps(duplicatedToLandscape.widgets[j]))
            }
        }

        // Duplicating a full-screen gamepad forces landscape orientation even if portrait was passed.
        let duplicatedPad = store.createCustomPreset(
            name: "我的手柄",
            duplicating: ModularPanelPreset.xboxGamepadBuiltInID,
            orientation: .portrait,
            for: .macOS
        )
        #expect(duplicatedPad.lockedOrientation == .landscape)
        #expect(duplicatedPad.effectiveOrientationLock == .landscape)

        // Persists orientation lock across reloads.
        let reloaded = ModularPanelStore(defaults: defaults)
        #expect(reloaded.preset(id: portraitCustom.id, for: .macOS).effectiveOrientationLock == .portrait)
        #expect(reloaded.preset(id: landscapeCustom.id, for: .macOS).effectiveOrientationLock == .landscape)

        // Built-in Combo / AirMouse / MediaPresenter panels are fixed to portrait, while consoles stay landscape.
        #expect(reloaded.preset(id: ModularPanelPreset.comboBuiltInID, for: .macOS).effectiveOrientationLock == .portrait)
        #expect(reloaded.preset(id: ModularPanelPreset.airMouseBuiltInID, for: .macOS).effectiveOrientationLock == .portrait)
        #expect(reloaded.preset(id: ModularPanelPreset.mediaPresenterBuiltInID, for: .macOS).effectiveOrientationLock == .portrait)
        #expect(reloaded.preset(id: ModularPanelPreset.xboxGamepadBuiltInID, for: .macOS).effectiveOrientationLock == .landscape)

        // Snapshot rollback restores exact pre-edit widget layout cleanly (used by edit-mode Cancel).
        let snapshot = reloaded.preset(id: portraitCustom.id, for: .macOS)
        reloaded.updatePreset(id: portraitCustom.id, for: .macOS) { preset in
            _ = preset.insert(.shortcut(.copy), atRow: 8, col: 0)
        }
        #expect(reloaded.preset(id: portraitCustom.id, for: .macOS).widgets.count == snapshot.widgets.count + 1)
        reloaded.restorePreset(snapshot, for: .macOS)
        #expect(reloaded.preset(id: portraitCustom.id, for: .macOS) == snapshot)

        // Legacy custom panel JSON without lockedOrientation decodes safely to portrait.
        let legacyJSON = """
        {"id":"custom.legacy","name":"旧面板","systemImage":"square.grid.2x2.fill","isBuiltIn":false,"widgets":[]}
        """
        let decodedLegacy = try JSONDecoder().decode(ModularPanelPreset.self, from: Data(legacyJSON.utf8))
        #expect(decodedLegacy.lockedOrientation == .portrait)
        #expect(decodedLegacy.effectiveOrientationLock == .portrait)
    }

    @Test("Expanded screen class (iPhone Duo unfolded & iPad) uses balanced 8×10 / 10×7 presets isolated from compact")
    @MainActor
    func expandedScreenClassPresetsAndStoreIsolation() {
        // Screen classification across standard iPhone, Duo folded, Duo unfolded, and iPad.
        #expect(ModularScreenClass.classify(canvasWidth: 393, canvasHeight: 852) == .compact)
        #expect(ModularScreenClass.classify(canvasWidth: 466, canvasHeight: 678) == .compact)
        #expect(ModularScreenClass.classify(canvasWidth: 669, canvasHeight: 951) == .expanded)
        #expect(ModularScreenClass.classify(canvasWidth: 951, canvasHeight: 669) == .expanded)
        #expect(ModularScreenClass.classify(canvasWidth: 820, canvasHeight: 1180) == .expanded)

        for device in HostDeviceType.allCases {
            let portraitPresets = [
                ModularPanelPreset.defaultComboPreset(for: device, screenClass: .expanded),
                ModularPanelPreset.defaultAirMousePreset(for: device, screenClass: .expanded),
                ModularPanelPreset.defaultMediaPresenterPreset(for: device, screenClass: .expanded)
            ]
            for preset in portraitPresets {
                #expect(preset.gridColumns == 8)
                #expect(preset.gridRows == 10)
                #expect(preset.effectiveOrientationLock == .portrait)
                #expect(preset.widget(atRow: preset.customizeRow, col: preset.customizeCol) == nil)
                for i in 0..<preset.widgets.count {
                    let w = preset.widgets[i]
                    #expect(preset.isValidRect(row: w.row, col: w.col, colSpan: w.colSpan, rowSpan: w.rowSpan))
                    for j in (i + 1)..<preset.widgets.count {
                        #expect(!w.overlaps(preset.widgets[j]))
                    }
                }
            }

            let landscapePresets = [
                ModularPanelPreset.defaultComboLandscapePreset(for: device, screenClass: .expanded),
                ModularPanelPreset.defaultAirMouseLandscapePreset(for: device, screenClass: .expanded)
            ]
            for preset in landscapePresets {
                #expect(preset.gridColumns == 10)
                #expect(preset.gridRows == 7)
                #expect(preset.effectiveOrientationLock == .landscape)
                #expect(preset.widget(atRow: preset.customizeRow, col: preset.customizeCol) == nil)
                for i in 0..<preset.widgets.count {
                    let w = preset.widgets[i]
                    #expect(preset.isValidRect(row: w.row, col: w.col, colSpan: w.colSpan, rowSpan: w.rowSpan))
                    for j in (i + 1)..<preset.widgets.count {
                        #expect(!w.overlaps(preset.widgets[j]))
                    }
                }
            }
        }

        // Store isolates compact (folded Duo / iPhone) vs expanded (unfolded Duo / iPad) seamlessly.
        let suite = "test.screenclass.isolation.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = ModularPanelStore(defaults: defaults)
        #expect(store.activeScreenClass == .compact)
        #expect(store.preset(id: ModularPanelPreset.comboBuiltInID, for: .macOS).gridColumns == 5)

        store.updateScreenClass(canvasWidth: 669, canvasHeight: 951)
        #expect(store.activeScreenClass == .expanded)
        #expect(store.preset(id: ModularPanelPreset.comboBuiltInID, for: .macOS).gridColumns == 8)
        #expect(store.preset(id: ModularPanelPreset.comboBuiltInID, for: .macOS).gridRows == 10)
        #expect(store.preset(id: ModularPanelPreset.comboLandscapeBuiltInID, for: .macOS).gridColumns == 10)
        #expect(store.preset(id: ModularPanelPreset.comboLandscapeBuiltInID, for: .macOS).gridRows == 7)

        let expandedCustom = store.createCustomPreset(name: "展开大屏台", orientation: .portrait, for: .macOS)
        #expect(expandedCustom.gridColumns == 8 && expandedCustom.gridRows == 10)
        #expect(store.customPresets(for: .macOS).count == 1)

        // Folding back to Duo cover display restores compact 5×12 without losing expanded custom panel.
        store.updateScreenClass(canvasWidth: 466, canvasHeight: 678)
        #expect(store.activeScreenClass == .compact)
        #expect(store.preset(id: ModularPanelPreset.comboBuiltInID, for: .macOS).gridColumns == 5)
        #expect(store.customPresets(for: .macOS).isEmpty)

        // Unfolding again brings back the saved expanded custom panel.
        store.updateScreenClass(canvasWidth: 669, canvasHeight: 951)
        #expect(store.customPresets(for: .macOS).count == 1)
    }

    @Test("Dedicated iPad, Android Tablet, and Android TV presets have breathing room, valid geometry, OS recommendation, and v2 built-in migration preserves custom panels")
    @MainActor
    func dedicatedDevicePresetsAndBuiltInMigration() throws {
        // OS -> recommended built-in preset mapping
        #expect(ModularPanelPreset.recommendedBuiltInPresetID(for: .iPadOS) == ModularPanelPreset.iPadBuiltInID)
        #expect(ModularPanelPreset.recommendedBuiltInPresetID(for: .androidTablet) == ModularPanelPreset.androidTabletBuiltInID)
        #expect(ModularPanelPreset.recommendedBuiltInPresetID(for: .androidTV) == ModularPanelPreset.androidTVBuiltInID)
        #expect(ModularPanelPreset.recommendedBuiltInPresetID(for: .macOS) == ModularPanelPreset.comboBuiltInID)
        #expect(ModularPanelPreset.recommendedBuiltInPresetID(for: .windows) == ModularPanelPreset.comboBuiltInID)

        for sc in ModularScreenClass.allCases {
            let expectedCols = (sc == .compact) ? 5 : 8
            let expectedRows = (sc == .compact) ? 12 : 10
            let allPortrait = [
                ModularPanelPreset.defaultComboPreset(for: .macOS, screenClass: sc),
                ModularPanelPreset.defaultAirMousePreset(for: .macOS, screenClass: sc),
                ModularPanelPreset.defaultIPadPreset(screenClass: sc),
                ModularPanelPreset.defaultAndroidTabletPreset(screenClass: sc),
                ModularPanelPreset.defaultAndroidTVPreset(screenClass: sc)
            ]
            for preset in allPortrait {
                #expect(preset.gridColumns == expectedCols && preset.gridRows == expectedRows)
                #expect(preset.effectiveOrientationLock == .portrait)
                #expect(preset.widget(atRow: preset.customizeRow, col: preset.customizeCol) == nil)
                // Every redesigned preset intentionally leaves breathing room (not crammed 100% full).
                #expect(!preset.emptyCells().isEmpty)
                for i in 0..<preset.widgets.count {
                    let w = preset.widgets[i]
                    #expect(preset.isValidRect(row: w.row, col: w.col, colSpan: w.colSpan, rowSpan: w.rowSpan))
                    for j in (i + 1)..<preset.widgets.count {
                        #expect(!w.overlaps(preset.widgets[j]))
                    }
                }
            }

            // Android TV remote has no trackpad, features a huge multi-cell OK/Return center button & Back/Home.
            let tv = ModularPanelPreset.defaultAndroidTVPreset(screenClass: sc)
            #expect(!tv.hasTrackpadWidget)
            let okKey = try #require(tv.widgets.first { $0.item == .plainKey(HIDKeyCode.return.rawValue) })
            #expect(okKey.colSpan >= 3 && okKey.rowSpan >= 2)
            #expect(tv.widgets.contains { $0.item == .shortcut(.navigateBack) })
            #expect(tv.widgets.contains { $0.item == .shortcut(.home) })
        }

        // Built-in v2 migration refreshes old cached built-in defaults while preserving user custom panels.
        let suite = "test.open.v2.migration.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let oldBuiltIn = ModularPanelPreset(
            id: ModularPanelPreset.comboBuiltInID,
            name: "旧版键鼠一体",
            isBuiltIn: true,
            widgets: [ModularWidgetPlacement(item: .interactive(.trackpad), row: 0, col: 0, colSpan: 5, rowSpan: 4)]
        )
        let userCustom = ModularPanelPreset(
            id: "custom.keep-me",
            name: "我的剪辑台",
            isBuiltIn: false,
            widgets: [ModularWidgetPlacement(item: .shortcut(.copy), row: 0, col: 0)]
        )
        let storageKey = "settings.modularPanels.v1.macOS"
        defaults.set(try JSONEncoder().encode([oldBuiltIn, userCustom]), forKey: storageKey)
        // Simulate pre-v2 install (no builtInRev stored -> 0 < 2)
        let store = ModularPanelStore(defaults: defaults)
        let migrated = store.presets(for: .macOS)
        #expect(migrated.first(where: { $0.id == ModularPanelPreset.comboBuiltInID })?.widgets.first?.rowSpan == 7)
        #expect(migrated.contains(where: { $0.id == ModularPanelPreset.androidTVBuiltInID }))
        #expect(migrated.contains(where: { $0.id == ModularPanelPreset.iPadBuiltInID }))
        #expect(migrated.contains(where: { $0.id == ModularPanelPreset.androidTabletBuiltInID }))
        #expect(migrated.first(where: { $0.id == "custom.keep-me" })?.name == "我的剪辑台")

        // Built-in modification detection + single & global factory reset (preserving user custom panels).
        #expect(!store.isBuiltInPresetModified(id: ModularPanelPreset.comboBuiltInID, for: .macOS))
        store.updatePreset(id: ModularPanelPreset.comboBuiltInID, for: .macOS) { preset in
            _ = preset.insert(.shortcut(.screenshot), atRow: 9, col: 1)
        }
        #expect(store.isBuiltInPresetModified(id: ModularPanelPreset.comboBuiltInID, for: .macOS))
        store.resetBuiltInPreset(id: ModularPanelPreset.comboBuiltInID, for: .macOS)
        #expect(!store.isBuiltInPresetModified(id: ModularPanelPreset.comboBuiltInID, for: .macOS))

        store.updatePreset(id: ModularPanelPreset.androidTVBuiltInID, for: .androidTV) { preset in
            preset.radarSwipes[.up] = .none
        }
        #expect(store.isBuiltInPresetModified(id: ModularPanelPreset.androidTVBuiltInID, for: .androidTV))
        store.resetAllBuiltInPresets()
        #expect(!store.isBuiltInPresetModified(id: ModularPanelPreset.androidTVBuiltInID, for: .androidTV))
        #expect(store.customPresets(for: .macOS).first?.id == "custom.keep-me")

        // Regression guard: reading presets during SwiftUI body evaluation must never write to UserDefaults.
        let cleanSuite = "test.open.readonly.presets.\(UUID().uuidString)"
        let cleanDefaults = UserDefaults(suiteName: cleanSuite)!
        defer { cleanDefaults.removePersistentDomain(forName: cleanSuite) }
        let readOnlyStore = ModularPanelStore(defaults: cleanDefaults)
        var didChangeCount = 0
        let token = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: cleanDefaults,
            queue: nil
        ) { _ in
            didChangeCount += 1
        }
        defer { NotificationCenter.default.removeObserver(token) }
        for os in HostDeviceType.allCases {
            _ = readOnlyStore.presets(for: os)
            _ = readOnlyStore.preset(id: ModularPanelPreset.comboBuiltInID, for: os)
            _ = readOnlyStore.isBuiltInPresetModified(id: ModularPanelPreset.comboBuiltInID, for: os)
        }
        #expect(didChangeCount == 0)
    }
}
