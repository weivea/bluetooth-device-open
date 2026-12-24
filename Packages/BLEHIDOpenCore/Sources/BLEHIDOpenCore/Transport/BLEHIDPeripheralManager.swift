import Combine
import CoreBluetooth
import Foundation
import os

public struct ConnectedHost: Identifiable, Sendable, Equatable {
    public let id: UUID
    public var subscribedCharacteristics: Set<String>
    public var subscribedInputReportIDs: Set<UInt8>
    public var hasReadReportMap: Bool
    public var isPaused: Bool
    public var connectedAt: Date

    public init(
        id: UUID,
        subscribedCharacteristics: Set<String> = [],
        subscribedInputReportIDs: Set<UInt8> = [],
        hasReadReportMap: Bool = false,
        isPaused: Bool = false,
        connectedAt: Date = Date()
    ) {
        self.id = id
        self.subscribedCharacteristics = subscribedCharacteristics
        self.subscribedInputReportIDs = subscribedInputReportIDs
        self.hasReadReportMap = hasReadReportMap
        self.isPaused = isPaused
        self.connectedAt = connectedAt
    }

    public var isSubscribedToHID: Bool {
        subscribedCharacteristics.contains(HIDUUID.report.uuidString)
            || subscribedCharacteristics.contains(HIDUUID.bootKeyboardInputReport.uuidString)
            || subscribedCharacteristics.contains(HIDUUID.bootMouseInputReport.uuidString)
    }

    public var isSubscribedToBoot: Bool {
        subscribedCharacteristics.contains(HIDUUID.bootKeyboardInputReport.uuidString)
            || subscribedCharacteristics.contains(HIDUUID.bootMouseInputReport.uuidString)
    }
}

/// Pure decision policy determining when a connected host is likely using a stale cached
/// GATT handle table (e.g. an iCloud-paired iPad/Mac switching between BLE HID apps on the
/// same iPhone where "Forget This Device" is unavailable) and needs a bounded Service Changed refresh.
public enum BLEStaleGATTCachePolicy {
    public static func shouldRefreshForSubscribedHost(
        enableWorkaround: Bool,
        hasReadReportMapInSession: Bool,
        hasAlreadyRefreshedHost: Bool,
        subscribedInputReportIDs: Set<UInt8>,
        expectedInputReportIDs: Set<UInt8>,
        isTriggeredByExplicitHostFocus: Bool
    ) -> Bool {
        guard enableWorkaround, !hasReadReportMapInSession, !hasAlreadyRefreshedHost else {
            return false
        }
        // Only trigger an automatic Service Changed when the host's subscriptions are visibly
        // incomplete/mismatched against our live profile. A healthy Windows host reconnecting
        // with a valid cached GATT table subscribes to every expected input report without
        // re-reading Report Map; emitting a mid-session Service Changed to it can disrupt mshidumdf.
        guard !expectedInputReportIDs.isEmpty else {
            return false
        }
        if !expectedInputReportIDs.isSubset(of: subscribedInputReportIDs) {
            return true
        }
        _ = isTriggeredByExplicitHostFocus
        return false
    }
}

/// Pure decision policy determining when `BLEHIDPeripheralManager` should emit a single
/// post-launch GATT Service Changed indication so bonded BLE HID hosts that silently reuse
/// cached CCCDs across iOS app restarts (notably Android `bta_hh_le` / ColorOS) re-discover
/// GATT services and re-subscribe to HID characteristics without disrupting healthy Windows hosts.
public enum BLEStartupServiceChangedPolicy {
    public static func shouldEmitStartupRefresh(
        enableWorkaround: Bool,
        hasEmittedForCurrentSession: Bool,
        focusedHostID: UUID?,
        knownHosts: [KnownHost],
        subscribedHostIDs: Set<UUID>,
        trackedHostIDs: Set<UUID> = []
    ) -> Bool {
        guard enableWorkaround, !hasEmittedForCurrentSession else {
            return false
        }
        let activeWindowsHostIDs = subscribedHostIDs.union(trackedHostIDs)
        let hasActiveWindowsHost = knownHosts.contains { host in
            activeWindowsHostIDs.contains(host.id) && host.deviceType == .windows
        }
        if hasActiveWindowsHost {
            return false
        }
        if let focusedHostID,
           let focusedHost = knownHosts.first(where: { $0.id == focusedHostID }),
           !subscribedHostIDs.contains(focusedHostID) {
            return focusedHost.deviceType != .windows
        }
        let hasUnsubscribedAndroidHost = knownHosts.contains { host in
            !subscribedHostIDs.contains(host.id)
                && (host.deviceType == .androidTablet || host.deviceType == .androidTV)
        }
        return hasUnsubscribedAndroidHost
    }
}

public struct BLEPeerWakeRecoveryStep: Equatable, Sendable {
    public let delayNanoseconds: UInt64
    public let ignoreCooldown: Bool

    public init(delayNanoseconds: UInt64, ignoreCooldown: Bool) {
        self.delayNanoseconds = delayNanoseconds
        self.ignoreCooldown = ignoreCooldown
    }
}

/// Pure policy determining the bounded GATT Service Changed retry schedule when a BLE peer
/// connects or exits suspend without subscribing to HID input reports (e.g., Android Pixel 7
/// waking from sleep and reusing cached CCCDs without re-writing 0x2902).
///
/// Strictly protects Windows `hidbthle.sys` / `mshidumdf` sessions from unsolicited Service Changed
/// indications (which cause `CM_PROB_FAILED_START` Code 10 / `0xC00000E5` if delivered while
/// Windows is enumerating or starting `BTHLEDevice\{00001812}`).
public enum BLEPeerWakeRecoveryPolicy {
    public static func retrySchedule(
        enableWorkaround: Bool,
        isSubscribedToHID: Bool,
        isExplicitConnect: Bool,
        isKnownHost: Bool,
        isWakeExitSuspend: Bool,
        hostDeviceType: HostDeviceType? = nil,
        hasActiveOrStartingWindowsHost: Bool
    ) -> [BLEPeerWakeRecoveryStep] {
        guard enableWorkaround, !isSubscribedToHID else { return [] }
        if !isExplicitConnect && !isKnownHost && !isWakeExitSuspend {
            return []
        }
        if isExplicitConnect {
            return [
                BLEPeerWakeRecoveryStep(delayNanoseconds: 600_000_000, ignoreCooldown: true),
                BLEPeerWakeRecoveryStep(delayNanoseconds: 2_500_000_000, ignoreCooldown: true)
            ]
        }
        if hostDeviceType == .windows || hasActiveOrStartingWindowsHost {
            return []
        }
        return [
            BLEPeerWakeRecoveryStep(
                delayNanoseconds: isWakeExitSuspend ? 800_000_000 : 1_000_000_000,
                ignoreCooldown: true
            ),
            BLEPeerWakeRecoveryStep(delayNanoseconds: 2_800_000_000, ignoreCooldown: true)
        ]
    }
}

/// Pure routing helper deciding which Boot Protocol subscribers should receive a report.
///
/// In Report Protocol (`protocolMode != 0x00`), hosts such as Android `bta_hh_le` subscribe to BOTH
/// Report (`0x2A4D`) and Boot (`0x2A22`/`0x2A33`) characteristics simultaneously. Mirroring reports
/// to Boot for a host already receiving Report causes partial-delivery backpressure loops (where
/// Report succeeds and Boot returns `false`, infinitely retrying the same Report packet and sticking
/// modifiers like `Alt+Tab`) and duplicate events. Only Boot-only subscribers or hosts in Boot Mode
/// (`protocolMode == 0x00`) should receive Boot characteristic notifications.
public enum HIDBootProtocolRouting {
    public static func bootRecipientIDs(
        bootSubscriberIDs: [UUID],
        reportRecipientIDs: Set<UUID>,
        protocolMode: UInt8
    ) -> [UUID] {
        if protocolMode == 0x00 {
            return bootSubscriberIDs
        }
        return bootSubscriberIDs.filter { !reportRecipientIDs.contains($0) }
    }
}

public struct DiagnosticEntry: Identifiable, Sendable, Equatable {
    public let id: UUID
    public let timestamp: Date
    public let category: String
    public let message: String

    public init(id: UUID = UUID(), timestamp: Date = Date(), category: String, message: String) {
        self.id = id
        self.timestamp = timestamp
        self.category = category
        self.message = message
    }
}

public enum BLEForegroundReconnectAction: Sendable, Equatable {
    case none
    case startPeripheral
    case installServices
    case startAdvertising
    case armWatchdogOnly
    case bounceAdvertisingAndWatchdog
}

/// Pure decision policy determining how `BLEHIDPeripheralManager` refreshes BLE HID advertising
/// when the app enters the foreground, working around iOS background overflow advertising degradation.
public enum BLEPeripheralReconnectPolicy {
    public static let recentAdvertisingStartGuardSeconds: TimeInterval = 1.0

    public static func decideForegroundAction(
        autoAdvertise: Bool,
        wasExplicitlyStoppedByUser: Bool,
        hasPeripheralManager: Bool,
        isBluetoothPoweredOn: Bool,
        isServiceReady: Bool,
        isAdvertising: Bool,
        hasActiveHost: Bool,
        secondsSinceLastAdvertisingStart: TimeInterval?
    ) -> BLEForegroundReconnectAction {
        guard autoAdvertise, !wasExplicitlyStoppedByUser else {
            return .none
        }
        guard hasPeripheralManager else {
            return .startPeripheral
        }
        guard isBluetoothPoweredOn else {
            return .none
        }
        guard isServiceReady else {
            return .installServices
        }
        if !hasActiveHost {
            if isAdvertising,
               let elapsed = secondsSinceLastAdvertisingStart,
               elapsed >= 0,
               elapsed < recentAdvertisingStartGuardSeconds {
                return .armWatchdogOnly
            }
            return .bounceAdvertisingAndWatchdog
        }
        // Even when one host (e.g. Mac/iPad) is already connected, keep foreground advertising
        // alive so additional paired hosts (e.g. Windows) can still discover & reconnect at any time.
        return isAdvertising ? .none : .startAdvertising
    }
}

/// Observed BLE / HOGP signals used to automatically infer a host's operating system
/// when the user has not explicitly locked a device type.
public struct HostDeviceSignals: Sendable, Equatable {
    public static let microsoftCompanyID: UInt16 = 0x0006
    public static let appleCompanyID: UInt16 = 0x004C

    public var name: String?
    public var isCompanionBeaconPeer: Bool
    public var manufacturerCompanyID: UInt16?
    public var exposesAppleServices: Bool
    public var subscribesToBootInReportMode: Bool
    public var isSubscribedToHID: Bool

    public init(
        name: String? = nil,
        isCompanionBeaconPeer: Bool = false,
        manufacturerCompanyID: UInt16? = nil,
        exposesAppleServices: Bool = false,
        subscribesToBootInReportMode: Bool = false,
        isSubscribedToHID: Bool = false
    ) {
        self.name = name
        self.isCompanionBeaconPeer = isCompanionBeaconPeer
        self.manufacturerCompanyID = manufacturerCompanyID
        self.exposesAppleServices = exposesAppleServices
        self.subscribesToBootInReportMode = subscribesToBootInReportMode
        self.isSubscribedToHID = isSubscribedToHID
    }

    /// Parses the 16-bit little-endian Bluetooth SIG Company Identifier from
    /// `CBAdvertisementDataManufacturerDataKey`.
    public static func manufacturerCompanyID(from manufacturerData: Data?) -> UInt16? {
        guard let data = manufacturerData, data.count >= 2 else { return nil }
        let lo = UInt16(data[data.startIndex])
        let hi = UInt16(data[data.startIndex + 1])
        return lo | (hi << 8)
    }
}

/// Target operating system / form factor of a connected Bluetooth host,
/// used to adapt trackpad gestures, scroll resolution, and shortcut mappings per host.
public enum HostDeviceType: String, CaseIterable, Identifiable, Sendable, Equatable, Codable {
    case macOS
    case iPadOS
    case windows
    case androidTablet
    case androidTV

    public var id: String { rawValue }

    /// Parses both current `HostDeviceType` raw values and legacy `ShortcutHostPlatform` values.
    public static func fromStoredRawValue(_ rawValue: String) -> HostDeviceType? {
        if let direct = HostDeviceType(rawValue: rawValue) {
            return direct
        }
        if rawValue == "windowsLinux" {
            return .windows
        }
        return nil
    }

