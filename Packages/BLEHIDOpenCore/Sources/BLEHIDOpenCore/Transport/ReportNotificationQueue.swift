import Foundation

/// Notification event buffered while CoreBluetooth's peripheral transmit queue is full.
public enum QueuedHIDNotification: Sendable, Equatable {
    case mouse(report: MouseReport, coalesceable: Bool)
    case absoluteMouse(report: AbsoluteMouseReport, coalesceable: Bool)
    case keyboard(KeyboardReport)
    case consumer(ConsumerReport)
    case gamepad(report: GamepadReport, coalesceable: Bool)
    case battery(UInt8)
}

/// Bounded FIFO notification queue with latest-wins replacement for continuous motion streams.
///
/// Invariants:
/// - Discrete transitions (keyboard, consumer media, mouse button clicks, gamepad button/hat changes)
///   are strictly FIFO and never dropped or overwritten, preventing lost clicks or stuck keys.
/// - Adjacent pure-motion mouse or analog-stick gamepad updates (`coalesceable == true`) with identical
///   discrete button state replace the previous queued sample with the latest one instead of summing,
///   avoiding giant jump spikes when BLE backpressure clears.
/// - Battery updates supersede older queued battery updates.
public struct ReportNotificationQueue: Sendable {
    public let maxCapacity: Int
    private var items: [QueuedHIDNotification] = []

    public init(maxCapacity: Int = 256) {
        self.maxCapacity = max(8, maxCapacity)
    }

    public var count: Int { items.count }
    public var isEmpty: Bool { items.isEmpty }

    public mutating func enqueue(_ notification: QueuedHIDNotification) {
        switch notification {
        case let .mouse(incoming, true):
            if let lastIndex = items.indices.last,
               case let .mouse(previous, true) = items[lastIndex],
               previous.buttons == incoming.buttons {
                items[lastIndex] = .mouse(report: incoming, coalesceable: true)
                return
            }
            appendBounded(notification)

        case let .absoluteMouse(incoming, true):
            if let lastIndex = items.indices.last,
               case .absoluteMouse(_, true) = items[lastIndex] {
                items[lastIndex] = .absoluteMouse(report: incoming, coalesceable: true)
                return
            }
            appendBounded(notification)

        case let .gamepad(incoming, true):
            if let lastIndex = items.indices.last,
               case let .gamepad(previous, true) = items[lastIndex],
               previous.buttons == incoming.buttons,
               previous.hat == incoming.hat,
               previous.sharePressed == incoming.sharePressed {
                items[lastIndex] = .gamepad(report: incoming, coalesceable: true)
                return
            }
            appendBounded(notification)

        case .battery:
            items.removeAll { item in
                if case .battery = item { return true }
                return false
            }
            appendBounded(notification)

        case .mouse(_, false), .absoluteMouse(_, false), .keyboard, .consumer, .gamepad(_, false):
            appendBounded(notification)
        }
    }

    public func peek() -> QueuedHIDNotification? {
        items.first
    }

    @discardableResult
    public mutating func popFirst() -> QueuedHIDNotification? {
        guard !items.isEmpty else { return nil }
        return items.removeFirst()
    }

    public mutating func prepend(_ notification: QueuedHIDNotification) {
        items.insert(notification, at: 0)
        if items.count > maxCapacity {
            trimOverflow()
        }
    }

    public mutating func removeAll() {
        items.removeAll()
    }

    private mutating func appendBounded(_ notification: QueuedHIDNotification) {
        if items.count >= maxCapacity {
            trimOverflow()
        }
        items.append(notification)
    }

    private mutating func trimOverflow() {
        // Prefer evicting the oldest continuous-motion sample before any discrete event.
        if let motionIndex = items.firstIndex(where: { item in
            switch item {
            case .mouse(_, true), .absoluteMouse(_, true), .gamepad(_, true): return true
            default: return false
            }
        }) {
            items.remove(at: motionIndex)
        } else if !items.isEmpty {
            items.removeFirst()
        }
    }
}
