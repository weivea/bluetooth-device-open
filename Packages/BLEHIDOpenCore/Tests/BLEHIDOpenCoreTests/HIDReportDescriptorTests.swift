import Foundation
import Testing
@testable import BLEHIDOpenCore

@Suite("HID Report Descriptor & Constants")
struct HIDReportDescriptorTests {
    @Test("Report Map balances Collection and End Collection tags")
    func collectionTagsAreBalanced() {
        let bytes = Array(HIDReportDescriptor.keyboardAndMouseReportMap)
        var depth = 0
        var index = 0
        var reportIDs: [UInt8] = []

        while index < bytes.count {
            let prefix = bytes[index]
            let sizeCode = prefix & 0x03
            let dataSize = sizeCode == 3 ? 4 : Int(sizeCode)
            let tag = prefix & 0xFC

            if tag == 0xA0 { // Main: Collection (0xA1)
                depth += 1
            } else if tag == 0xC0 { // Main: End Collection (0xC0)
                depth -= 1
                #expect(depth >= 0, "End Collection without matching Collection at index \(index)")
            } else if prefix == 0x85, index + 1 < bytes.count { // Global: Report ID
                reportIDs.append(bytes[index + 1])
            }

            index += 1 + dataSize
        }

        #expect(index == bytes.count, "Report Map ended mid-item")
        #expect(depth == 0, "Unclosed Collection items remaining: \(depth)")
        #expect(reportIDs == [2, 3, 1, 4])
    }

    @Test("Composite Report Maps declare Keyboard before Mouse so iPadOS enables system key commands")
    func compositeReportMapsPutKeyboardFirst() {
        let keyboardHeader: [UInt8] = [0x05, 0x01, 0x09, 0x06, 0xA1, 0x01]
        let mouseHeader: [UInt8] = [0x05, 0x01, 0x09, 0x02, 0xA1, 0x01]

        for map in [
            HIDReportDescriptor.keyboardAndMouseReportMap,
            HIDReportDescriptor.universalCompositeReportMap,
            HIDReportDescriptor.desktopProCompositeReportMap
        ] {
            let bytes = Array(map)
            #expect(bytes.starts(with: keyboardHeader))
            #expect(bytes.containsSlice(mouseHeader))
        }
    }

    @Test("Mouse descriptor declares standard 1:1 Wheel and AC Pan without Physical [-1, 1] truncation")
    func mouseDescriptorStandardScrollAndACPan() {
        let mouse = HIDReportDescriptor.mouse
        // Wheel (0x01/0x38) and Consumer AC Pan (0x0C/0x0238) are both declared as 1-count relative 8-bit inputs.
        #expect(mouse.containsSlice([0x09, 0x38, 0x95, 0x01, 0x81, 0x06]))
        #expect(mouse.containsSlice([0x05, 0x0C, 0x0A, 0x38, 0x02, 0x95, 0x01, 0x81, 0x06]))
        // Never set Physical Minimum (-1) / Physical Maximum (1) on Wheel or AC Pan: Windows
        // HidP_GetScaledUsageValue truncates +1...+126 to 0 while mapping -1...-127 to -1.
        #expect(!mouse.containsSlice([0x35, 0xFF]))
        #expect(!mouse.containsSlice([0x45, 0x01]))
        #expect(mouse.suffix(2) == [0xC0, 0xC0])
    }

    @Test("GATT UUIDs use canonical 128-bit strings while advertising uses 16-bit 1812")
    func gattUUIDFormats() {
        #expect(HIDUUID.hidService.uuidString == "00001812-0000-1000-8000-00805F9B34FB")
        #expect(HIDUUID.batteryService.uuidString == "0000180F-0000-1000-8000-00805F9B34FB")
        #expect(HIDUUID.deviceInformationService.uuidString == "0000180A-0000-1000-8000-00805F9B34FB")
        #expect(HIDUUID.reportMap.uuidString == "00002A4B-0000-1000-8000-00805F9B34FB")
        #expect(HIDUUID.advertisingHIDService.uuidString == "1812")
    }

    @Test("PnP ID and HID Information encode little-endian payloads")
    func metadataEncoding() {
        let pnp = PnPIdentifier(vendorIDSource: 0x02, vendorID: 0x1234, productID: 0xABCD, productVersion: 0x0210)
        #expect(Array(pnp.encoded) == [0x02, 0x34, 0x12, 0xCD, 0xAB, 0x10, 0x02])

        let hidInfo = HIDInformation(bcdHID: 0x0111, countryCode: 0x00, flags: 0x03)
        #expect(Array(hidInfo.encoded) == [0x11, 0x01, 0x00, 0x03])

        let ref = HIDReportReference(reportID: .keyboard, reportType: .input)
        #expect(Array(ref.encoded) == [0x02, 0x01])
    }
}

private extension Array where Element == UInt8 {
    func containsSlice(_ slice: [UInt8]) -> Bool {
        guard !slice.isEmpty, slice.count <= count else { return false }
        for start in 0...(count - slice.count) {
            if Array(self[start..<(start + slice.count)]) == slice {
                return true
            }
        }
        return false
    }
}