    /// Best-effort inference of a host's device type from its Bluetooth or alias name.
    public static func infer(fromName name: String?) -> HostDeviceType? {
        guard let raw = name?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        let lower = raw.lowercased()
        let tokens = Set(lower.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init))
        if lower.contains("ipad") || lower.contains("iphone") || lower.contains("ipod") {
            return .iPadOS
        }
        if lower.contains("macbook") || lower.contains("imac") || lower.contains("mac mini")
            || lower.contains("mac studio") || lower.contains("mac pro") || lower.contains("macos") {
            return .macOS
        }
        if lower.contains("windows") || lower.contains("surface") || lower.contains("thinkpad")
            || lower.contains("thinkbook") || lower.contains("ideapad") || lower.contains("legion")
            || lower.contains("matebook") || lower.contains("magicbook") || lower.contains("zenbook")
            || lower.contains("vivobook") || lower.contains("elitebook") || lower.contains("probook")
            || lower.contains("inspiron") || lower.contains("latitude") || lower.contains("optiplex")
            || lower.contains("alienware") || lower.contains("desktop-") || lower.contains("laptop-")
            || lower.contains("win10") || lower.contains("win11") || lower.contains("winpc")
            || tokens.contains("win") || tokens.contains("pc") {
            return .windows
        }
        if lower.contains("mibox") || lower.contains("shield")
            || lower.contains("bravia") || lower.contains("chromecast") || lower.contains("fire tv")
            || lower.contains("google tv") || lower.contains("android tv") || lower.contains("电视")
            || tokens.contains("tv") {
            return .androidTV
        }
        if lower.contains("android tablet") || lower.contains("android pad") || lower.contains("galaxy tab")
            || lower.contains("matepad") || lower.contains("pixel tablet") || lower.contains("tablet")
            || lower.contains("平板") || lower.contains("oppo") || lower.contains("oneplus")
            || lower.contains("xiaomi") || lower.contains("redmi") || lower.contains("vivo")
            || lower.contains("iqoo") || lower.contains("honor") || lower.contains("huawei")
            || lower.contains("realme") || tokens.contains("pad") || tokens.contains("tab") {
            return .androidTablet
        }
        if lower.contains("android") {
            return .androidTV
        }
        if tokens.contains("mac") {
            return .macOS
        }
        return nil
    }

    /// Infers a host's operating system from combined name, BLE vendor/service signals,
    /// and HOGP subscription behavior.
    ///
    /// Precedence:
    /// 1. Explicit name match (`infer(fromName:)`)
    /// 2. WindowsCompanion beacon or Microsoft Bluetooth Company ID (`0x0006`) -> `.windows`
    /// 3. Apple Bluetooth Company ID (`0x004C`) or connected Apple Continuity/ANCS/AMS services -> `.macOS`
    /// 4. Dual Boot (`0x2A22`/`0x2A33`) + Report (`0x2A4D`) subscription in Report Mode (unique to Android `bta_hh_le`) -> `.androidTablet`
    /// 5. Active HOGP subscriber with custom non-Apple name and no Boot subscription (e.g. custom-named Windows PC) -> `.windows`
    public static func infer(from signals: HostDeviceSignals) -> HostDeviceType? {
        if let byName = infer(fromName: signals.name) {
            return byName
        }
        if signals.isCompanionBeaconPeer || signals.manufacturerCompanyID == HostDeviceSignals.microsoftCompanyID {
            return .windows
        }
        if signals.manufacturerCompanyID == HostDeviceSignals.appleCompanyID || signals.exposesAppleServices {
            return .macOS
        }
        if signals.subscribesToBootInReportMode {
            return .androidTablet
        }
        if signals.isSubscribedToHID {
            return .windows
        }
        return nil
    }
}

public struct KnownHost: Identifiable, Sendable, Equatable, Codable {
    public let id: UUID
    public var lastKnownName: String?
    public var lastConnectedAt: Date
    public var deviceType: HostDeviceType?
    public var isDeviceTypeUserSelected: Bool

    public init(
        id: UUID,
        lastKnownName: String? = nil,
        lastConnectedAt: Date = Date(),
        deviceType: HostDeviceType? = nil,
        isDeviceTypeUserSelected: Bool = false
    ) {
        self.id = id
        self.lastKnownName = lastKnownName
        self.lastConnectedAt = lastConnectedAt
        self.deviceType = deviceType
        self.isDeviceTypeUserSelected = isDeviceTypeUserSelected
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case lastKnownName
        case lastConnectedAt
        case deviceType
        case isDeviceTypeUserSelected
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        lastKnownName = try container.decodeIfPresent(String.self, forKey: .lastKnownName)
        lastConnectedAt = try container.decode(Date.self, forKey: .lastConnectedAt)
        deviceType = try container.decodeIfPresent(HostDeviceType.self, forKey: .deviceType)
        isDeviceTypeUserSelected = try container.decodeIfPresent(Bool.self, forKey: .isDeviceTypeUserSelected)
            ?? (deviceType != nil && HostDeviceType.infer(fromName: lastKnownName) != deviceType)
    }
}

public enum UnifiedHostState: Int, Sendable, Equatable, Comparable {
    case active = 0
    case connectedStandby = 1
    case connecting = 2
    case bleConnectedWaitingHID = 3
    case offlineFocused = 4
    case offlineKnown = 5
    case nearbyDiscovered = 6

    public static func < (lhs: UnifiedHostState, rhs: UnifiedHostState) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

public struct UnifiedHostEntry: Identifiable, Sendable, Equatable {
    public let id: UUID
    public let state: UnifiedHostState
    public let isKnown: Bool
    public let fallbackName: String?
    public let deviceType: HostDeviceType?
    public let rssi: Int?
    public let lastConnectedAt: Date?

