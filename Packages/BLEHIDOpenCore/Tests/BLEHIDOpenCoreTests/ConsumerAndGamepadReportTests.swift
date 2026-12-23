import Foundation
import Testing
@testable import BLEHIDOpenCore

@Suite("Consumer & Xbox 1914 Gamepad Reports")
struct ConsumerAndGamepadReportTests {
    @Test("Consumer report encodes 16-bit usage in little-endian")
    func consumerEncoding() {
        let playPause = ConsumerReport(usage: .playPause) // 0x00CD
        #expect(Array(playPause.encoded) == [0xCD, 0x00])

        let acHome = ConsumerReport(usage: .acHome) // 0x0223
        #expect(Array(acHome.encoded) == [0x23, 0x02])

        let appSelect = ConsumerReport(usage: .alAppSelect) // 0x01A2 -> Linux KEY_APPSELECT -> Android KEYCODE_APP_SWITCH
        #expect(Array(appSelect.encoded) == [0xA2, 0x01])

        let globe = ConsumerReport(usage: .acKeyboardLayoutSelect) // 0x029D
        #expect(Array(globe.encoded) == [0x9D, 0x02])

        #expect(Array(ConsumerReport.released.encoded) == [0x00, 0x00])
    }

    @Test("Gamepad buttons match exact Xbox Series X 1914 sparse bitmask")
    func xbox1914ButtonBitmask() {
        #expect(GamepadButtons.south.rawValue == 0x0001)
        #expect(GamepadButtons.east.rawValue == 0x0002)
        #expect(GamepadButtons.west.rawValue == 0x0008)
        #expect(GamepadButtons.north.rawValue == 0x0010)
        #expect(GamepadButtons.leftShoulder.rawValue == 0x0040)
        #expect(GamepadButtons.rightShoulder.rawValue == 0x0080)
        #expect(GamepadButtons.select.rawValue == 0x0400)
        #expect(GamepadButtons.start.rawValue == 0x0800)
        #expect(GamepadButtons.home.rawValue == 0x1000)
        #expect(GamepadButtons.leftThumb.rawValue == 0x2000)
        #expect(GamepadButtons.rightThumb.rawValue == 0x4000)
    }

