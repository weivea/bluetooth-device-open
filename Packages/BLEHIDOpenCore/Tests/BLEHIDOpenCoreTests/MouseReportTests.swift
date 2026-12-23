import Foundation
import Testing
@testable import BLEHIDOpenCore

@Suite("Mouse Report Encoding")
struct MouseReportTests {
    @Test("Encodes 5-byte Report Protocol (with AC Pan) and 3-byte Boot Protocol payloads")
    func encodingAndBootFormat() {
        let report = MouseReport(buttons: [.left, .right], deltaX: 15, deltaY: -20, wheel: -3, pan: 7)
        #expect(Array(report.encoded) == [
            0x03,
            UInt8(bitPattern: Int8(15)),
            UInt8(bitPattern: Int8(-20)),
            UInt8(bitPattern: Int8(-3)),
            UInt8(bitPattern: Int8(7))
        ])
        #expect(Array(report.bootEncoded) == [
            0x03,
            UInt8(bitPattern: Int8(15)),
            UInt8(bitPattern: Int8(-20))
        ])
        #expect(MouseReport(pan: -1).hasMotion)
    }

    @Test("Clamps -128 and floating-point extremes to symmetric [-127, 127]")
    func deltaClamping() {
        let minReport = MouseReport(deltaX: .min, deltaY: .max, wheel: .min, pan: .min)
        #expect(minReport.deltaX == -127)
        #expect(minReport.deltaY == 127)
        #expect(minReport.wheel == -127)
        #expect(minReport.pan == -127)

        #expect(MouseReport.clampDelta(500.9) == 127)
        #expect(MouseReport.clampDelta(-500.9) == -127)
        #expect(MouseReport.clampDelta(.nan) == 0)
        #expect(MouseReport.clampDelta(.infinity) == 0)
        #expect(MouseReport.saturatingAdd(100, 50) == 127)
        #expect(MouseReport.saturatingAdd(-100, -50) == -127)
    }

    @Test("Masks out unused upper button bits")
    func buttonBitMask() {
        let buttons = MouseButtons(rawValue: 0xFF)
        #expect(buttons.rawValue == 0x07)
    }
}