    public init(
        id: UUID,
        state: UnifiedHostState,
        isKnown: Bool,
        fallbackName: String?,
        deviceType: HostDeviceType? = nil,
        rssi: Int? = nil,
        lastConnectedAt: Date? = nil
    ) {
        self.id = id
        self.state = state
        self.isKnown = isKnown
        self.fallbackName = fallbackName
        self.deviceType = deviceType
        self.rssi = rssi
        self.lastConnectedAt = lastConnectedAt
    }
}

/// Pure eligibility policy blocking unsupported BLE wearables (specifically Apple Watch)
/// that maintain a permanent system ACL link to iPhone and may subscribe to GATT/HID services,
/// yet cannot be controlled as a Bluetooth HID keyboard, mouse, or gamepad host.
public enum BLEHostEligibilityPolicy {
    public static func isUnsupportedHostName(_ rawName: String?) -> Bool {
        guard let raw = rawName else { return false }
        // Normalize ALL Unicode whitespace (including U+00A0 NBSP used by iOS/watchOS in
        // "Apple\u{00A0}Watch", U+202F narrow NBSP, and U+3000 fullwidth space) and curly quotes.
        let normalized = raw
            .lowercased()
            .replacingOccurrences(of: #"[\s\p{Z}]+"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: "’", with: "'")
            .replacingOccurrences(of: "‘", with: "'")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else { return false }

        if normalized.contains("apple watch")
            || normalized.contains("applewatch")
            || normalized.contains("苹果手表")
            || normalized.contains("iwatch") {
            return true
        }
        // Apple hardware model identifier (e.g. "Watch7,4") or Watch Ultra / SE / Series naming
        if normalized.range(of: #"\bwatch\s*(\d+,\d+|ultra|se|series\s*\d+|s\d{1,2})\b"#, options: .regularExpression) != nil {
            return true
        }
        // Standalone "Watch" or possessive forms ("Alex's Watch", "我的 Watch", "的手表")
        // with optional trailing "(2)" / digits, without false-positiving on PCs like "Overwatch-PC" or "Nightwatch".
        let strippedSuffix = normalized.replacingOccurrences(of: #"\s*(\(\d+\)|\d+)$"#, with: "", options: .regularExpression)
        if strippedSuffix == "watch"
            || strippedSuffix == "手表"
            || strippedSuffix.hasSuffix("'s watch")
            || strippedSuffix.hasSuffix("的 watch")
            || strippedSuffix.hasSuffix("的watch")
            || strippedSuffix.hasSuffix("手表") {
            return true
        }
        return false
    }
}

public enum UnifiedHostListBuilder {
    public static func build(
        knownHosts: [KnownHost],
        connectedHosts: [ConnectedHost],
        focusedHostID: UUID?,
        nearbyDevices: [NearbyBLEDevice],
        connectingPeerIDs: Set<UUID>,
        connectedPeerIDs: Set<UUID>,
        nameLookup: (UUID) -> String?
    ) -> [UnifiedHostEntry] {
        let knownByID = Dictionary(uniqueKeysWithValues: knownHosts.map { ($0.id, $0) })
        let connectedByID = Dictionary(uniqueKeysWithValues: connectedHosts.map { ($0.id, $0) })
        let nearbyByID = Dictionary(uniqueKeysWithValues: nearbyDevices.map { ($0.id, $0) })

        var allIDs = Set(knownByID.keys)
        allIDs.formUnion(connectedByID.keys)
        allIDs.formUnion(connectingPeerIDs)
        allIDs.formUnion(nearbyDevices.filter { $0.isConnectable || $0.isConnected }.map(\.id))

        let entries: [UnifiedHostEntry] = allIDs.compactMap { id in
            let known = knownByID[id]
            let connected = connectedByID[id]
            let nearby = nearbyByID[id]

            let resolvedName = [nearby?.name, nameLookup(id), known?.lastKnownName]
                .compactMap { $0 }
                .first { !$0.isEmpty }
            if BLEHostEligibilityPolicy.isUnsupportedHostName(resolvedName) {
                return nil
            }

            let isSubscribed = connected?.isSubscribedToHID == true
            let isActive = isSubscribed && id == focusedHostID && connected?.isPaused == false
            let isConnecting = connectingPeerIDs.contains(id)
            let isBLEConnected = connectedPeerIDs.contains(id) || nearby?.isConnected == true || connected != nil
            let isKnown = known != nil || isSubscribed

            let state: UnifiedHostState
            if isActive {
                state = .active
            } else if isSubscribed {
                state = .connectedStandby
            } else if isConnecting {
                state = .connecting
            } else if isBLEConnected {
                state = .bleConnectedWaitingHID
            } else if isKnown && id == focusedHostID {
                state = .offlineFocused
            } else if isKnown {
                state = .offlineKnown
            } else {
                state = .nearbyDiscovered
            }

            let resolvedDeviceType = known?.deviceType ?? HostDeviceType.infer(fromName: resolvedName)

            return UnifiedHostEntry(
                id: id,
                state: state,
                isKnown: isKnown,
                fallbackName: resolvedName,
                deviceType: resolvedDeviceType,
                rssi: nearby?.rssi,
                lastConnectedAt: known?.lastConnectedAt ?? connected?.connectedAt
            )
        }

        return entries.sorted { lhs, rhs in
            if lhs.state != rhs.state {
                return lhs.state < rhs.state
            }
            switch lhs.state {
            case .nearbyDiscovered:
                let lhsRSSI = lhs.rssi ?? Int.min
                let rhsRSSI = rhs.rssi ?? Int.min
                if lhsRSSI != rhsRSSI {
                    return lhsRSSI > rhsRSSI
                }
            default:
                let lhsDate = lhs.lastConnectedAt ?? .distantPast
                let rhsDate = rhs.lastConnectedAt ?? .distantPast
                if lhsDate != rhsDate {
                    return lhsDate > rhsDate
                }
            }
            let lhsName = lhs.fallbackName ?? lhs.id.uuidString
            let rhsName = rhs.fallbackName ?? rhs.id.uuidString
            let cmp = lhsName.localizedCaseInsensitiveCompare(rhsName)
            if cmp != .orderedSame {
                return cmp == .orderedAscending
            }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }
}

/// Persisted exclusive single-host input routing preference.
public struct HostRoutingPreference: Sendable, Equatable {
    public var focusedHostID: UUID?
    public var pausedHostIDs: Set<UUID>

    public init(focusedHostID: UUID? = nil, pausedHostIDs: Set<UUID> = []) {
        self.focusedHostID = focusedHostID
        self.pausedHostIDs = pausedHostIDs
    }

    public func shouldStartPaused(for hostID: UUID) -> Bool {
        focusedHostID != hostID
    }

    public mutating func focus(_ hostID: UUID) {
        focusedHostID = hostID
        pausedHostIDs.remove(hostID)
    }

    public mutating func clearFocusAndPauseAll(knownHostIDs: [UUID]) {
        focusedHostID = nil
        pausedHostIDs.formUnion(knownHostIDs)
    }

    public mutating func setPaused(_ hostID: UUID, paused: Bool, knownHostIDs: [UUID]) {
        if paused {
            pausedHostIDs.insert(hostID)
            if focusedHostID == hostID {
                focusedHostID = nil
            }
        } else {
            focus(hostID)
        }
        _ = knownHostIDs
    }

    public mutating func resumeAll() {
        focusedHostID = nil
        pausedHostIDs.removeAll()
    }
}

/// CoreBluetooth peripheral implementing the Bluetooth SIG HID over GATT Profile (HOGP)
/// for a composite Keyboard + Mouse + Battery device.
@MainActor
public final class BLEHIDPeripheralManager: NSObject, ObservableObject {
    @Published public private(set) var bluetoothState: CBManagerState = .unknown
    @Published public private(set) var isAdvertising: Bool = false
    @Published public private(set) var isDiscoverableForNewHost: Bool = false
    @Published public private(set) var isAdvertisingAsleep: Bool = false
    @Published public private(set) var isServiceReady: Bool = false
    @Published public private(set) var connectedHosts: [ConnectedHost] = []
    @Published public private(set) var hostLEDState: KeyboardLEDState = []
    @Published public private(set) var batteryLevel: UInt8 = 100
    @Published public private(set) var lastError: String?
    @Published public private(set) var diagnosticLogs: [DiagnosticEntry] = []
    @Published public private(set) var activeProfile: HIDDeviceProfile
    @Published public private(set) var focusedHostID: UUID?
    @Published public private(set) var knownHosts: [KnownHost] = []

    /// Invoked on the MainActor when a connected host writes a dual-motor rumble command (Report ID 7).
    public var onGamepadRumble: (@MainActor (GamepadRumbleCommand) -> Void)?

    /// Invoked on the MainActor when a host subscribes to an HID input characteristic.
    public var onHostSubscribedToHID: (@MainActor (UUID) -> Void)?

    /// Invoked on the MainActor when Bluetooth leaves `.poweredOn` (e.g. `.poweredOff` or `.resetting`).
    public var onBluetoothUnavailable: (@MainActor () -> Void)?

    /// Invoked on the MainActor when Bluetooth transitions to `.poweredOn`; the boolean indicates
    /// whether peripheral advertising is expected to be active.
    public var onBluetoothPoweredOn: (@MainActor (Bool) -> Void)?

    public var configuration: HIDDeviceConfiguration
    public var enableServiceChangedWorkaround: Bool = true
    public var peerNameLookup: (@MainActor (UUID) -> String?)?

    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "BLEHIDOpenCore",
        category: "BLEHIDPeripheral"
    )
    private let maxDiagnosticLogs = 200
    private static let serviceChangedDelayNanoseconds: UInt64 = 2_000_000_000
    private static let startupServiceChangedDelayNanoseconds: UInt64 = 1_500_000_000
    private static let explicitPeerServiceChangedDelayNanoseconds: UInt64 = 600_000_000
    private static let explicitPeerServiceChangedRetryDelayNanoseconds: UInt64 = 2_500_000_000
    private static let passivePeerServiceChangedDelayNanoseconds: UInt64 = 1_200_000_000
    private static let staleCacheCheckDelayNanoseconds: UInt64 = 1_200_000_000
    private static let serviceChangedCooldownSeconds: TimeInterval = 3.0
    private static let advertisingBounceGapNanoseconds: UInt64 = 120_000_000
    private static let advertisingRetryDelayNanoseconds: UInt64 = 800_000_000
    private static let discoverableBadgeDurationNanoseconds: UInt64 = 60_000_000_000
    private static let maxAdvertisingRetries: Int = 3
    private static let reconnectWatchdogStepDelaysNanoseconds: [UInt64] = [
        3_500_000_000, // +3.5s
        5_500_000_000  // +9.0s total
    ]

    private static let focusedHostDefaultsKey = "ble.routing.focusedHostID"
    private static let pausedHostsDefaultsKey = "ble.routing.pausedHostIDs"
    private static let knownHostsDefaultsKey = "ble.knownHosts"
    private static let legacyKnownHostNamesDefaultsKey = "ble.knownHostNames"
    private static let autoSelectDefaultsKey = "ble.routing.autoSelectFirst"
    private let defaults: UserDefaults
    private var routingPreference: HostRoutingPreference
    private var autoSelectFirstHost: Bool

    private var peripheralManager: CBPeripheralManager?
    private var shouldAdvertiseWhenReady = false
    private var wasExplicitlyStoppedByUser = false
    private var needsServiceReinstallAfterRadioReset = false
    private var isInForeground = true
    private var lastAdvertisingStartAt: Date?
    private var advertisingRetryCount = 0
    private var hostsBeforeDiscoverable: Set<UUID> = []
    private var advertisingBounceTask: Task<Void, Never>?
    private var advertisingRetryTask: Task<Void, Never>?
    private var reconnectWatchdogTask: Task<Void, Never>?
    private var discoverableBadgeTask: Task<Void, Never>?
    private var peerSignalsByHostID: [UUID: HostDeviceSignals] = [:]
    private var blockedUnsupportedHostIDs: Set<UUID> = []

    // GATT services
    private var batteryService: CBMutableService?
    private var deviceInfoService: CBMutableService?
    private var hidService: CBMutableService?
    private var serviceChangedDummyService: CBMutableService?
    private var serviceChangedArmedHosts: Set<UUID> = []
    private var reportMapReadHosts: Set<UUID> = []
    private var staleCacheRefreshedHosts: Set<UUID> = []
    private var staleCacheCheckTasks: [UUID: Task<Void, Never>] = [:]
    private var peerServiceChangedTasks: [UUID: Task<Void, Never>] = [:]
    private var startupServiceChangedTask: Task<Void, Never>?
    private var serviceChangedReaddTask: Task<Void, Never>?
    private var hasEmittedStartupServiceChanged = false
    private var lastServiceChangedAt: Date?

    // GATT characteristics
    private var batteryLevelCharacteristic: CBMutableCharacteristic?
    private var bootMouseInputCharacteristic: CBMutableCharacteristic?
    private var bootKeyboardInputCharacteristic: CBMutableCharacteristic?
    private var bootKeyboardOutputCharacteristic: CBMutableCharacteristic?
    private var reportCharacteristics: [HIDReportReference: CBMutableCharacteristic] = [:]

    // Subscribed central tracking
    private var centralInstances: [UUID: CBCentral] = [:]
    private var subscribedByCharacteristic: [ObjectIdentifier: Set<UUID>] = [:]
    private var protocolMode: UInt8 = 0x01 // 0x00 = Boot Protocol, 0x01 = Report Protocol

    // Latest cached input payloads replayed on ATT Read and initial subscription
    private var cachedMouseReport: MouseReport = .neutral
    private var cachedAbsoluteMouseReport: AbsoluteMouseReport = .centered
    private var cachedKeyboardReport: KeyboardReport = .released
    private var cachedConsumerReport: ConsumerReport = .released
    private var cachedGamepadReport: GamepadReport = .neutral

    // Backpressure queue
    private var notificationQueue = ReportNotificationQueue()
    private var isTransmitQueueReady = true
    private struct PendingHostRelease {
        let hostID: UUID
        let characteristic: CBMutableCharacteristic
        let value: Data
    }
    private var pendingHostReleases: [PendingHostRelease] = []

    public init(
        configuration: HIDDeviceConfiguration = HIDDeviceConfiguration(),
        defaults: UserDefaults = .standard
    ) {
        self.configuration = configuration
        self.defaults = defaults
        self.activeProfile = HIDDeviceProfile.make(for: configuration.profileKind)
        let loaded = Self.loadRoutingPreference(from: defaults)
        self.routingPreference = loaded
        self.focusedHostID = loaded.focusedHostID
        self.autoSelectFirstHost = defaults.object(forKey: Self.autoSelectDefaultsKey) as? Bool ?? true
        let rawKnownHosts = Self.loadKnownHosts(from: defaults)
        let unsupportedIDs = Set(
            rawKnownHosts
                .filter { BLEHostEligibilityPolicy.isUnsupportedHostName($0.lastKnownName) }
                .map(\.id)
        )
        self.knownHosts = rawKnownHosts.filter { !unsupportedIDs.contains($0.id) }
        self.blockedUnsupportedHostIDs = unsupportedIDs
        super.init()
        if !unsupportedIDs.isEmpty {
            persistKnownHosts()
            if let focused = routingPreference.focusedHostID, unsupportedIDs.contains(focused) {
                routingPreference.focusedHostID = nil
                persistRoutingPreference()
            }
        }
    }

    // MARK: - Lifecycle

    public func start() {
        shouldAdvertiseWhenReady = true
        wasExplicitlyStoppedByUser = false
        isAdvertisingAsleep = false
        advertisingRetryCount = 0
        lastError = nil
        if peripheralManager == nil {
            recordLog("Peripheral", "Initializing CBPeripheralManager")
            // Note: Do NOT pass CBPeripheralManagerOptionRestoreIdentifierKey here.
            // On relaunch, CoreBluetooth normalizes 128-bit HID descriptors (0x2907/0x2908)
            // back to 16-bit UUIDs inside handleRestoringState:, causing CBMutableDescriptor's
            // internal NSAssertionHandler to crash with SIGABRT.
            peripheralManager = CBPeripheralManager(
                delegate: self,
                queue: nil,
                options: [CBPeripheralManagerOptionShowPowerAlertKey: true]
            )
        } else if bluetoothState == .poweredOn {
            if isServiceReady {
                if isAdvertising && activeHosts.isEmpty {
                    bounceForegroundAdvertising(reason: "manual start refresh")
                } else {
                    beginAdvertising()
                }
                if isInForeground && activeHosts.isEmpty {
                    armReconnectWatchdog()
                }
            } else {
                installServices()
            }
        }
    }

    /// Refreshes foreground BLE advertising immediately so a new computer/tablet can discover and pair
    /// without interference from watchdog bounces, while keeping continuous foreground advertising alive.
    public func startDiscoverableForNewHost() {
        wasExplicitlyStoppedByUser = false
        shouldAdvertiseWhenReady = true
        isAdvertisingAsleep = false
        isDiscoverableForNewHost = true
        hostsBeforeDiscoverable = Set(connectedHosts.map(\.id))
        cancelReconnectWatchdog()
        scheduleDiscoverableBadgeTimeout()
        recordLog("Advertising", "Entered 60s discoverable pairing mode for new host")

        if peripheralManager == nil {
            start()
        } else if bluetoothState == .poweredOn {
            if isServiceReady {
                bounceForegroundAdvertising(reason: "discover new host")
            } else {
                installServices()
            }
        }
    }

    public func stopDiscoverableForNewHost() {
        guard isDiscoverableForNewHost else { return }
        isDiscoverableForNewHost = false
        hostsBeforeDiscoverable.removeAll()
        discoverableBadgeTask?.cancel()
        discoverableBadgeTask = nil
    }

    public func stop() {
        shouldAdvertiseWhenReady = false
        wasExplicitlyStoppedByUser = true
        isDiscoverableForNewHost = false
        isAdvertisingAsleep = false
        cancelAutoReconnectTasks()
        peripheralManager?.stopAdvertising()
        isAdvertising = false
        recordLog("Peripheral", "Stopped advertising")
    }

    /// Refreshes foreground BLE advertising and arms the bounded auto-reconnect watchdog when
    /// returning to foreground so hosts reconnect automatically after iOS background ADV degradation.
    public func handleAppDidBecomeActive(autoAdvertise: Bool) {
        isInForeground = true
        if let peripheralManager {
            isAdvertising = peripheralManager.isAdvertising
        }

        let elapsed = lastAdvertisingStartAt.map { Date().timeIntervalSince($0) }
        let action = BLEPeripheralReconnectPolicy.decideForegroundAction(
            autoAdvertise: autoAdvertise,
            wasExplicitlyStoppedByUser: wasExplicitlyStoppedByUser,
            hasPeripheralManager: peripheralManager != nil,
            isBluetoothPoweredOn: bluetoothState == .poweredOn,
            isServiceReady: isServiceReady,
            isAdvertising: isAdvertising,
            hasActiveHost: !activeHosts.isEmpty,
            secondsSinceLastAdvertisingStart: elapsed
        )

        switch action {
        case .none:
            break
        case .startPeripheral:
            start()
        case .installServices:
            shouldAdvertiseWhenReady = true
            isAdvertisingAsleep = false
            installServices()
        case .startAdvertising:
            shouldAdvertiseWhenReady = true
            isAdvertisingAsleep = false
            beginAdvertising()
        case .armWatchdogOnly:
            armReconnectWatchdog()
        case .bounceAdvertisingAndWatchdog:
            shouldAdvertiseWhenReady = true
            isAdvertisingAsleep = false
            bounceForegroundAdvertising(reason: "app became active")
            armReconnectWatchdog()
            scheduleForegroundFocusedHostRefreshIfNeeded()
        }
    }

    /// Pauses foreground timers and sleeps idle advertising in background when no hosts are connected.
    public func handleAppDidEnterBackground() {
        isInForeground = false
        isDiscoverableForNewHost = false
        hostsBeforeDiscoverable.removeAll()
        cancelAutoReconnectTasks()
        if connectedHosts.isEmpty && isAdvertising {
            peripheralManager?.stopAdvertising()
            isAdvertising = false
            isAdvertisingAsleep = true
            recordLog("Advertising", "Auto-slept advertising in background (no connected hosts)")
        }
    }

    /// Stops advertising and pauses all currently connected hosts WITHOUT calling `removeAllServices()`.
    ///
    /// Critical Windows HOGP invariant: removing `0x1812` from iOS's GATT database while a Windows
    /// host is connected sends a GATT Service Changed without `0x1812`, causing Windows `BthLEEnum`
    /// to surprise-remove `BTHLEDevice\{00001812}` into `CM_PROB_PHANTOM` and permanently disable
    /// Windows's passive BLE HID auto-reconnect scan. Keeping `0x1812` registered preserves instant
    /// reconnection on Windows while immediately silencing all HID output to connected hosts.
    public func disconnectAllHostsAndStop() {
        shouldAdvertiseWhenReady = false
        wasExplicitlyStoppedByUser = true
        isDiscoverableForNewHost = false
        isAdvertisingAsleep = false
        hostsBeforeDiscoverable.removeAll()
        cancelAutoReconnectTasks()
        recordLog("Peripheral", "Stopping advertising and pausing all connected hosts (preserving 0x1812 GATT table)")
        peripheralManager?.stopAdvertising()
        isAdvertising = false
        notificationQueue.removeAll()
        pauseAllHosts()
    }

    /// Pauses HID output to every currently connected host while keeping the `0x1812` GATT service intact.
    public func pauseAllHosts() {
        prepareHostTransition(leaving: activeHosts.first?.id)
        lastError = nil
        autoSelectFirstHost = false
        defaults.set(false, forKey: Self.autoSelectDefaultsKey)
        let ids = connectedHosts.map(\.id)
        for index in connectedHosts.indices {
            connectedHosts[index].isPaused = true
        }
        routingPreference.clearFocusAndPauseAll(knownHostIDs: ids)
        persistRoutingPreference()
        recordLog("Host", "Paused input for all connected hosts (\(connectedHosts.count))")
    }

    public func updateDeviceName(_ newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != configuration.deviceName else { return }
        configuration.deviceName = trimmed
        if isAdvertising {
            peripheralManager?.stopAdvertising()
            isAdvertising = false
            beginAdvertising()
        }
    }

    public func restart() {
        recordLog("Peripheral", "Restarting peripheral stack")
        resetInternalState()
        start()
    }

    /// Switches the underlying Bluetooth HID GATT profile, rebuilding the GATT table in-place
    /// when CoreBluetooth is already powered on (minimizing the window without `0x1812`) and
    /// immediately restarting advertising so hosts can bind the updated descriptor.
    public func switchProfile(_ kind: HIDDeviceProfileKind) {
        guard configuration.profileKind != kind else {
            if !isServiceReady || !isAdvertising {
                start()
            }
            return
        }
        configuration.profileKind = kind
        activeProfile = HIDDeviceProfile.make(for: kind)
        recordLog("Profile", "Switched HID profile to \(kind.rawValue)")
        if let existingManager = peripheralManager, bluetoothState == .poweredOn {
            resetPublishedServicesState()
            existingManager.stopAdvertising()
            existingManager.removeAllServices()
            shouldAdvertiseWhenReady = true
            wasExplicitlyStoppedByUser = false
            isAdvertisingAsleep = false
            advertisingRetryCount = 0
            lastError = nil
            installServices()
        } else {
            resetInternalState()
            start()
        }
    }

    public func clearDiagnosticLogs() {
        diagnosticLogs.removeAll()
    }

    // MARK: - Host Management

    public var activeHost: ConnectedHost? {
        activeHosts.first
    }

    public var activeHosts: [ConnectedHost] {
        connectedHosts.filter { $0.id == focusedHostID && !$0.isPaused && $0.isSubscribedToHID }
    }

    public func toggleHostPaused(_ hostID: UUID) {
        guard let index = connectedHosts.firstIndex(where: { $0.id == hostID }) else { return }
        let nextPaused = !connectedHosts[index].isPaused
        setHostPaused(hostID, paused: nextPaused)
    }

    public func setHostPaused(_ hostID: UUID, paused: Bool) {
        guard let index = connectedHosts.firstIndex(where: { $0.id == hostID }) else { return }
        if !paused {
            focusHost(hostID)
            return
        }
        guard connectedHosts[index].isPaused != paused else { return }
        if activeHosts.first?.id == hostID {
            prepareHostTransition(leaving: hostID)
        }
        lastError = nil
        connectedHosts[index].isPaused = paused
        routingPreference.setPaused(hostID, paused: paused, knownHostIDs: connectedHosts.map(\.id))
        if routingPreference.focusedHostID == nil {
            autoSelectFirstHost = false
            defaults.set(false, forKey: Self.autoSelectDefaultsKey)
        }
        persistRoutingPreference()
        recordLog("Host", "\(shortID(hostID)) \(paused ? "paused" : "resumed")")
    }

    /// Routes HID input exclusively to the selected host and pauses all other connected (and future) hosts.
    public func focusHost(_ hostID: UUID) {
        guard connectedHosts.contains(where: { $0.id == hostID && $0.isSubscribedToHID }) else { return }
        let previousActiveHostID = activeHosts.first?.id
        if previousActiveHostID != hostID {
            prepareHostTransition(leaving: previousActiveHostID)
        }
        lastError = nil
        autoSelectFirstHost = false
        defaults.set(false, forKey: Self.autoSelectDefaultsKey)
        routingPreference.focus(hostID)
        persistRoutingPreference()
        for index in connectedHosts.indices {
            connectedHosts[index].isPaused = (connectedHosts[index].id != hostID)
        }
        if !activeHosts.isEmpty {
            cancelReconnectWatchdog()
        }
        recordLog("Host", "Focused exclusive input on \(shortID(hostID)) (persisted)")
    }

    public func resumeAllHosts() {
        if let id = focusedHostID ?? connectedHosts.first(where: \.isSubscribedToHID)?.id {
            focusHost(id)
        }
    }

    public func knownHost(for id: UUID) -> KnownHost? {
        knownHosts.first { $0.id == id }
    }

    public func hostDeviceType(for id: UUID) -> HostDeviceType? {
        guard let host = knownHost(for: id) else { return nil }
        return host.deviceType ?? HostDeviceType.infer(fromName: host.lastKnownName)
    }

    public var activeHostDeviceType: HostDeviceType? {
        if let activeID = activeHost?.id ?? focusedHostID {
            return hostDeviceType(for: activeID)
        }
        return nil
    }

    public func setHostDeviceType(_ deviceType: HostDeviceType, for id: UUID) {
        if let index = knownHosts.firstIndex(where: { $0.id == id }) {
            guard knownHosts[index].deviceType != deviceType || !knownHosts[index].isDeviceTypeUserSelected else { return }
            knownHosts[index].deviceType = deviceType
            knownHosts[index].isDeviceTypeUserSelected = true
        } else {
            knownHosts.append(
                KnownHost(
                    id: id,
                    lastKnownName: nil,
                    lastConnectedAt: Date(),
                    deviceType: deviceType,
                    isDeviceTypeUserSelected: true
                )
            )
        }
        persistKnownHosts()
        recordLog("Host", "Set device type for \(shortID(id)) -> \(deviceType.rawValue)")
    }

    public func inferDeviceTypeFromAliasIfUnset(_ alias: String, for id: UUID) {
        guard let inferred = HostDeviceType.infer(fromName: alias),
              let index = knownHosts.firstIndex(where: { $0.id == id }),
              !knownHosts[index].isDeviceTypeUserSelected,
              knownHosts[index].deviceType != inferred else { return }
        knownHosts[index].deviceType = inferred
        persistKnownHosts()
        recordLog("Host", "Inferred device type from alias for \(shortID(id)) -> \(inferred.rawValue)")
    }

    public func updateHostSignals(_ signals: HostDeviceSignals, for id: UUID) {
        let merged = mergePeerSignals(signals, for: id)
        reconcileInferredDeviceType(for: id, mergedSignals: merged)
    }

    public func isUnsupportedHost(_ id: UUID, candidateName: String? = nil) -> Bool {
        if blockedUnsupportedHostIDs.contains(id) {
            return true
        }
        let resolvedName = candidateName
            ?? peerNameLookup?(id)
            ?? knownHost(for: id)?.lastKnownName
        if BLEHostEligibilityPolicy.isUnsupportedHostName(resolvedName) {
            blockedUnsupportedHostIDs.insert(id)
            return true
        }
        return false
    }

    public func purgeUnsupportedKnownHosts(nameLookup: (UUID) -> String?) {
        let candidateIDs = Set(knownHosts.map(\.id)).union(connectedHosts.map(\.id))
        for id in candidateIDs {
            let name = nameLookup(id) ?? knownHost(for: id)?.lastKnownName
            if BLEHostEligibilityPolicy.isUnsupportedHostName(name) {
                evictUnsupportedHost(id, name: name)
            }
        }
    }

    private func evictUnsupportedHost(_ id: UUID, name: String?) {
        let newlyBlocked = blockedUnsupportedHostIDs.insert(id).inserted
        let wasTracked = connectedHosts.contains { $0.id == id }
            || knownHosts.contains { $0.id == id }
            || routingPreference.focusedHostID == id
        connectedHosts.removeAll { $0.id == id }
        centralInstances.removeValue(forKey: id)
        for key in subscribedByCharacteristic.keys {
            subscribedByCharacteristic[key]?.remove(id)
        }
        pendingHostReleases.removeAll { $0.hostID == id }
        serviceChangedArmedHosts.remove(id)
        reportMapReadHosts.remove(id)
        staleCacheRefreshedHosts.remove(id)
        staleCacheCheckTasks[id]?.cancel()
        staleCacheCheckTasks.removeValue(forKey: id)
        peerServiceChangedTasks[id]?.cancel()
        peerServiceChangedTasks.removeValue(forKey: id)
        peerSignalsByHostID.removeValue(forKey: id)

        if knownHosts.contains(where: { $0.id == id }) {
            knownHosts.removeAll { $0.id == id }
            persistKnownHosts()
        }
        if routingPreference.focusedHostID == id {
            routingPreference.focusedHostID = nil
            persistRoutingPreference()
            if autoSelectFirstHost, let nextValid = connectedHosts.first(where: \.isSubscribedToHID) {
                focusHost(nextValid.id)
            }
        }
        if newlyBlocked || wasTracked {
            recordLog("Host", "Blocked unsupported host \(shortID(id)) (\(name ?? "Apple Watch"))")
        }
    }

    public func rememberHost(
        _ id: UUID,
        name: String?,
        connectedAt: Date = Date(),
        signals: HostDeviceSignals? = nil
    ) {
        let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines)
        let nonEmptyName = trimmed.flatMap { $0.isEmpty ? nil : $0 }
        let existingName = knownHost(for: id)?.lastKnownName
        let resolvedName = nonEmptyName ?? existingName

        if isUnsupportedHost(id, candidateName: resolvedName) {
            evictUnsupportedHost(id, name: resolvedName)
            return
        }

        var combinedSignals = signals ?? HostDeviceSignals()
        if combinedSignals.name == nil {
            combinedSignals.name = resolvedName
        }
        let merged = mergePeerSignals(combinedSignals, for: id)
        let inferredType = HostDeviceType.infer(from: merged)

        if let index = knownHosts.firstIndex(where: { $0.id == id }) {
            knownHosts[index].lastKnownName = resolvedName
            knownHosts[index].lastConnectedAt = max(knownHosts[index].lastConnectedAt, connectedAt)
            if !knownHosts[index].isDeviceTypeUserSelected, let inferredType {
                if knownHosts[index].deviceType != inferredType {
                    knownHosts[index].deviceType = inferredType
                    recordLog("Host", "Inferred device type for \(shortID(id)) -> \(inferredType.rawValue)")
                }
            }
        } else {
            knownHosts.append(
                KnownHost(
                    id: id,
                    lastKnownName: resolvedName,
                    lastConnectedAt: connectedAt,
                    deviceType: inferredType,
                    isDeviceTypeUserSelected: false
                )
            )
            if let inferredType {
                recordLog("Host", "Inferred device type for \(shortID(id)) -> \(inferredType.rawValue)")
            }
        }
        knownHosts.sort { $0.lastConnectedAt > $1.lastConnectedAt }
        persistKnownHosts()
    }

    public func updateKnownHostName(_ id: UUID, name: String?) {
        let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let nonEmptyName = trimmed, !nonEmptyName.isEmpty else { return }
        if isUnsupportedHost(id, candidateName: nonEmptyName) {
            evictUnsupportedHost(id, name: nonEmptyName)
            return
        }
        let merged = mergePeerSignals(HostDeviceSignals(name: nonEmptyName), for: id)
        guard let index = knownHosts.firstIndex(where: { $0.id == id }) else { return }
        let nextType: HostDeviceType? = knownHosts[index].isDeviceTypeUserSelected
            ? knownHosts[index].deviceType
            : (HostDeviceType.infer(from: merged) ?? knownHosts[index].deviceType)
        guard knownHosts[index].lastKnownName != nonEmptyName || knownHosts[index].deviceType != nextType else { return }
        knownHosts[index].lastKnownName = nonEmptyName
        if knownHosts[index].deviceType != nextType, let nextType {
            recordLog("Host", "Updated inferred device type for \(shortID(id)) -> \(nextType.rawValue)")
        }
        knownHosts[index].deviceType = nextType
        persistKnownHosts()
    }

    private func mergePeerSignals(_ incoming: HostDeviceSignals, for id: UUID) -> HostDeviceSignals {
        var current = peerSignalsByHostID[id] ?? HostDeviceSignals()
        if let incomingName = incoming.name?.trimmingCharacters(in: .whitespacesAndNewlines), !incomingName.isEmpty {
            current.name = incomingName
        } else if current.name == nil, let storedName = knownHost(for: id)?.lastKnownName {
            current.name = storedName
        }
        if incoming.isCompanionBeaconPeer { current.isCompanionBeaconPeer = true }
        if let companyID = incoming.manufacturerCompanyID { current.manufacturerCompanyID = companyID }
        if incoming.exposesAppleServices { current.exposesAppleServices = true }
        if incoming.subscribesToBootInReportMode { current.subscribesToBootInReportMode = true }
        if incoming.isSubscribedToHID { current.isSubscribedToHID = true }

        if let connected = connectedHosts.first(where: { $0.id == id }) {
            if connected.isSubscribedToHID {
                current.isSubscribedToHID = true
            }
            if connected.isSubscribedToBoot && protocolMode != 0x00 {
                current.subscribesToBootInReportMode = true
            }
        }
        peerSignalsByHostID[id] = current
        return current
    }

    private func reconcileInferredDeviceType(for id: UUID, mergedSignals: HostDeviceSignals) {
        guard let index = knownHosts.firstIndex(where: { $0.id == id }),
              !knownHosts[index].isDeviceTypeUserSelected,
              let inferred = HostDeviceType.infer(from: mergedSignals),
              knownHosts[index].deviceType != inferred else { return }
        knownHosts[index].deviceType = inferred
        persistKnownHosts()
        recordLog("Host", "Inferred device type for \(shortID(id)) -> \(inferred.rawValue)")
    }

    public func removeKnownHost(_ id: UUID) {
        knownHosts.removeAll { $0.id == id }
        peerSignalsByHostID.removeValue(forKey: id)
        persistKnownHosts()
        if routingPreference.focusedHostID == id {
            routingPreference.focusedHostID = nil
            persistRoutingPreference()
        }
    }

    private func persistKnownHosts() {
        if let encoded = try? JSONEncoder().encode(knownHosts) {
            defaults.set(encoded, forKey: Self.knownHostsDefaultsKey)
        }
    }

    private static func loadKnownHosts(from defaults: UserDefaults) -> [KnownHost] {
        if let data = defaults.data(forKey: knownHostsDefaultsKey),
           let decoded = try? JSONDecoder().decode([KnownHost].self, from: data) {
            return decoded.sorted { $0.lastConnectedAt > $1.lastConnectedAt }
        }
        guard let legacy = defaults.dictionary(forKey: legacyKnownHostNamesDefaultsKey) as? [String: String],
              !legacy.isEmpty else {
            return []
        }
        let migrated: [KnownHost] = legacy.compactMap { key, value in
            guard let id = UUID(uuidString: key) else { return nil }
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            return KnownHost(id: id, lastKnownName: trimmed.isEmpty ? nil : trimmed, lastConnectedAt: .distantPast)
        }
        if let encoded = try? JSONEncoder().encode(migrated) {
            defaults.set(encoded, forKey: knownHostsDefaultsKey)
        }
        defaults.removeObject(forKey: legacyKnownHostNamesDefaultsKey)
        return migrated
    }

    private func persistRoutingPreference() {
        focusedHostID = routingPreference.focusedHostID
        if let focused = routingPreference.focusedHostID {
            defaults.set(focused.uuidString, forKey: Self.focusedHostDefaultsKey)
        } else {
            defaults.removeObject(forKey: Self.focusedHostDefaultsKey)
        }
        let pausedStrings = routingPreference.pausedHostIDs.map(\.uuidString).sorted()
        defaults.set(pausedStrings, forKey: Self.pausedHostsDefaultsKey)
    }

    private static func loadRoutingPreference(from defaults: UserDefaults) -> HostRoutingPreference {
        let focused = defaults.string(forKey: focusedHostDefaultsKey).flatMap(UUID.init(uuidString:))
        let pausedRaw = defaults.stringArray(forKey: pausedHostsDefaultsKey) ?? []
        let paused = Set(pausedRaw.compactMap(UUID.init(uuidString:)))
        return HostRoutingPreference(focusedHostID: focused, pausedHostIDs: paused)
    }

    // MARK: - Sending HID Reports

    public func sendMouseReport(_ report: MouseReport, coalesceable: Bool = false) {
        guard activeProfile.capabilities.contains(.mouse) else { return }
        cachedMouseReport = report
        enqueueOrSend(.mouse(report: report, coalesceable: coalesceable))
    }

    public func sendAbsoluteMouseReport(_ report: AbsoluteMouseReport, coalesceable: Bool = false) {
        guard activeProfile.capabilities.contains(.absoluteMouse) else { return }
        cachedAbsoluteMouseReport = report
        enqueueOrSend(.absoluteMouse(report: report, coalesceable: coalesceable))
    }

    public func sendKeyboardReport(_ report: KeyboardReport) {
        guard activeProfile.capabilities.contains(.keyboard) else { return }
        cachedKeyboardReport = report
        enqueueOrSend(.keyboard(report))
    }

    public func sendConsumerReport(_ report: ConsumerReport) {
        guard activeProfile.capabilities.contains(.consumerMedia) else { return }
        cachedConsumerReport = report
        enqueueOrSend(.consumer(report))
    }

    public func sendGamepadReport(_ report: GamepadReport, coalesceable: Bool = false) {
        guard activeProfile.capabilities.contains(.gamepad) else { return }
        cachedGamepadReport = report
        enqueueOrSend(.gamepad(report: report, coalesceable: coalesceable))
    }

    public func updateBatteryLevel(_ level: UInt8) {
        let clamped = min(level, 100)
        guard clamped != batteryLevel else { return }
        batteryLevel = clamped
        enqueueOrSend(.battery(clamped))
    }

    // MARK: - GATT Construction

    private func installServices() {
        guard let peripheralManager, !isServiceReady, batteryService == nil else { return }
        if needsServiceReinstallAfterRadioReset {
            needsServiceReinstallAfterRadioReset = false
            recordLog("GATT", "Clearing stale GATT table before reinstalling services after Bluetooth reset")
            peripheralManager.removeAllServices()
        }
        recordLog("GATT", "Installing Battery -> DIS -> HID services")
        let battery = makeBatteryService()
        batteryService = battery
        peripheralManager.add(battery)
    }

    public var effectiveAdvertisedName: String {
        activeProfile.advertisedNameOverride ?? configuration.deviceName
    }

    private var effectiveManufacturer: String {
        activeProfile.manufacturerOverride ?? configuration.manufacturer
    }

    private var effectiveModelNumber: String {
        activeProfile.modelNumberOverride ?? configuration.modelNumber
    }

    private var effectivePnPID: PnPIdentifier {
        activeProfile.pnpIDOverride ?? configuration.pnpID
    }

    private func makeBatteryService() -> CBMutableService {
        let service = CBMutableService(type: HIDUUID.batteryService, primary: true)
        let level = CBMutableCharacteristic(
            type: HIDUUID.batteryLevel,
            properties: [.read, .notifyEncryptionRequired],
            value: nil,
            permissions: .readEncryptionRequired
        )
        if activeProfile.includeExternalBatteryReport {
            level.descriptors = [
                CBMutableDescriptor(
                    type: HIDUUID.reportReference,
                    value: NSData(data: HIDReportReference(reportID: .battery, reportType: .input).encoded)
                )
            ]
        }
        service.characteristics = [level]
        batteryLevelCharacteristic = level
        return service
    }

    private func makeDeviceInfoService() -> CBMutableService {
        let service = CBMutableService(type: HIDUUID.deviceInformationService, primary: true)
        var chars: [CBMutableCharacteristic] = [
            CBMutableCharacteristic(
                type: HIDUUID.manufacturerNameString,
                properties: .read,
                value: Data(effectiveManufacturer.utf8),
                permissions: .readable
            ),
            CBMutableCharacteristic(
                type: HIDUUID.modelNumberString,
                properties: .read,
                value: Data(effectiveModelNumber.utf8),
                permissions: .readable
            ),
            CBMutableCharacteristic(
                type: HIDUUID.pnpID,
                properties: .read,
                value: effectivePnPID.encoded,
                permissions: .readable
            )
        ]
        if let serial = activeProfile.serialNumberOverride {
            chars.append(
                CBMutableCharacteristic(
                    type: HIDUUID.serialNumberString,
                    properties: .read,
                    value: Data(serial.utf8),
                    permissions: .readable
                )
            )
        }
        if let firmware = activeProfile.firmwareRevisionOverride {
            chars.append(
                CBMutableCharacteristic(
                    type: HIDUUID.firmwareRevisionString,
                    properties: .read,
                    value: Data(firmware.utf8),
                    permissions: .readable
                )
            )
        }
        service.characteristics = chars
        return service
    }

    private func makeHIDService(including battery: CBMutableService?) -> CBMutableService {
        let service = CBMutableService(type: HIDUUID.hidService, primary: true)
        if let battery, activeProfile.includeExternalBatteryReport {
            service.includedServices = [battery]
        }

        // Note: Do not set `.extendedProperties` on Protocol Mode, Boot Keyboard Output,
        // or Output Report characteristics; CoreBluetooth implicitly appends a descriptor
        // that alters the GATT layout expected by host HID drivers.
        let controlPoint = CBMutableCharacteristic(
            type: HIDUUID.hidControlPoint,
            properties: .read,
            value: nil,
            permissions: .readEncryptionRequired
        )

        let protocolModeChar = CBMutableCharacteristic(
            type: HIDUUID.protocolMode,
            properties: [.read, .writeWithoutResponse],
            value: nil,
            permissions: [.readEncryptionRequired, .writeEncryptionRequired]
        )

        let hidInfo = CBMutableCharacteristic(
            type: HIDUUID.hidInformation,
            properties: .read,
            value: configuration.hidInfo.encoded,
            permissions: .readEncryptionRequired
        )

        let reportMap = CBMutableCharacteristic(
            type: HIDUUID.reportMap,
            properties: .read,
            value: activeProfile.reportMap,
            permissions: .readEncryptionRequired
        )
        if activeProfile.includeExternalBatteryReport {
            reportMap.descriptors = [
                CBMutableDescriptor(
                    type: HIDUUID.externalReportReference,
                    value: NSData(data: HIDUUID.externalBatteryReportReferenceValue)
                )
            ]
        }

        var characteristics: [CBMutableCharacteristic] = [controlPoint, protocolModeChar, hidInfo]
        if configuration.enableBootProtocol && activeProfile.supportsBootProtocol {
            characteristics.append(contentsOf: makeBootCharacteristics())
        }
        characteristics.append(reportMap)

        reportCharacteristics.removeAll()
        for ref in activeProfile.reports {
            let char = makeReportCharacteristic(for: ref)
            reportCharacteristics[ref] = char
            characteristics.append(char)
        }

        service.characteristics = characteristics
        return service
    }

    private func makeBootCharacteristics() -> [CBMutableCharacteristic] {
        let bootMouse = CBMutableCharacteristic(
            type: HIDUUID.bootMouseInputReport,
            properties: [.read, .notifyEncryptionRequired],
            value: nil,
            permissions: [.readEncryptionRequired, .writeEncryptionRequired]
        )
        let bootKeyboardIn = CBMutableCharacteristic(
            type: HIDUUID.bootKeyboardInputReport,
            properties: [.read, .notifyEncryptionRequired],
            value: nil,
            permissions: [.readEncryptionRequired, .writeEncryptionRequired]
        )
        let bootKeyboardOut = CBMutableCharacteristic(
            type: HIDUUID.bootKeyboardOutputReport,
            properties: [.read, .writeWithoutResponse, .write],
            value: nil,
            permissions: [.readEncryptionRequired, .writeEncryptionRequired]
        )
        bootMouseInputCharacteristic = bootMouse
        bootKeyboardInputCharacteristic = bootKeyboardIn
        bootKeyboardOutputCharacteristic = bootKeyboardOut
        return [bootMouse, bootKeyboardIn, bootKeyboardOut]
    }

    private func makeReportCharacteristic(for reference: HIDReportReference) -> CBMutableCharacteristic {
        let characteristic: CBMutableCharacteristic
        switch reference.reportType {
        case .input:
            characteristic = CBMutableCharacteristic(
                type: HIDUUID.report,
                properties: [.read, .notifyEncryptionRequired],
                value: nil,
                permissions: .readEncryptionRequired
            )
        case .output:
            characteristic = CBMutableCharacteristic(
                type: HIDUUID.report,
                properties: [.read, .writeWithoutResponse, .write],
                value: nil,
                permissions: [.readEncryptionRequired, .writeEncryptionRequired]
            )
        case .feature:
            characteristic = CBMutableCharacteristic(
                type: HIDUUID.report,
                properties: [.read, .write],
                value: nil,
                permissions: [.readEncryptionRequired, .writeEncryptionRequired]
            )
        }
        characteristic.descriptors = [
            CBMutableDescriptor(
                type: HIDUUID.reportReference,
                value: NSData(data: reference.encoded)
            )
        ]
        return characteristic
    }

    private func beginAdvertising() {
        guard let peripheralManager, !isAdvertising else { return }
        let name = effectiveAdvertisedName
        lastAdvertisingStartAt = Date()
        recordLog("Advertising", "Starting advertisement as \"\(name)\"")
        peripheralManager.startAdvertising([
            CBAdvertisementDataLocalNameKey: name,
            CBAdvertisementDataServiceUUIDsKey: [HIDUUID.advertisingHIDService]
        ])
    }

    private func bounceForegroundAdvertising(reason: String) {
        guard let peripheralManager, bluetoothState == .poweredOn, isServiceReady, shouldAdvertiseWhenReady else { return }
        advertisingBounceTask?.cancel()
        advertisingRetryTask?.cancel()
        advertisingRetryTask = nil
        advertisingRetryCount = 0

        recordLog("Advertising", "Refreshing foreground advertising (\(reason))")
        peripheralManager.stopAdvertising()
        isAdvertising = false

        advertisingBounceTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: Self.advertisingBounceGapNanoseconds)
            guard let self, !Task.isCancelled else { return }
            guard self.shouldAdvertiseWhenReady, self.bluetoothState == .poweredOn, self.isServiceReady else { return }
            self.beginAdvertising()
        }
    }