    @Test("Gamepad report encodes exact 16-byte Xbox 1914 wire layout")
    func gamepad16ByteWireFormat() {
        let neutralBytes = Array(GamepadReport.neutral.encoded)
        #expect(neutralBytes.count == 16)
        #expect(neutralBytes == [
            0x00, 0x80, // Left X = 0x8000
            0x00, 0x80, // Left Y = 0x8000
            0x00, 0x80, // Right X = 0x8000
            0x00, 0x80, // Right Y = 0x8000
            0x00, 0x00, // LT = 0
            0x00, 0x00, // RT = 0
            0x00,       // Hat = 0 (centered)
            0x00, 0x00, // Buttons = 0
            0x00        // Share = 0
        ])

        let active = GamepadReport(
            leftX: 0x0000,
            leftY: 0xFFFF,
            rightX: 0x8000,
            rightY: 0x4000,
            leftTrigger: 512,
            rightTrigger: 1023,
            hat: .downRight, // 4
            buttons: [.south, .west, .rightShoulder, .start, .leftThumb],
            sharePressed: true
        )
        // 0x0001 | 0x0008 | 0x0080 | 0x0800 | 0x2000 = 0x2889
        #expect(Array(active.encoded) == [
            0x00, 0x00, // LX = 0
            0xFF, 0xFF, // LY = 65535
            0x00, 0x80, // RX = 32768
            0x00, 0x40, // RY = 16384
            0x00, 0x02, // LT = 512 (0x0200)
            0xFF, 0x03, // RT = 1023 (0x03FF)
            0x04,       // Hat = downRight (4)
            0x89, 0x28, // Buttons = 0x2889 LE
            0x01        // Share = 1
        ])
    }

    @Test("Stick axis encodes [-1, 1] into 16-bit unsigned [0, 65535] centered at 0x8000, triggers into [0, 1023]")
    func axisAndTriggerScaling() {
        #expect(GamepadReport.encodeAxis(-1.0) == 0)
        #expect(GamepadReport.encodeAxis(0.0) == 0x8000)
        #expect(GamepadReport.encodeAxis(1.0) == 0xFFFF)
        #expect(GamepadReport.encodeAxis(.nan) == 0x8000)

        #expect(GamepadReport.encodeTrigger(-0.5) == 0)
        #expect(GamepadReport.encodeTrigger(0.0) == 0)
        #expect(GamepadReport.encodeTrigger(0.5) == 512)
        #expect(GamepadReport.encodeTrigger(1.0) == 1023)
        #expect(GamepadReport.encodeTrigger(2.0) == 1023)
        #expect(GamepadReport.encodeTrigger(.nan) == 0)
    }

    @Test("Hat switch maps 2D vectors to Xbox 1...8 clockwise compass values with 0 centered")
    func hatSwitchDirections() {
        #expect(GamepadHatDirection(dx: 0.0, dy: 0.0) == .centered)
        #expect(GamepadHatDirection(dx: 0.1, dy: 0.1) == .centered)
        #expect(GamepadHatDirection(dx: 0.0, dy: -1.0) == .up)
        #expect(GamepadHatDirection(dx: 0.7, dy: -0.7) == .upRight)
        #expect(GamepadHatDirection(dx: 1.0, dy: 0.0) == .right)
        #expect(GamepadHatDirection(dx: 0.7, dy: 0.7) == .downRight)
        #expect(GamepadHatDirection(dx: 0.0, dy: 1.0) == .down)
        #expect(GamepadHatDirection(dx: -0.7, dy: 0.7) == .downLeft)
        #expect(GamepadHatDirection(dx: -1.0, dy: 0.0) == .left)
        #expect(GamepadHatDirection(dx: -0.7, dy: -0.7) == .upLeft)
        #expect(GamepadHatDirection.centered.rawValue == 0)
        #expect(GamepadHatDirection.up.rawValue == 1)
        #expect(GamepadHatDirection.upLeft.rawValue == 8)
    }

    @Test("All HIDDeviceProfile report maps parse cleanly and Xbox Series X mode exposes Microsoft 045E:0B13 PnP ID")
    func allProfileReportMapsAndXboxIdentity() {
        for kind in HIDDeviceProfileKind.allCases {
            let profile = HIDDeviceProfile.make(for: kind)
            let bytes = Array(profile.reportMap)
            var depth = 0
            var index = 0
            var reportIDs: [UInt8] = []

            while index < bytes.count {
                let prefix = bytes[index]
                let sizeCode = prefix & 0x03
                let dataSize = sizeCode == 3 ? 4 : Int(sizeCode)
                let tag = prefix & 0xFC

                if tag == 0xA0 {
                    depth += 1
                } else if tag == 0xC0 {
                    depth -= 1
                    #expect(depth >= 0, "Profile \(kind) had unmatched End Collection at \(index)")
                } else if prefix == 0x85, index + 1 < bytes.count {
                    reportIDs.append(bytes[index + 1])
                }
                index += 1 + dataSize
            }

            #expect(index == bytes.count, "Profile \(kind) truncated at \(index)/\(bytes.count)")
            #expect(depth == 0, "Profile \(kind) left \(depth) open collections")
            #expect(!reportIDs.isEmpty)
        }

        let xbox = HIDDeviceProfile.make(for: .xboxSeriesXNative)
        #expect(xbox.pnpIDOverride == PnPIdentifier(vendorIDSource: 0x02, vendorID: 0x045E, productID: 0x0B13, productVersion: 0x0509))
        #expect(xbox.gamepadWireFormat == .xbox1914)
        #expect(xbox.gamepadInputReportID == 0x01)
        #expect(xbox.gamepadRumbleReportID == 0x03)
        #expect(xbox.reports.count == 2)

        let stdPad = HIDDeviceProfile.make(for: .gamepadOnly)
        #expect(stdPad.gamepadWireFormat == .sdlStandard)
        #expect(stdPad.gamepadInputReportID == 0x01)
        #expect(stdPad.gamepadRumbleReportID == 0x03)
        #expect(stdPad.reports.count == 2)

        let universal = HIDDeviceProfile.make(for: .universalComposite)
        #expect(universal.capabilities == .keyboardMouseAndMedia)
        #expect(universal.absoluteMouseInputReportID == nil)
        #expect(universal.gamepadInputReportID == nil)
        #expect(universal.reports.count == 4)

        let desktopPro = HIDDeviceProfile.make(for: .desktopProComposite)
        #expect(desktopPro.capabilities == .all)
        #expect(desktopPro.gamepadWireFormat == .sdlStandard)
        #expect(desktopPro.absoluteMouseInputReportID == HIDReportID.absoluteMouse.rawValue)
        #expect(desktopPro.reports.count == 7)
    }

    @Test("SDL3 Standard Gamepad report encodes 15 bytes with contiguous SDL_GamepadButton 0..15, mirrored D-Pad, and 6 Rx/Ry axes")
    func sdlStandard15ByteWireFormat() {
        let neutralBytes = Array(GamepadReport.neutral.encodedSDLStandard)
        #expect(neutralBytes.count == 15)
        #expect(neutralBytes == [
            0x00, 0x80, // Axis 0: Left X = 0x8000
            0x00, 0x80, // Axis 1: Left Y = 0x8000
            0x00, 0x80, // Axis 2: Right X = 0x8000
            0x00, 0x80, // Axis 3: Right Y = 0x8000
            0x00, 0x00, // Axis 4: Rx (LT/ZL) = 0
            0x00, 0x00, // Axis 5: Ry (RT/ZR) = 0
            0x00,       // Hat = 0 (centered)
            0x00, 0x00  // Buttons 0..15 = 0
        ])

        // Press Switch A (.east -> bit 1), Switch X (.north -> bit 3), Minus (.select -> bit 4),
        // L (.leftShoulder -> bit 9), D-Pad UpRight (hat=2 -> bits 11 & 14), Capture (share -> bit 15),
        // full LT (1023 -> 65535), zero RT.
        let active = GamepadReport(
            leftX: 0x0000,
            leftY: 0xFFFF,
            rightX: 0x8000,
            rightY: 0x4000,
            leftTrigger: 1023,
            rightTrigger: 0,
            hat: .upRight,
            buttons: [.east, .north, .select, .leftShoulder],
            sharePressed: true
        )
        // bits: 1(0x0002) | 3(0x0008) | 4(0x0010) | 9(0x0200) | 11(0x0800) | 14(0x4000) | 15(0x8000) = 0xCA1A
        #expect(Array(active.encodedSDLStandard) == [
            0x00, 0x00, // LX = 0
            0xFF, 0xFF, // LY = 65535
            0x00, 0x80, // RX = 32768
            0x00, 0x40, // RY = 16384
            0xFF, 0xFF, // Rx (LT/ZL) = 65535
            0x00, 0x00, // Ry (RT/ZR) = 0
            0x02,       // Hat = upRight (2)
            0x1A, 0xCA  // Buttons = 0xCA1A LE
        ])
    }

    @Test("Parses 8-byte Xbox PID Set Effect rumble output report")
    func xbox8ByteRumbleParsing() {
        // enableMask = 0x0F (all actuators), LT=0, RT=0, weak=50%, strong=100%, duration=30 (300ms), delay=0, loop=0
        let packet = Data([0x0F, 0, 0, 50, 100, 30, 0, 0])
        let cmd = GamepadRumbleCommand(data: packet)
        #expect(cmd?.leftMotor == 255)
        #expect(cmd?.rightMotor == 127)
        #expect(cmd?.durationMilliseconds == 300)
        #expect(cmd?.isStopped == false)

        let stop = GamepadRumbleCommand(data: Data([0x00, 0, 0, 80, 80, 20, 0, 0]))
        #expect(stop?.isStopped == true)
    }

    @Test("ThumbstickClickCoordinator supports simultaneous L3/R3 press-and-drag, double-tap stick hold, and multi-finger steering")
    func thumbstickClickCoordinatorSemantics() {
        var coord = ThumbstickClickCoordinator()
        #expect(!coord.isClickPressed)
        #expect(coord.effectiveVector == .zero)

        // 1. Pressing L3/R3 button without crossing drag threshold keeps stick centered while click is held.
        coord.beginButtonPress()
        #expect(coord.isClickPressed)
        coord.updateButtonDrag(dx: 3, dy: 2, radius: 40)
        #expect(coord.effectiveVector == .zero)

        // 2. Dragging past threshold on L3/R3 steers the stick 360° while keeping L3/R3 held!
        coord.updateButtonDrag(dx: 40, dy: 0, radius: 40)
        #expect(coord.isClickPressed)
        #expect(coord.effectiveVector == .init(x: 1, y: 0))
        coord.updateButtonDrag(dx: 100, dy: 100, radius: 40)
        let diag = coord.effectiveVector
        #expect(abs(hypot(diag.x, diag.y) - 1.0) < 0.0001)

        // 3. Releasing button resets both stick vector and click cleanly.
        coord.endButtonPress()
        #expect(!coord.isClickPressed)
        #expect(coord.effectiveVector == .zero)

        // 4. Multi-touch: holding L3 button while steering stick with another finger gives stick priority
        //    and keeps L3 pressed until both sources release.
        coord.beginButtonPress()
        coord.updateStick(x: -0.5, y: 0.75, active: true)
        #expect(coord.isClickPressed)
        #expect(coord.effectiveVector == .init(x: -0.5, y: 0.75))
        coord.updateStick(x: 0, y: 0, active: false)
        #expect(coord.isClickPressed)
        #expect(coord.effectiveVector == .zero)
        coord.endButtonPress()
        #expect(!coord.isClickPressed)

        // 5. Stick double-tap-and-hold keeps click pressed while steering, then resets cleanly.
        coord.setStickClickHeld(true)
        coord.updateStick(x: 0.25, y: -1.0, active: true)
        #expect(coord.isClickPressed)
        #expect(coord.effectiveVector == .init(x: 0.25, y: -1.0))
        coord.reset()
        #expect(!coord.isClickPressed)
        #expect(coord.effectiveVector == .zero)
    }

    @Test("Queue replaces adjacent analog gamepad samples but preserves button and share transitions")
    func gamepadQueueSemantics() {
        var queue = ReportNotificationQueue()
        let stick1 = GamepadReport(leftX: 0x4000, leftY: 0x8000, buttons: .south)
        let stick2 = GamepadReport(leftX: 0xC000, leftY: 0x2000, buttons: .south)
        let sharePress = GamepadReport(leftX: 0xC000, leftY: 0x2000, buttons: .south, sharePressed: true)

        queue.enqueue(.gamepad(report: stick1, coalesceable: true))
        queue.enqueue(.gamepad(report: stick2, coalesceable: true))
        queue.enqueue(.gamepad(report: sharePress, coalesceable: false))
        queue.enqueue(.consumer(ConsumerReport(usage: .volumeUp)))
        queue.enqueue(.consumer(.released))

        #expect(queue.count == 4)
        #expect(queue.popFirst() == .gamepad(report: stick2, coalesceable: true))
        #expect(queue.popFirst() == .gamepad(report: sharePress, coalesceable: false))
        #expect(queue.popFirst() == .consumer(ConsumerReport(usage: .volumeUp)))
        #expect(queue.popFirst() == .consumer(.released))
    }
}
