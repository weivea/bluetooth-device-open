import Testing
@testable import BLEHIDOpenCore

@Suite("Report Notification Queue")
struct ReportNotificationQueueTests {
    @Test("Replaces consecutive pure-motion mouse reports with the latest sample to prevent jump spikes")
    func replacesStaleMouseMotionWithLatest() {
        var queue = ReportNotificationQueue()
        queue.enqueue(.mouse(report: MouseReport(buttons: .left, deltaX: 10, deltaY: -5), coalesceable: true))
        queue.enqueue(.mouse(report: MouseReport(buttons: .left, deltaX: 12, deltaY: -3), coalesceable: true))

        #expect(queue.count == 1)
        #expect(
            queue.popFirst() == .mouse(
                report: MouseReport(buttons: .left, deltaX: 12, deltaY: -3),
                coalesceable: true
            )
        )
    }

    @Test("Never coalesces button click transitions or keyboard reports")
    func preservesDiscreteClickAndKeyOrder() {
        var queue = ReportNotificationQueue()
        let down = MouseReport(buttons: .left)
        let up = MouseReport(buttons: [])
        let move = MouseReport(buttons: [], deltaX: 4, deltaY: 2)

        queue.enqueue(.mouse(report: down, coalesceable: false))
        queue.enqueue(.mouse(report: up, coalesceable: false))
        queue.enqueue(.mouse(report: move, coalesceable: true))

        let keyDown = KeyboardReport(keyCodes: [.a])
        let keyUp = KeyboardReport.released
        queue.enqueue(.keyboard(keyDown))
        queue.enqueue(.keyboard(keyUp))

        #expect(queue.count == 5)
        #expect(queue.popFirst() == .mouse(report: down, coalesceable: false))
        #expect(queue.popFirst() == .mouse(report: up, coalesceable: false))
        #expect(queue.popFirst() == .mouse(report: move, coalesceable: true))
        #expect(queue.popFirst() == .keyboard(keyDown))
        #expect(queue.popFirst() == .keyboard(keyUp))
    }

    @Test("Supersedes queued battery notifications with latest value")
    func supersedesBatteryUpdates() {
        var queue = ReportNotificationQueue()
        queue.enqueue(.battery(90))
        queue.enqueue(.keyboard(.released))
        queue.enqueue(.battery(85))

        #expect(queue.count == 2)
        #expect(queue.popFirst() == .keyboard(.released))
        #expect(queue.popFirst() == .battery(85))
    }

    @Test("Overflow evicts oldest pure motion before discrete keyboard reports")
    func boundedCapacityPreservesDiscreteEvents() {
        var queue = ReportNotificationQueue(maxCapacity: 8)
        queue.enqueue(.mouse(report: MouseReport(deltaX: 1), coalesceable: true))
        for i in 0..<7 {
            queue.enqueue(.keyboard(KeyboardReport(keyCodes: i % 2 == 0 ? [.a] : [])))
        }
        #expect(queue.count == 8)

        // Adding a 9th discrete keyboard report should evict the pure-motion mouse sample first.
        queue.enqueue(.keyboard(KeyboardReport(keyCodes: [.b])))
        #expect(queue.count == 8)
        if case .keyboard = queue.peek() {
            // Expected: motion entry was evicted, oldest keyboard event is now front.
        } else {
            Issue.record("Expected oldest motion entry to be evicted before keyboard events")
        }
    }
}