    private func armReconnectWatchdog() {
        guard isInForeground,
              shouldAdvertiseWhenReady,
              isServiceReady,
              connectedHosts.isEmpty,
              !isDiscoverableForNewHost else { return }
        guard reconnectWatchdogTask == nil else { return }
        reconnectWatchdogTask = Task { [weak self] in
            defer {
                self?.reconnectWatchdogTask = nil
            }
            for (index, delay) in Self.reconnectWatchdogStepDelaysNanoseconds.enumerated() {
                try? await Task.sleep(nanoseconds: delay)
                guard let self, !Task.isCancelled else { return }
                guard self.isInForeground,
                      self.shouldAdvertiseWhenReady,
                      self.bluetoothState == .poweredOn,
                      self.isServiceReady,
                      self.connectedHosts.isEmpty,
                      !self.isDiscoverableForNewHost else {
                    return
                }
                let step = index + 1
                self.bounceForegroundAdvertising(reason: "auto-reconnect watchdog #\(step)")
            }
        }
    }

    private func cancelReconnectWatchdog() {
        reconnectWatchdogTask?.cancel()
        reconnectWatchdogTask = nil
    }

    private func scheduleDiscoverableBadgeTimeout() {
        discoverableBadgeTask?.cancel()
        discoverableBadgeTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: Self.discoverableBadgeDurationNanoseconds)
            guard let self, !Task.isCancelled else { return }
            self.isDiscoverableForNewHost = false
            self.hostsBeforeDiscoverable.removeAll()
            self.discoverableBadgeTask = nil
            self.recordLog("Advertising", "60s discoverable pairing highlight finished (continuing foreground advertising)")
        }
    }

    private func cancelAutoReconnectTasks() {
        cancelReconnectWatchdog()
        discoverableBadgeTask?.cancel()
        discoverableBadgeTask = nil
        advertisingBounceTask?.cancel()
        advertisingBounceTask = nil
        advertisingRetryTask?.cancel()
        advertisingRetryTask = nil
    }

    // MARK: - Notification Delivery & Backpressure

    private func prepareHostTransition(leaving oldHostID: UUID?) {
        notificationQueue.removeAll()
        let needsMouseRelease = !cachedMouseReport.buttons.isEmpty
        let needsKeyboardRelease = cachedKeyboardReport != .released
        let needsConsumerRelease = cachedConsumerReport != .released
        let needsGamepadRelease = cachedGamepadReport != .neutral

        cachedMouseReport = .neutral
        cachedAbsoluteMouseReport = .centered
        cachedKeyboardReport = .released
        cachedConsumerReport = .released
        cachedGamepadReport = .neutral

        guard let oldHostID,
              needsMouseRelease || needsKeyboardRelease || needsConsumerRelease || needsGamepadRelease else {
            return
        }
        func queueRelease(_ value: Data, for characteristic: CBMutableCharacteristic?) {
            guard let characteristic,
                  subscribedByCharacteristic[ObjectIdentifier(characteristic)]?.contains(oldHostID) == true else { return }
            pendingHostReleases.removeAll { $0.hostID == oldHostID && $0.characteristic === characteristic }
            pendingHostReleases.append(PendingHostRelease(hostID: oldHostID, characteristic: characteristic, value: value))
        }
        var releasedMouseViaReport = false
        var releasedKeyboardViaReport = false
        for (reference, characteristic) in reportCharacteristics where reference.reportType == .input {
            let isSubscribed = subscribedByCharacteristic[ObjectIdentifier(characteristic)]?.contains(oldHostID) == true
            if needsMouseRelease && reference.reportIDValue == activeProfile.mouseInputReportID {
                if protocolMode != 0x00 && isSubscribed {
                    queueRelease(MouseReport.neutral.encoded, for: characteristic)
                    releasedMouseViaReport = true
                }
            } else if needsKeyboardRelease && reference.reportIDValue == activeProfile.keyboardInputReportID {
                if protocolMode != 0x00 && isSubscribed {
                    queueRelease(KeyboardReport.released.encoded, for: characteristic)
                    releasedKeyboardViaReport = true
                }
            } else if needsConsumerRelease && reference.reportIDValue == activeProfile.consumerInputReportID {
                queueRelease(ConsumerReport.released.encoded, for: characteristic)
            } else if needsGamepadRelease && reference.reportIDValue == activeProfile.gamepadInputReportID {
                queueRelease(GamepadReport.neutral.encoded(format: activeProfile.gamepadWireFormat), for: characteristic)
            }
        }
        if needsMouseRelease && (protocolMode == 0x00 || !releasedMouseViaReport) {
            queueRelease(MouseReport.neutral.bootEncoded, for: bootMouseInputCharacteristic)
        }
        if needsKeyboardRelease && (protocolMode == 0x00 || !releasedKeyboardViaReport) {
            queueRelease(KeyboardReport.released.encoded, for: bootKeyboardInputCharacteristic)
        }
        drainHostReleases()
    }

    private func drainHostReleases() {
        while isTransmitQueueReady, let release = pendingHostReleases.first {
            guard let central = centralInstances[release.hostID],
                  subscribedByCharacteristic[ObjectIdentifier(release.characteristic)]?.contains(release.hostID) == true else {
                pendingHostReleases.removeFirst()
                continue
            }
            guard sendValue(release.value, for: release.characteristic, explicitCentrals: [central]) else {
                isTransmitQueueReady = false
                return
            }
            pendingHostReleases.removeFirst()
        }
    }

    private func enqueueOrSend(_ notification: QueuedHIDNotification) {
        guard peripheralManager != nil else { return }
        if !isTransmitQueueReady || !pendingHostReleases.isEmpty || !notificationQueue.isEmpty {
            notificationQueue.enqueue(notification)
            return
        }
        if !deliver(notification) {
            isTransmitQueueReady = false
            notificationQueue.enqueue(notification)
        }
    }

    private func drainNotificationQueue() {
        guard peripheralManager != nil else { return }
        drainHostReleases()
        guard pendingHostReleases.isEmpty else { return }
        while isTransmitQueueReady, let next = notificationQueue.popFirst() {
            if !deliver(next) {
                isTransmitQueueReady = false
                notificationQueue.prepend(next)
                break
            }
        }
    }

    private func deliver(_ notification: QueuedHIDNotification) -> Bool {
        switch notification {
        case let .mouse(report, _):
            let reportChar = activeProfile.mouseInputReportID.flatMap {
                reportCharacteristics[HIDReportReference(rawReportID: $0, reportType: .input)]
            }
            let reportRecipients = reportChar.map(recipients(for:)) ?? []
            let reportRecipientIDs = Set(reportRecipients.map(\.identifier))
            var accepted = true
            if let reportChar, protocolMode != 0x00, !reportRecipients.isEmpty {
                accepted = sendValue(report.encoded, for: reportChar, explicitCentrals: reportRecipients) && accepted
            }
            if let bootChar = bootMouseInputCharacteristic {
                let bootSubscribers = recipients(for: bootChar)
                let allowedBootIDs = Set(
                    HIDBootProtocolRouting.bootRecipientIDs(
                        bootSubscriberIDs: bootSubscribers.map(\.identifier),
                        reportRecipientIDs: reportRecipientIDs,
                        protocolMode: protocolMode
                    )
                )
                let bootRecipients = bootSubscribers.filter { allowedBootIDs.contains($0.identifier) }
                if !bootRecipients.isEmpty {
                    accepted = sendValue(report.bootEncoded, for: bootChar, explicitCentrals: bootRecipients) && accepted
                }
            }
            return accepted

        case let .absoluteMouse(report, _):
            guard let id = activeProfile.absoluteMouseInputReportID,
                  let reportChar = reportCharacteristics[HIDReportReference(rawReportID: id, reportType: .input)] else {
                return true
            }
            return sendValue(report.encoded, for: reportChar)

        case let .keyboard(report):
            let reportChar = activeProfile.keyboardInputReportID.flatMap {
                reportCharacteristics[HIDReportReference(rawReportID: $0, reportType: .input)]
            }
            let reportRecipients = reportChar.map(recipients(for:)) ?? []
            let reportRecipientIDs = Set(reportRecipients.map(\.identifier))
            var accepted = true
            if let reportChar, protocolMode != 0x00, !reportRecipients.isEmpty {
                accepted = sendValue(report.encoded, for: reportChar, explicitCentrals: reportRecipients) && accepted
            }
            if let bootChar = bootKeyboardInputCharacteristic {
                let bootSubscribers = recipients(for: bootChar)
                let allowedBootIDs = Set(
                    HIDBootProtocolRouting.bootRecipientIDs(
                        bootSubscriberIDs: bootSubscribers.map(\.identifier),
                        reportRecipientIDs: reportRecipientIDs,
                        protocolMode: protocolMode
                    )
                )
                let bootRecipients = bootSubscribers.filter { allowedBootIDs.contains($0.identifier) }
                if !bootRecipients.isEmpty {
                    accepted = sendValue(report.encoded, for: bootChar, explicitCentrals: bootRecipients) && accepted
                }
            }
            return accepted

        case let .consumer(report):
            guard let id = activeProfile.consumerInputReportID,
                  let reportChar = reportCharacteristics[HIDReportReference(rawReportID: id, reportType: .input)] else {
                return true
            }
            return sendValue(report.encoded, for: reportChar)

        case let .gamepad(report, _):
            guard let id = activeProfile.gamepadInputReportID,
                  let reportChar = reportCharacteristics[HIDReportReference(rawReportID: id, reportType: .input)] else {
                return true
            }
            return sendValue(report.encoded(format: activeProfile.gamepadWireFormat), for: reportChar)

        case let .battery(level):
            guard let char = batteryLevelCharacteristic else { return true }
            return sendValue(Data([level]), for: char)
        }
    }

    private func sendValue(
        _ data: Data,
        for characteristic: CBMutableCharacteristic,
        explicitCentrals: [CBCentral]? = nil
    ) -> Bool {
        guard let peripheralManager else { return true }
        let targets = explicitCentrals ?? recipients(for: characteristic)
        guard !targets.isEmpty else { return true }
        return peripheralManager.updateValue(data, for: characteristic, onSubscribedCentrals: targets)
    }

    private func recipients(for characteristic: CBMutableCharacteristic) -> [CBCentral] {
        let key = ObjectIdentifier(characteristic)
        guard let subscribedIDs = subscribedByCharacteristic[key], !subscribedIDs.isEmpty else {
            return []
        }
        let activeIDs = Set(activeHosts.map(\.id))
        return subscribedIDs
            .filter { activeIDs.contains($0) }
            .compactMap { centralInstances[$0] }
    }

    // MARK: - GATT Cache Workaround

    /// Manually perturbs an auxiliary GATT service to make iOS emit a GATT Service Changed
    /// indication, forcing hosts with stale handle caches (such as iCloud-paired iPads or Windows)
    /// to re-discover our current Report Map and Report characteristics.
    public func triggerServiceChangedRefresh() {
        guard peripheralManager != nil, bluetoothState == .poweredOn, isServiceReady else {
            recordLog("GATT", "Skipped manual Service Changed refresh (service not ready)")
            return
        }
        staleCacheRefreshedHosts.removeAll()
        serviceChangedArmedHosts.removeAll()
        cycleServiceChanged(reason: "manual refresh requested", ignoreCooldown: true)
    }

    public func isHostTrackedWithoutHID(_ hostID: UUID) -> Bool {
        connectedHosts.contains { $0.id == hostID && !$0.isSubscribedToHID }
    }

    public func refreshAdvertisingForReconnect(reason: String) {
        guard peripheralManager != nil, bluetoothState == .poweredOn, isServiceReady else { return }
        shouldAdvertiseWhenReady = true
        wasExplicitlyStoppedByUser = false
        bounceForegroundAdvertising(reason: reason)
    }

    /// Schedules a bounded GATT Service Changed check when a peer connects over BLE ACL
    /// (either via explicit Central connect, iOS system connection event, or HID Exit Suspend)
    /// without subscribing to HID. Android's `bta_hh_le` caches bonded CCCDs across sleep/wake
    /// and iOS app restarts and sends zero ATT writes on reconnect until iOS emits Service Changed.
    public func handleBLEPeerConnected(
        _ hostID: UUID,
        isExplicitConnect: Bool,
        isWakeExitSuspend: Bool = false
    ) {
        if isUnsupportedHost(hostID) {
            evictUnsupportedHost(hostID, name: peerNameLookup?(hostID))
            return
        }
        let hasActiveOrStartingWindowsHost = connectedHosts.contains { host in
            host.id != hostID && hostDeviceType(for: host.id) == .windows
        }
        let schedule = BLEPeerWakeRecoveryPolicy.retrySchedule(
            enableWorkaround: enableServiceChangedWorkaround,
            isSubscribedToHID: isHostSubscribedToHID(hostID),
            isExplicitConnect: isExplicitConnect,
            isKnownHost: knownHost(for: hostID) != nil,
            isWakeExitSuspend: isWakeExitSuspend,
            hostDeviceType: hostDeviceType(for: hostID),
            hasActiveOrStartingWindowsHost: hasActiveOrStartingWindowsHost
        )
        guard !schedule.isEmpty else { return }

        peerServiceChangedTasks[hostID]?.cancel()
        peerServiceChangedTasks[hostID] = Task { [weak self] in
            for (index, step) in schedule.enumerated() {
                try? await Task.sleep(nanoseconds: step.delayNanoseconds)
                guard let self, !Task.isCancelled else { return }
                guard !self.isHostSubscribedToHID(hostID) else {
                    self.peerServiceChangedTasks.removeValue(forKey: hostID)
                    return
                }
                if self.isServiceReady {
                    let triggerKind = isWakeExitSuspend
                        ? "woke from suspend"
                        : (isExplicitConnect ? "explicit sync" : "BLE-connected")
                    self.cycleServiceChanged(
                        reason: "peer \(self.shortID(hostID)) \(triggerKind) without HID subscription (attempt \(index + 1)/\(schedule.count))",
                        ignoreCooldown: step.ignoreCooldown
                    )
                }
            }
            self?.peerServiceChangedTasks.removeValue(forKey: hostID)
        }
    }

    public func handleBLEPeerDisconnected(_ hostID: UUID) {
        peerServiceChangedTasks[hostID]?.cancel()
        peerServiceChangedTasks.removeValue(forKey: hostID)
        serviceChangedArmedHosts.remove(hostID)
        if let index = connectedHosts.firstIndex(where: { $0.id == hostID && !$0.isSubscribedToHID }) {
            connectedHosts.remove(at: index)
            centralInstances.removeValue(forKey: hostID)
            recordLog("Host", "Cleared unsubscribed BLE peer \(shortID(hostID)) on disconnect")
        }
    }

    private func scheduleStartupServiceChangedCheckIfNeeded() {
        guard enableServiceChangedWorkaround, !hasEmittedStartupServiceChanged else { return }
        startupServiceChangedTask?.cancel()
        startupServiceChangedTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: Self.startupServiceChangedDelayNanoseconds)
            guard let self, !Task.isCancelled else { return }
            self.startupServiceChangedTask = nil
            let subscribedIDs = Set(self.connectedHosts.filter(\.isSubscribedToHID).map(\.id))
            let trackedIDs = Set(self.connectedHosts.map(\.id))
            guard BLEStartupServiceChangedPolicy.shouldEmitStartupRefresh(
                enableWorkaround: self.enableServiceChangedWorkaround,
                hasEmittedForCurrentSession: self.hasEmittedStartupServiceChanged,
                focusedHostID: self.focusedHostID,
                knownHosts: self.knownHosts,
                subscribedHostIDs: subscribedIDs,
                trackedHostIDs: trackedIDs
            ) else {
                return
            }
            self.hasEmittedStartupServiceChanged = true
            self.cycleServiceChanged(
                reason: "startup refresh for silent bonded host reconnect",
                ignoreCooldown: false
            )
        }
    }

    private func scheduleForegroundFocusedHostRefreshIfNeeded() {
        guard enableServiceChangedWorkaround,
              let focusedHostID,
              knownHost(for: focusedHostID) != nil,
              !isHostSubscribedToHID(focusedHostID) else { return }
        handleBLEPeerConnected(focusedHostID, isExplicitConnect: false)
    }

    private var expectedInputReportIDs: Set<UInt8> {
        Set(activeProfile.reports.filter { $0.reportType == .input }.map(\.reportIDValue))
    }

    private func scheduleStaleCacheCheck(for hostID: UUID) {
        guard enableServiceChangedWorkaround,
              !reportMapReadHosts.contains(hostID),
              !staleCacheRefreshedHosts.contains(hostID) else { return }
        staleCacheCheckTasks[hostID]?.cancel()
        staleCacheCheckTasks[hostID] = Task { [weak self] in
            try? await Task.sleep(nanoseconds: Self.staleCacheCheckDelayNanoseconds)
            guard let self, !Task.isCancelled else { return }
            self.staleCacheCheckTasks.removeValue(forKey: hostID)
            guard let host = self.connectedHosts.first(where: { $0.id == hostID }) else { return }
            if BLEStaleGATTCachePolicy.shouldRefreshForSubscribedHost(
                enableWorkaround: self.enableServiceChangedWorkaround,
                hasReadReportMapInSession: self.reportMapReadHosts.contains(hostID),
                hasAlreadyRefreshedHost: self.staleCacheRefreshedHosts.contains(hostID),
                subscribedInputReportIDs: host.subscribedInputReportIDs,
                expectedInputReportIDs: self.expectedInputReportIDs,
                isTriggeredByExplicitHostFocus: false
            ) {
                self.staleCacheRefreshedHosts.insert(hostID)
                self.cycleServiceChanged(
                    reason: "host \(self.shortID(hostID)) subscribed without reading Report Map (\(host.subscribedInputReportIDs.count)/\(self.expectedInputReportIDs.count) reports)",
                    ignoreCooldown: true
                )
            }
        }
    }

    private func scheduleServiceChangedCheck(for hostID: UUID) {
        guard enableServiceChangedWorkaround,
              !isHostSubscribedToHID(hostID),
              !reportMapReadHosts.contains(hostID),
              hostDeviceType(for: hostID) != .windows,
              !connectedHosts.contains(where: { hostDeviceType(for: $0.id) == .windows }),
              !serviceChangedArmedHosts.contains(hostID) else { return }
        serviceChangedArmedHosts.insert(hostID)
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: Self.serviceChangedDelayNanoseconds)
            self?.triggerServiceChangedIfHostUnsubscribed(hostID)
        }
    }

    private func triggerServiceChangedIfHostUnsubscribed(_ hostID: UUID) {
        guard !isHostSubscribedToHID(hostID),
              !reportMapReadHosts.contains(hostID),
              hostDeviceType(for: hostID) != .windows,
              !connectedHosts.contains(where: { hostDeviceType(for: $0.id) == .windows }) else {
            return
        }
        cycleServiceChanged(reason: "host \(shortID(hostID)) did not subscribe to HID", ignoreCooldown: false)
    }

    private func isHostSubscribedToHID(_ hostID: UUID) -> Bool {
        connectedHosts.first(where: { $0.id == hostID })?.isSubscribedToHID ?? false
    }

    private func cycleServiceChanged(reason: String, ignoreCooldown: Bool) {
        guard let peripheralManager, bluetoothState == .poweredOn, isServiceReady else { return }
        let now = Date()
        if !ignoreCooldown,
           let last = lastServiceChangedAt,
           now.timeIntervalSince(last) < Self.serviceChangedCooldownSeconds {
            return
        }
        lastServiceChangedAt = now

        if let existing = serviceChangedDummyService {
            serviceChangedReaddTask?.cancel()
            peripheralManager.remove(existing)
            serviceChangedDummyService = nil
            serviceChangedReaddTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 150_000_000)
                guard let self, !Task.isCancelled else { return }
                guard let pm = self.peripheralManager, self.bluetoothState == .poweredOn, self.isServiceReady else { return }
                let fresh = Self.makeServiceChangedTriggerService()
                self.serviceChangedDummyService = fresh
                pm.add(fresh)
            }
        } else {
            let fresh = Self.makeServiceChangedTriggerService()
            serviceChangedDummyService = fresh
            peripheralManager.add(fresh)
        }
        recordLog("GATT", "Emitted Service Changed (\(reason))")
    }

    private static func makeServiceChangedTriggerService() -> CBMutableService {
        let dummy = CBMutableService(type: HIDUUID.serviceChangedTriggerService, primary: true)
        dummy.characteristics = [
            CBMutableCharacteristic(
                type: HIDUUID.serviceChangedTriggerCharacteristic,
                properties: [.read, .notifyEncryptionRequired],
                value: nil,
                permissions: .readEncryptionRequired
            )
        ]
        return dummy
    }

    // MARK: - Helpers

    private func resetPublishedServicesState() {
        cancelAutoReconnectTasks()
        isAdvertising = false
        isDiscoverableForNewHost = false
        isAdvertisingAsleep = false
        isServiceReady = false
        isTransmitQueueReady = true
        lastAdvertisingStartAt = nil
        advertisingRetryCount = 0
        hostsBeforeDiscoverable.removeAll()
        protocolMode = 0x01
        notificationQueue.removeAll()
        pendingHostReleases.removeAll()
        cachedMouseReport = .neutral
        cachedAbsoluteMouseReport = .centered
        cachedKeyboardReport = .released
        cachedConsumerReport = .released
        cachedGamepadReport = .neutral
        batteryService = nil
        deviceInfoService = nil
        hidService = nil
        serviceChangedDummyService = nil
        serviceChangedArmedHosts.removeAll()
        reportMapReadHosts.removeAll()
        staleCacheRefreshedHosts.removeAll()
        for task in staleCacheCheckTasks.values { task.cancel() }
        staleCacheCheckTasks.removeAll()
        for task in peerServiceChangedTasks.values { task.cancel() }
        peerServiceChangedTasks.removeAll()
        startupServiceChangedTask?.cancel()
        startupServiceChangedTask = nil
        serviceChangedReaddTask?.cancel()
        serviceChangedReaddTask = nil
        hasEmittedStartupServiceChanged = false
        lastServiceChangedAt = nil
        batteryLevelCharacteristic = nil
        bootMouseInputCharacteristic = nil
        bootKeyboardInputCharacteristic = nil
        bootKeyboardOutputCharacteristic = nil
        reportCharacteristics.removeAll()
        centralInstances.removeAll()
        subscribedByCharacteristic.removeAll()
        connectedHosts.removeAll()
        hostLEDState = []
    }

    private func resetInternalState() {
        peripheralManager?.stopAdvertising()
        peripheralManager?.removeAllServices()
        peripheralManager = nil
        needsServiceReinstallAfterRadioReset = false
        resetPublishedServicesState()
    }

    /// Centralizes CoreBluetooth radio state transitions so `.poweredOff` / `.resetting`
    /// immediately clears stale host subscriptions and GATT handles (which CoreBluetooth drops
    /// without firing `didUnsubscribeFrom`), forcing a clean `Battery -> DIS -> HID` reinstall
    /// when Bluetooth returns to `.poweredOn`.
    func handleBluetoothStateUpdate(_ state: CBManagerState) {
        let previousState = bluetoothState
        bluetoothState = state
        recordLog("State", "Bluetooth state -> \(Self.describe(state: state))")

        if state == .poweredOn {
            if shouldAdvertiseWhenReady {
                if !isServiceReady {
                    installServices()
                } else {
                    beginAdvertising()
                }
            }
            onBluetoothPoweredOn?(shouldAdvertiseWhenReady)
            return
        }

        if previousState == .poweredOn || isServiceReady || !connectedHosts.isEmpty || batteryService != nil {
            needsServiceReinstallAfterRadioReset = true
        }
        resetPublishedServicesState()
        onBluetoothUnavailable?()
    }

    var isPendingServiceReinstallAfterRadioReset: Bool {
        needsServiceReinstallAfterRadioReset
    }

    func applyTestConnectedSession(
        hosts: [ConnectedHost],
        serviceReady: Bool = true,
        advertising: Bool = true,
        discoverable: Bool = false,
        shouldAdvertise: Bool = true,
        ledState: KeyboardLEDState = []
    ) {
        bluetoothState = .poweredOn
        shouldAdvertiseWhenReady = shouldAdvertise
        isServiceReady = serviceReady
        isAdvertising = advertising
        isDiscoverableForNewHost = discoverable
        connectedHosts = hosts
        hostLEDState = ledState
    }

    private func ensureHostTracked(_ central: CBCentral) {
        centralInstances[central.identifier] = central
        if !connectedHosts.contains(where: { $0.id == central.identifier }) {
            let initialPaused = routingPreference.shouldStartPaused(for: central.identifier)
            connectedHosts.append(ConnectedHost(id: central.identifier, isPaused: initialPaused))
            recordLog(
                "Host",
                "Tracked central \(shortID(central.identifier))\(initialPaused ? " (paused by saved preference)" : "")"
            )
        }
    }

    private func reportReference(for characteristic: CBCharacteristic) -> HIDReportReference? {
        for (ref, mutableChar) in reportCharacteristics where mutableChar === (characteristic as AnyObject) {
            return ref
        }
        if characteristic.uuid == HIDUUID.report,
           let descriptor = (characteristic as? CBMutableCharacteristic)?
               .descriptors?
               .first(where: { $0.uuid == HIDUUID.reportReference }),
           let data = descriptor.value as? Data,
           data.count >= 2,
           let reportType = HIDReportType(rawValue: data[data.startIndex + 1]) {
            return HIDReportReference(rawReportID: data[data.startIndex], reportType: reportType)
        }
        return nil
    }

    private func resolveReadValue(for request: CBATTRequest) -> Data? {
        let isActive = activeHosts.contains { $0.id == request.central.identifier }
        switch request.characteristic.uuid {
        case HIDUUID.batteryLevel:
            return Data([batteryLevel])
        case HIDUUID.hidInformation:
            return configuration.hidInfo.encoded
        case HIDUUID.reportMap:
            return activeProfile.reportMap
        case HIDUUID.protocolMode:
            return Data([protocolMode])
        case HIDUUID.manufacturerNameString:
            return Data(effectiveManufacturer.utf8)
        case HIDUUID.modelNumberString:
            return Data(effectiveModelNumber.utf8)
        case HIDUUID.serialNumberString:
            return Data((activeProfile.serialNumberOverride ?? "").utf8)
        case HIDUUID.firmwareRevisionString:
            return Data((activeProfile.firmwareRevisionOverride ?? "").utf8)
        case HIDUUID.pnpID:
            return effectivePnPID.encoded
        case HIDUUID.bootMouseInputReport:
            return (isActive ? cachedMouseReport : .neutral).bootEncoded
        case HIDUUID.bootKeyboardInputReport:
            return (isActive ? cachedKeyboardReport : .released).encoded
        case HIDUUID.bootKeyboardOutputReport:
            return Data([hostLEDState.rawValue])
        case HIDUUID.report:
            guard let ref = reportReference(for: request.characteristic) else { return Data() }
            if ref.reportType == .input {
                if ref.reportIDValue == activeProfile.mouseInputReportID {
                    return (isActive ? cachedMouseReport : .neutral).encoded
                } else if ref.reportIDValue == activeProfile.absoluteMouseInputReportID {
                    return (isActive ? cachedAbsoluteMouseReport : .centered).encoded
                } else if ref.reportIDValue == activeProfile.keyboardInputReportID {
                    return (isActive ? cachedKeyboardReport : .released).encoded
                } else if ref.reportIDValue == activeProfile.consumerInputReportID {
                    return (isActive ? cachedConsumerReport : .released).encoded
                } else if ref.reportIDValue == activeProfile.gamepadInputReportID {
                    return (isActive ? cachedGamepadReport : .neutral).encoded(format: activeProfile.gamepadWireFormat)
                }
            } else if ref.reportType == .output {
                if ref.reportIDValue == activeProfile.keyboardLEDReportID {
                    return Data([hostLEDState.rawValue])
                }
            }
            return Data()
        default:
            return Data()
        }
    }

    private func processWriteRequest(_ request: CBATTRequest) {
        guard let payload = request.value else { return }
        switch request.characteristic.uuid {
        case HIDUUID.bootKeyboardOutputReport:
            if let byte = payload.first {
                hostLEDState = KeyboardLEDState(rawValue: byte)
                recordLog("Keyboard", "Boot LEDs updated: 0x\(String(format: "%02X", byte))")
            }
        case HIDUUID.report:
            guard let ref = reportReference(for: request.characteristic), ref.reportType == .output else { return }
            if ref.reportIDValue == activeProfile.keyboardLEDReportID {
                if let byte = payload.first {
                    hostLEDState = KeyboardLEDState(rawValue: byte)
                    recordLog("Keyboard", "Host LEDs updated: 0x\(String(format: "%02X", byte))")
                }
            } else if ref.reportIDValue == activeProfile.gamepadRumbleReportID {
                if let command = GamepadRumbleCommand(data: payload) {
                    recordLog("Rumble", "Host rumble L=\(command.leftMotor) R=\(command.rightMotor) \(command.durationMilliseconds)ms")
                    onGamepadRumble?(command)
                }
            }
        case HIDUUID.protocolMode:
            if let mode = payload.first, mode <= 0x01 {
                protocolMode = mode
                recordLog("GATT", "Protocol Mode set to \(mode == 0 ? "Boot" : "Report")")
            }
        case HIDUUID.hidControlPoint:
            if let command = payload.first {
                recordLog("GATT", "HID Control Point command: \(command == 0 ? "Suspend" : "Exit Suspend")")
                if command == 0x01 && !isHostSubscribedToHID(request.central.identifier) {
                    serviceChangedArmedHosts.remove(request.central.identifier)
                    handleBLEPeerConnected(
                        request.central.identifier,
                        isExplicitConnect: false,
                        isWakeExitSuspend: true
                    )
                }
            }
        default:
            break
        }
    }

    private func recordLog(_ category: String, _ message: String) {
        logger.info("[\(category, privacy: .public)] \(message, privacy: .public)")
        diagnosticLogs.append(DiagnosticEntry(category: category, message: message))
        if diagnosticLogs.count > maxDiagnosticLogs {
            diagnosticLogs.removeFirst(diagnosticLogs.count - maxDiagnosticLogs)
        }
    }

    private func shortID(_ uuid: UUID) -> String {
        String(uuid.uuidString.prefix(8))
    }
}

