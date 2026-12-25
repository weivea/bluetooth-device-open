import Foundation
import Testing
@testable import BLEHIDOpenCore

@Suite("Keyboard Report & US Layout")
struct KeyboardReportTests {
    @Test("Encodes 8-byte 6KRO report with deduplication and 6-key limit")
    func encodingAndRolloverLimit() {
        let report = KeyboardReport(
            modifiers: [.leftControl, .leftShift],
            keyCodes: [.a, .b, .a, .c, .d, .e, .f, .g]
        )
        #expect(report.keyCodes == [.a, .b, .c, .d, .e, .f])
        #expect(Array(report.encoded) == [
            0x03, // LeftCtrl (1) | LeftShift (2)
            0x00, // Reserved
            HIDKeyCode.a.rawValue,
            HIDKeyCode.b.rawValue,
            HIDKeyCode.c.rawValue,
            HIDKeyCode.d.rawValue,
            HIDKeyCode.e.rawValue,
            HIDKeyCode.f.rawValue
        ])
    }

    @Test("Maps printable US ASCII characters including shifted symbols")
    func usAsciiMapping() {
        let lowerA = USKeyboardLayout.keyStroke(for: "a")
        #expect(lowerA?.keyCode == .a)
        #expect(lowerA?.modifiers == [])

        let upperZ = USKeyboardLayout.keyStroke(for: "Z")
        #expect(upperZ?.keyCode == .z)
        #expect(upperZ?.modifiers == .leftShift)

        let atSign = USKeyboardLayout.keyStroke(for: "@")
        #expect(atSign?.keyCode == .digit2)
        #expect(atSign?.modifiers == .leftShift)

        let newline = USKeyboardLayout.keyStroke(for: "\n")
        #expect(newline?.keyCode == .return)
        #expect(newline?.modifiers == [])

        #expect(USKeyboardLayout.keyStroke(for: "中") == nil)
    }

    @Test("Masks LED state to 5 standard HID LED bits")
    func ledStateMask() {
        let leds = KeyboardLEDState(rawValue: 0xFF)
        #expect(leds.rawValue == 0x1F)
        #expect(leds.contains(.capsLock))
        #expect(leds.contains(.numLock))
        #expect(leds.contains(.scrollLock))
    }

    @Test("All 95 printable US ASCII characters and whitespace map cleanly to valid USB HID 0x07 keycodes")
    func exhaustivePrintableASCIIMapping() {
        for scalarValue in 0x20...0x7E {
            let scalar = UnicodeScalar(scalarValue)!
            let ch = Character(scalar)
            let stroke = USKeyboardLayout.keyStroke(for: ch)
            #expect(stroke != nil, "Missing USKeyboardLayout mapping for ASCII '\(ch)' (0x\(String(scalarValue, radix: 16)))")
            if let stroke {
                #expect(stroke.keyCode.rawValue >= 0x04 && stroke.keyCode.rawValue <= 0x38)
            }
        }

        // Verify all keycaps exposed on PhysicalKeyboardView match USB HID Usage Table 1.12 exact hex codes
        #expect(HIDKeyCode.a.rawValue == 0x04)
        #expect(HIDKeyCode.z.rawValue == 0x1D)
        #expect(HIDKeyCode.digit1.rawValue == 0x1E)
        #expect(HIDKeyCode.digit0.rawValue == 0x27)
        #expect(HIDKeyCode.return.rawValue == 0x28)
        #expect(HIDKeyCode.escape.rawValue == 0x29)
        #expect(HIDKeyCode.backspace.rawValue == 0x2A)
        #expect(HIDKeyCode.tab.rawValue == 0x2B)
        #expect(HIDKeyCode.space.rawValue == 0x2C)
        #expect(HIDKeyCode.minus.rawValue == 0x2D)
        #expect(HIDKeyCode.equal.rawValue == 0x2E)
        #expect(HIDKeyCode.leftBracket.rawValue == 0x2F)
        #expect(HIDKeyCode.rightBracket.rawValue == 0x30)
        #expect(HIDKeyCode.backslash.rawValue == 0x31)
        #expect(HIDKeyCode.semicolon.rawValue == 0x33)
        #expect(HIDKeyCode.quote.rawValue == 0x34)
        #expect(HIDKeyCode.grave.rawValue == 0x35)
        #expect(HIDKeyCode.comma.rawValue == 0x36)
        #expect(HIDKeyCode.period.rawValue == 0x37)
        #expect(HIDKeyCode.slash.rawValue == 0x38)
        #expect(HIDKeyCode.capsLock.rawValue == 0x39)
        #expect(HIDKeyCode.f1.rawValue == 0x3A)
        #expect(HIDKeyCode.f12.rawValue == 0x45)
        #expect(HIDKeyCode.home.rawValue == 0x4A)
        #expect(HIDKeyCode.pageUp.rawValue == 0x4B)
        #expect(HIDKeyCode.forwardDelete.rawValue == 0x4C)
        #expect(HIDKeyCode.end.rawValue == 0x4D)
        #expect(HIDKeyCode.pageDown.rawValue == 0x4E)
        #expect(HIDKeyCode.rightArrow.rawValue == 0x4F)
        #expect(HIDKeyCode.leftArrow.rawValue == 0x50)
        #expect(HIDKeyCode.downArrow.rawValue == 0x51)
        #expect(HIDKeyCode.upArrow.rawValue == 0x52)
    }

    @Test("Key press sequence holds Caps Lock >= 200ms for macOS, adds modifier preamble, and preserves locked modifiers")
    @MainActor
    func keyPressSequenceTimingAndModifierRetention() {
        // 1. Caps Lock holds >= 200ms so macOS accidental-press delay filter accepts it
        let capsSteps = HIDDeviceController.buildKeyPressSequence(
            keyCode: .capsLock,
            combinedModifiers: [],
            restingModifiers: []
        )
        #expect(capsSteps.count == 2)
        #expect(capsSteps[0].report == KeyboardReport(keyCodes: [.capsLock]))
        #expect(capsSteps[0].holdNanoseconds >= 200_000_000)
        #expect(capsSteps[1].report == .released)

        // 2. One-shot modified shortcut (e.g., Cmd+C) sends BLE-interval-safe preamble, key+mod,
        //    key release while mod is still held, and finally modifier release so iPadOS/macOS never drop the chord.
        let cmdCSteps = HIDDeviceController.buildKeyPressSequence(
            keyCode: .c,
            combinedModifiers: [.leftGUI],
            restingModifiers: []
        )
        #expect(cmdCSteps.count == 4)
        #expect(cmdCSteps[0].report == KeyboardReport(modifiers: [.leftGUI], keyCodes: []))
        #expect(cmdCSteps[0].holdNanoseconds >= 35_000_000)
        #expect(cmdCSteps[1].report == KeyboardReport(modifiers: [.leftGUI], keyCodes: [.c]))
        #expect(cmdCSteps[1].holdNanoseconds >= 35_000_000)
        #expect(cmdCSteps[2].report == KeyboardReport(modifiers: [.leftGUI], keyCodes: []))
        #expect(cmdCSteps[3].report == .released)

        // 3. Locked modifier (e.g., locked Cmd + Tab for App Switcher) keeps Cmd held after Tab releases!
        let lockedCmdTab = HIDDeviceController.buildKeyPressSequence(
            keyCode: .tab,
            combinedModifiers: [.leftGUI],
            restingModifiers: [.leftGUI]
        )
        #expect(lockedCmdTab.count == 2)
        #expect(lockedCmdTab[0].report == KeyboardReport(modifiers: [.leftGUI], keyCodes: [.tab]))
        #expect(lockedCmdTab[1].report == KeyboardReport(modifiers: [.leftGUI], keyCodes: []))
    }

    @Test("Momentary held modifiers stay active while pressed, combine cleanly, and release without sticking")
    @MainActor
    func momentaryHeldModifiersStateLifecycle() {
        let controller = HIDDeviceController()
        #expect(controller.heldModifiers.isEmpty)
        #expect(controller.effectiveModifiers.isEmpty)

        controller.setHeldModifier(.leftShift, pressed: true)
        #expect(controller.heldModifiers == [.leftShift])
        #expect(controller.effectiveModifiers == [.leftShift])

        // Holding a second modifier simultaneously combines both modifiers
        controller.setHeldModifier(.leftGUI, pressed: true)
        #expect(controller.heldModifiers == [.leftShift, .leftGUI])
        #expect(controller.effectiveModifiers == [.leftShift, .leftGUI])

        // Pressing a key while held does not clear heldModifiers
        controller.pressKey(.a)
        #expect(controller.heldModifiers == [.leftShift, .leftGUI])

        // Releasing Shift leaves Cmd held; releasing Cmd clears everything
        controller.setHeldModifier(.leftShift, pressed: false)
        #expect(controller.heldModifiers == [.leftGUI])
        controller.setHeldModifier(.leftGUI, pressed: false)
        #expect(controller.heldModifiers.isEmpty)
        #expect(controller.effectiveModifiers.isEmpty)

        // releaseAllKeys clears held modifiers as a safety guard
        controller.setHeldModifier(.leftControl, pressed: true)
        controller.releaseAllKeys()
        #expect(controller.heldModifiers.isEmpty)
        #expect(controller.effectiveModifiers.isEmpty)
    }

    @Test("Task switcher holds Command while active and always releases cleanly on confirm, cancel, or reset")
    @MainActor
    func taskSwitcherLifecycle() {
        let controller = HIDDeviceController()
        #expect(controller.isTaskSwitcherActive == false)

        controller.triggerOrStepTaskSwitcher()
        #expect(controller.isTaskSwitcherActive == true)
        #expect(controller.heldModifiers == [.leftGUI])

        // Stepping forward and backward both keep only Command held (Shift is transient)
        controller.triggerOrStepTaskSwitcher()
        #expect(controller.isTaskSwitcherActive == true)
        #expect(controller.heldModifiers == [.leftGUI])

        controller.triggerOrStepTaskSwitcher(backward: true)
        #expect(controller.isTaskSwitcherActive == true)
        #expect(controller.heldModifiers == [.leftGUI])

        // Confirming releases Command and clears active state
        controller.confirmTaskSwitcher()
        #expect(controller.isTaskSwitcherActive == false)
        #expect(controller.heldModifiers.isEmpty)

        // Cancelling also releases Command cleanly
        controller.triggerOrStepTaskSwitcher()
        #expect(controller.isTaskSwitcherActive == true)
        controller.cancelTaskSwitcher()
        #expect(controller.isTaskSwitcherActive == false)
        #expect(controller.heldModifiers.isEmpty)

        // Android tablet uses Alt+Tab task switcher and remembers the active modifier on confirm/cancel
        controller.triggerOrStepTaskSwitcher(modifier: .leftAlt, backward: false)
        #expect(controller.isTaskSwitcherActive == true)
        #expect(controller.heldModifiers == [.leftAlt])
        controller.triggerOrStepTaskSwitcher(backward: true)
        #expect(controller.heldModifiers == [.leftAlt])
        controller.confirmTaskSwitcher()
        #expect(controller.isTaskSwitcherActive == false)
        #expect(controller.heldModifiers.isEmpty)
    }

    @Test("HIDLiveKeyboardComposer merges physical modifiers, 6KRO keys, and shortcut chords without losing held state")
    func liveKeyboardComposerMerging() {
        var composer = HIDLiveKeyboardComposer()
        let tMod = UUID()
        let tKey = UUID()
        let tShortcut = UUID()

        composer.tokenModifierHolds.append(.init(token: tMod, modifiers: .leftShift))
        composer.tokenKeyHolds.append(.init(token: tKey, keyCode: .w))
        composer.shortcutHolds.append(.init(token: tShortcut, keyCode: .z, modifiers: .leftGUI, phase: .modifierPreHold))

        #expect(composer.composedReport() == KeyboardReport(modifiers: [.leftShift, .leftGUI], keyCodes: [.w]))

        composer.shortcutHolds[0].phase = .keyDown
        #expect(composer.composedReport() == KeyboardReport(modifiers: [.leftShift, .leftGUI], keyCodes: [.w, .z]))

        composer.shortcutHolds[0].phase = .modifierPostHold
        #expect(composer.composedReport() == KeyboardReport(modifiers: [.leftShift, .leftGUI], keyCodes: [.w]))

        composer.shortcutHolds.removeAll()
        #expect(composer.composedReport() == KeyboardReport(modifiers: [.leftShift], keyCodes: [.w]))
    }

    @Test("All keyboard/HID-mappable items resolve to HIDHoldAction across every OS while preserving iPadOS switcher & Android Meta+Tab invariants")
    func holdActionMappingsAcrossOS() {
        for os in HostDeviceType.allCases {
            for action in ComboShortcutAction.allCases {
                let mapped = action.holdAction(for: os)
                if os == .iPadOS && action == .appSwitch {
                    #expect(mapped == nil)
                } else {
                    #expect(mapped != nil, "Missing holdAction for \(action) on \(os)")
                }
            }
            for presenter in ModularPresenterAction.allCases {
                let mapped = ModularPanelItem.presenter(presenter).holdAction(for: os)
                #expect(mapped == presenter.holdAction(for: os))
            }
            for media in ComboMediaAction.allCases {
                #expect(ModularPanelItem.media(media).holdAction(for: os) == .consumer(media.consumerUsage))
                #expect(ComboBarItem.media(media).holdAction(for: os) == .consumer(media.consumerUsage))
            }
            #expect(ModularPanelItem.plainFn.holdAction(for: os) == .consumer(.acKeyboardLayoutSelect))
            #expect(ModularPanelItem.plainKey(HIDKeyCode.space.rawValue).holdAction(for: os) == .key(.space))
            #expect(ModularPanelItem.plainModifier(KeyboardModifiers.leftControl.rawValue).holdAction(for: os) == .modifier(.leftControl))

            // Special app-level modules and interactive/console widgets are NOT keyboard hold actions
            #expect(ModularPanelItem.module(.fullKeyboard).holdAction(for: os) == nil)
            #expect(ModularPanelItem.module(.openDevices).holdAction(for: os) == nil)
            #expect(ModularPanelItem.interactive(.trackpad).holdAction(for: os) == nil)
            #expect(ModularPanelItem.gamepad(.xboxController).holdAction(for: os) == nil)
            #expect(ComboBarItem.openKeyboard.holdAction(for: os) == nil)
            #expect(ComboBarItem.customModule(.openDevices).holdAction(for: os) == nil)
        }

        // Cross-OS protocol invariants
        #expect(ComboShortcutAction.appSwitch.holdAction(for: .androidTablet) == .shortcut(keyCode: .tab, modifiers: .leftGUI))
        #expect(ComboShortcutAction.showDesktop.holdAction(for: .macOS) == .key(.f11))
        #expect(ComboShortcutAction.navigateBack.holdAction(for: .androidTablet) == .consumer(.acBack))
        #expect(ComboShortcutAction.switchInputMethod.holdAction(for: .macOS) == .shortcut(keyCode: .space, modifiers: .leftControl))
        #expect(ModularPresenterAction.startPresentation.holdAction(for: .macOS) == .shortcut(keyCode: .p, modifiers: [.leftGUI, .leftAlt]))
        #expect(ModularPresenterAction.startPresentation.holdAction(for: .windows) == .key(.f5))
    }

    @Test("beginHoldAction / endHoldAction holds single keys, Fn/Consumer, and shortcut chords while pressed and preserves BLE-safe pacing on quick taps")
    @MainActor
    func holdActionWireLifecycleForKeysChordsAndConsumer() async throws {
        func waitUntil(timeoutNanoseconds: UInt64 = 1_500_000_000, condition: () -> Bool) async -> Bool {
            let deadline = DispatchTime.now().uptimeNanoseconds + timeoutNanoseconds
            while !condition() {
                if DispatchTime.now().uptimeNanoseconds >= deadline {
                    return false
                }
                try? await Task.sleep(nanoseconds: 5_000_000)
            }
            return true
        }

        let controller = HIDDeviceController()
        controller.keystrokePacingNanoseconds = 8_000_000
        controller.shortcutModifierPreHoldNanoseconds = 15_000_000
        controller.shortcutMinKeyHoldNanoseconds = 15_000_000
        controller.shortcutModifierPostReleaseNanoseconds = 15_000_000
        controller.consumerMinHoldNanoseconds = 20_000_000
        controller.capsLockMinHoldNanoseconds = 35_000_000

        var keyboardReports: [KeyboardReport] = []
        var consumerReports: [ConsumerReport] = []
        controller.keyboardReportSink = { keyboardReports.append($0) }
        controller.consumerReportSink = { consumerReports.append($0) }

        // 1. Long hold of a shortcut chord (Ctrl+Space): stays held until release, then releases key -> modifier cleanly.
        let chordToken = controller.beginHoldAction(.shortcut(keyCode: .space, modifiers: .leftControl))
        #expect(chordToken != nil)
        #expect(keyboardReports.last == KeyboardReport(modifiers: [.leftControl], keyCodes: []))

        let reachedKeyDown = await waitUntil {
            keyboardReports.last == KeyboardReport(modifiers: [.leftControl], keyCodes: [.space])
        }
        #expect(reachedKeyDown)
        try await Task.sleep(nanoseconds: 35_000_000)
        #expect(keyboardReports.last == KeyboardReport(modifiers: [.leftControl], keyCodes: [.space]))
        #expect(controller.isHoldingAction(.shortcut(keyCode: .space, modifiers: .leftControl)))

        controller.endHoldAction(chordToken)
        #expect(keyboardReports.last == KeyboardReport(modifiers: [.leftControl], keyCodes: []))
        let chordReleased = await waitUntil { keyboardReports.last == .released }
        #expect(chordReleased)

        // 2. Quick tap of a shortcut chord (released BEFORE pre-hold finishes) still delivers full 4-step BLE-safe sequence.
        keyboardReports.removeAll()
        let quickToken = controller.beginHoldAction(.shortcut(keyCode: .c, modifiers: .leftGUI))
        controller.endHoldAction(quickToken)
        let quickCompleted = await waitUntil { keyboardReports.count == 4 }
        #expect(quickCompleted)
        #expect(keyboardReports == [
            KeyboardReport(modifiers: [.leftGUI], keyCodes: []),
            KeyboardReport(modifiers: [.leftGUI], keyCodes: [.c]),
            KeyboardReport(modifiers: [.leftGUI], keyCodes: []),
            .released
        ])

        // 3. Consumer Fn/Globe hold stays down while pressed, releases immediately after holding past minHold;
        //    quick tap still enforces minHold before releasing.
        let fnToken = controller.beginHoldAction(.consumer(.acKeyboardLayoutSelect))
        #expect(controller.physicallyHeldConsumerUsage == .acKeyboardLayoutSelect)
        #expect(consumerReports.last == ConsumerReport(usage: .acKeyboardLayoutSelect))
        try await Task.sleep(nanoseconds: 35_000_000)
        controller.endHoldAction(fnToken)
        #expect(controller.physicallyHeldConsumerUsage == .none)
        #expect(consumerReports.last == .released)

        consumerReports.removeAll()
        let quickVolToken = controller.beginHoldAction(.consumer(.volumeUp))
        controller.endHoldAction(quickVolToken)
        #expect(consumerReports == [ConsumerReport(usage: .volumeUp)])
        let quickVolReleased = await waitUntil { consumerReports.count == 2 }
        #expect(quickVolReleased)
        #expect(consumerReports == [ConsumerReport(usage: .volumeUp), .released])

        // 4. Overlapping holds of the same key keep it down until the last finger lifts, and Caps Lock quick tap honors minHold.
        keyboardReports.removeAll()
        let a1 = controller.beginHoldAction(.key(.a))
        let a2 = controller.beginHoldAction(.key(.a))
        try await Task.sleep(nanoseconds: 15_000_000)
        controller.endHoldAction(a1)
        #expect(controller.physicallyHeldKeyCodes == [.a])
        controller.endHoldAction(a2)
        #expect(controller.physicallyHeldKeyCodes.isEmpty)
        #expect(keyboardReports.last == .released)

        keyboardReports.removeAll()
        let capsToken = controller.beginHoldAction(.key(.capsLock))
        controller.endHoldAction(capsToken)
        #expect(keyboardReports == [KeyboardReport(keyCodes: [.capsLock])])
        let capsReleased = await waitUntil { keyboardReports.count == 2 }
        #expect(capsReleased)
        #expect(keyboardReports == [KeyboardReport(keyCodes: [.capsLock]), .released])

        // 5. Backgrounding cancels any in-flight hold and leaves zero stuck keys or consumer usages.
        _ = controller.beginHoldAction(.shortcut(keyCode: .tab, modifiers: .leftGUI))
        _ = controller.beginHoldAction(.consumer(.acKeyboardLayoutSelect))
        controller.handleAppDidEnterBackground()
        #expect(controller.activeHeldActions.isEmpty)
        #expect(controller.physicallyHeldKeyCodes.isEmpty)
        #expect(controller.physicallyHeldConsumerUsage == .none)
        #expect(keyboardReports.last == .released)
        #expect(consumerReports.last == .released)
    }
}