// MARK: - CBPeripheralManagerDelegate

extension BLEHIDPeripheralManager: @preconcurrency CBPeripheralManagerDelegate {
    public func peripheralManagerDidUpdateState(_ peripheral: CBPeripheralManager) {
        handleBluetoothStateUpdate(peripheral.state)
    }

    public func peripheralManager(_ peripheral: CBPeripheralManager, didAdd service: CBService, error: Error?) {
        if let error {
            lastError = error.localizedDescription
            recordLog("Error", "Failed to add service \(service.uuid): \(error.localizedDescription)")
            if !isServiceReady {
                batteryService = nil
                deviceInfoService = nil
                hidService = nil
            }
            return
        }
        recordLog("GATT", "Added service \(service.uuid)")
        switch service.uuid {
        case HIDUUID.batteryService:
            let dis = makeDeviceInfoService()
            deviceInfoService = dis
            peripheral.add(dis)
        case HIDUUID.deviceInformationService:
            let hid = makeHIDService(including: batteryService)
            hidService = hid
            peripheral.add(hid)
        case HIDUUID.hidService:
            isServiceReady = true
            if shouldAdvertiseWhenReady {
                beginAdvertising()
                if isInForeground && connectedHosts.isEmpty && !isDiscoverableForNewHost {
                    armReconnectWatchdog()
                }
            }
            scheduleStartupServiceChangedCheckIfNeeded()
        default:
            break
        }
    }

    public func peripheralManagerDidStartAdvertising(_ peripheral: CBPeripheralManager, error: Error?) {
        if let error {
            isAdvertising = false
            lastError = error.localizedDescription
            recordLog("Error", "Advertising failed: \(error.localizedDescription)")
            if shouldAdvertiseWhenReady,
               bluetoothState == .poweredOn,
               isServiceReady,
               advertisingRetryCount < Self.maxAdvertisingRetries {
                advertisingRetryCount += 1
                let attempt = advertisingRetryCount
                recordLog("Advertising", "Scheduling retry #\(attempt) after transient start error")
                advertisingRetryTask?.cancel()
                advertisingRetryTask = Task { [weak self] in
                    try? await Task.sleep(nanoseconds: Self.advertisingRetryDelayNanoseconds)
                    guard let self, !Task.isCancelled else { return }
                    guard self.shouldAdvertiseWhenReady, self.bluetoothState == .poweredOn, self.isServiceReady else { return }
                    self.beginAdvertising()
                }
            }
        } else {
            advertisingRetryCount = 0
            advertisingRetryTask?.cancel()
            advertisingRetryTask = nil
            isAdvertising = true
            isAdvertisingAsleep = false
            lastAdvertisingStartAt = Date()
            lastError = nil
            recordLog("Advertising", "Advertising active as \"\(effectiveAdvertisedName)\"")
        }
    }

    public func peripheralManager(
        _ peripheral: CBPeripheralManager,
        central: CBCentral,
        didSubscribeTo characteristic: CBCharacteristic
    ) {
        if isUnsupportedHost(central.identifier) {
            evictUnsupportedHost(central.identifier, name: peerNameLookup?(central.identifier))
            return
        }
        ensureHostTracked(central)
        cancelReconnectWatchdog()
        let charID = ObjectIdentifier(characteristic)
        subscribedByCharacteristic[charID, default: []].insert(central.identifier)
        let subscribedRef = reportReference(for: characteristic)
        if let index = connectedHosts.firstIndex(where: { $0.id == central.identifier }) {
            connectedHosts[index].subscribedCharacteristics.insert(characteristic.uuid.uuidString)
            if let subscribedRef, subscribedRef.reportType == .input {
                connectedHosts[index].subscribedInputReportIDs.insert(subscribedRef.reportIDValue)
            }
            if connectedHosts[index].isSubscribedToHID {
                lastError = nil
                rememberHost(central.identifier, name: nil)
                serviceChangedArmedHosts.remove(central.identifier)
                peerServiceChangedTasks[central.identifier]?.cancel()
                peerServiceChangedTasks.removeValue(forKey: central.identifier)
                let isNewlyDiscoveredHost = isDiscoverableForNewHost && !hostsBeforeDiscoverable.contains(central.identifier)
                if isNewlyDiscoveredHost {
                    isDiscoverableForNewHost = false
                    hostsBeforeDiscoverable.removeAll()
                    discoverableBadgeTask?.cancel()
                    discoverableBadgeTask = nil
                }
                if (focusedHostID == nil && autoSelectFirstHost) || (isNewlyDiscoveredHost && activeHosts.isEmpty) {
                    focusHost(central.identifier)
                }
                scheduleStaleCacheCheck(for: central.identifier)
                onHostSubscribedToHID?(central.identifier)
            }
        }
        recordLog(
            "Subscribe",
            "\(shortID(central.identifier)) subscribed to \(characteristic.uuid)\(subscribedRef.map { " (reportID=\($0.reportIDValue))" } ?? "")"
        )

        // Push a baseline report immediately on subscription; Apple & Windows hosts may wait
        // for an initial notification on every subscribed input report before completing HID init.
        let isActive = activeHosts.contains { $0.id == central.identifier }
        if let ref = subscribedRef,
           let mutableChar = reportCharacteristics[ref],
           ref.reportType == .input {
            if ref.reportIDValue == activeProfile.mouseInputReportID {
                _ = sendValue((isActive ? cachedMouseReport : .neutral).encoded, for: mutableChar, explicitCentrals: [central])
            } else if ref.reportIDValue == activeProfile.absoluteMouseInputReportID {
                _ = sendValue((isActive ? cachedAbsoluteMouseReport : .centered).encoded, for: mutableChar, explicitCentrals: [central])
            } else if ref.reportIDValue == activeProfile.keyboardInputReportID {
                _ = sendValue((isActive ? cachedKeyboardReport : .released).encoded, for: mutableChar, explicitCentrals: [central])
            } else if ref.reportIDValue == activeProfile.consumerInputReportID {
                _ = sendValue((isActive ? cachedConsumerReport : .released).encoded, for: mutableChar, explicitCentrals: [central])
            } else if ref.reportIDValue == activeProfile.gamepadInputReportID {
                _ = sendValue((isActive ? cachedGamepadReport : .neutral).encoded(format: activeProfile.gamepadWireFormat), for: mutableChar, explicitCentrals: [central])
            }
        } else if characteristic.uuid == HIDUUID.bootMouseInputReport, let bootChar = bootMouseInputCharacteristic {
            _ = sendValue((isActive ? cachedMouseReport : .neutral).bootEncoded, for: bootChar, explicitCentrals: [central])
        } else if characteristic.uuid == HIDUUID.bootKeyboardInputReport, let bootChar = bootKeyboardInputCharacteristic {
            _ = sendValue((isActive ? cachedKeyboardReport : .released).encoded, for: bootChar, explicitCentrals: [central])
        } else if characteristic.uuid == HIDUUID.batteryLevel, let batteryChar = batteryLevelCharacteristic {
            _ = sendValue(Data([batteryLevel]), for: batteryChar, explicitCentrals: [central])
        }
    }

    public func peripheralManager(
        _ peripheral: CBPeripheralManager,
        central: CBCentral,
        didUnsubscribeFrom characteristic: CBCharacteristic
    ) {
        let charID = ObjectIdentifier(characteristic)
        subscribedByCharacteristic[charID]?.remove(central.identifier)
        recordLog("Subscribe", "\(shortID(central.identifier)) unsubscribed from \(characteristic.uuid)")

        let stillSubscribedToAny = subscribedByCharacteristic.values.contains { $0.contains(central.identifier) }
        if !stillSubscribedToAny {
            connectedHosts.removeAll { $0.id == central.identifier }
            centralInstances.removeValue(forKey: central.identifier)
            pendingHostReleases.removeAll { $0.hostID == central.identifier }
            serviceChangedArmedHosts.remove(central.identifier)
            reportMapReadHosts.remove(central.identifier)
            staleCacheRefreshedHosts.remove(central.identifier)
            staleCacheCheckTasks[central.identifier]?.cancel()
            staleCacheCheckTasks.removeValue(forKey: central.identifier)
            peerServiceChangedTasks[central.identifier]?.cancel()
            peerServiceChangedTasks.removeValue(forKey: central.identifier)
            if isTransmitQueueReady && (!pendingHostReleases.isEmpty || !notificationQueue.isEmpty) {
                drainNotificationQueue()
            }
            if connectedHosts.isEmpty {
                hostLEDState = []
                protocolMode = 0x01
                if isInForeground && shouldAdvertiseWhenReady && bluetoothState == .poweredOn && isServiceReady {
                    bounceForegroundAdvertising(reason: "last host disconnected")
                    armReconnectWatchdog()
                }
            }
        } else if let index = connectedHosts.firstIndex(where: { $0.id == central.identifier }) {
            if let ref = reportReference(for: characteristic), ref.reportType == .input {
                connectedHosts[index].subscribedInputReportIDs.remove(ref.reportIDValue)
            }
            let stillHasUUID = subscribedByCharacteristic.contains { key, ids in
                guard ids.contains(central.identifier) else { return false }
                return characteristicMatches(objectID: key, uuid: characteristic.uuid)
            }
            if !stillHasUUID {
                connectedHosts[index].subscribedCharacteristics.remove(characteristic.uuid.uuidString)
            }
        }
    }

    public func peripheralManagerIsReady(toUpdateSubscribers peripheral: CBPeripheralManager) {
        isTransmitQueueReady = true
        drainNotificationQueue()
    }

    public func peripheralManager(_ peripheral: CBPeripheralManager, didReceiveRead request: CBATTRequest) {
        let ignored = isUnsupportedHost(request.central.identifier)
        if !ignored {
            ensureHostTracked(request.central)
            if request.characteristic.uuid == HIDUUID.reportMap {
                reportMapReadHosts.insert(request.central.identifier)
                staleCacheCheckTasks[request.central.identifier]?.cancel()
                staleCacheCheckTasks.removeValue(forKey: request.central.identifier)
                if let index = connectedHosts.firstIndex(where: { $0.id == request.central.identifier }) {
                    connectedHosts[index].hasReadReportMap = true
                }
                if request.offset == 0 {
                    recordLog("GATT", "\(shortID(request.central.identifier)) read fresh Report Map (\(activeProfile.reportMap.count)B)")
                }
            }
            scheduleServiceChangedCheck(for: request.central.identifier)
        }
        guard let value = resolveReadValue(for: request) else {
            peripheral.respond(to: request, withResult: .invalidAttributeValueLength)
            return
        }
        guard request.offset <= value.count else {
            peripheral.respond(to: request, withResult: .invalidOffset)
            return
        }
        request.value = value.subdata(in: request.offset ..< value.count)
        peripheral.respond(to: request, withResult: .success)
    }

    public func peripheralManager(_ peripheral: CBPeripheralManager, didReceiveWrite requests: [CBATTRequest]) {
        for request in requests {
            if isUnsupportedHost(request.central.identifier) {
                continue
            }
            ensureHostTracked(request.central)
            scheduleServiceChangedCheck(for: request.central.identifier)
            processWriteRequest(request)
        }
        if let first = requests.first {
            peripheral.respond(to: first, withResult: .success)
        }
    }

    private func characteristicMatches(objectID: ObjectIdentifier, uuid: CBUUID) -> Bool {
        let allKnown: [CBMutableCharacteristic?] =
            Array(reportCharacteristics.values) + [
                batteryLevelCharacteristic,
                bootMouseInputCharacteristic,
                bootKeyboardInputCharacteristic,
                bootKeyboardOutputCharacteristic
            ]
        return allKnown.compactMap { $0 }.contains {
            ObjectIdentifier($0) == objectID && $0.uuid == uuid
        }
    }

    public static func describe(state: CBManagerState) -> String {
        switch state {
        case .unknown: return "Unknown"
        case .resetting: return "Resetting"
        case .unsupported: return "Unsupported"
        case .unauthorized: return "Unauthorized"
        case .poweredOff: return "Powered Off"
        case .poweredOn: return "Powered On"
        @unknown default: return "State(\(state.rawValue))"
        }
    }
}
