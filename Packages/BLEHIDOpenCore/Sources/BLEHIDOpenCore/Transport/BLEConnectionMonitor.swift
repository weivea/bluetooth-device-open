import Combine
import CoreBluetooth
import Foundation
import os

public struct NearbyBLEDevice: Identifiable, Sendable, Equatable {
    public let id: UUID
    public var name: String
    public var rssi: Int
    public var isConnectable: Bool
    public var isConnected: Bool

    public init(id: UUID, name: String, rssi: Int, isConnectable: Bool, isConnected: Bool = false) {
        self.id = id
        self.name = name
        self.rssi = rssi
        self.isConnectable = isConnectable
        self.isConnected = isConnected
    }
}

/// Companion `CBCentralManager` that registers iOS BLE connection events before
/// the HID peripheral service starts, exposes optional nearby-host discovery, and
/// performs low-power Reverse-BLE handshakes with `WindowsCompanion` beacons to
/// revive phantom Windows `0x1812` HID nodes even after iOS RPA rotation.
@MainActor
public final class BLEConnectionMonitor: NSObject, ObservableObject {
    @Published public private(set) var state: CBManagerState = .unknown
    @Published public private(set) var isScanning: Bool = false
    @Published public private(set) var isScanningCompanionBeacon: Bool = false
    @Published public private(set) var nearbyDevices: [NearbyBLEDevice] = []
    @Published public private(set) var connectingPeerIDs: Set<UUID> = []
    @Published public private(set) var connectedPeerIDs: Set<UUID> = []
    @Published public private(set) var lastError: String?
    public var onConnectionEnded: (@MainActor (UUID) -> Void)?
    public var onPeerConnected: (@MainActor (UUID) -> Void)?
    public var onSystemPeerConnected: (@MainActor (UUID) -> Void)?
    public var onPeerNameUpdated: (@MainActor (UUID, String) -> Void)?
    public var onPeerSignalsUpdated: (@MainActor (UUID, HostDeviceSignals) -> Void)?
    public var onCentralPoweredOn: (@MainActor () -> Void)?

    private static let appleServiceUUIDs: [CBUUID] = [
        CBUUID(string: "D0611E78-BBB4-4591-A5F8-487910AE4366"), // Apple Continuity
        CBUUID(string: "7905F431-B5CE-4E99-A40F-4B1E122D00D0"), // ANCS
        CBUUID(string: "89D3502B-0F36-433A-8EF4-C502AD55F8DC")  // AMS
    ]
    private static let autoStopScanNanoseconds: UInt64 = 15_000_000_000
    private static let connectTimeoutNanoseconds: UInt64 = 15_000_000_000
    private static let companionScanWindowNanoseconds: UInt64 = 25_000_000_000
    private static let companionHandshakeHoldNanoseconds: UInt64 = 12_000_000_000
    private static let companionPostHIDSubscribeHoldNanoseconds: UInt64 = 2_500_000_000
    private static let companionPeerCooldownSeconds: TimeInterval = 20.0

    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "BLEHIDOpenCore",
        category: "BLEConnectionMonitor"
    )
    private var centralManager: CBCentralManager?
    private var discoveredPeripherals: [UUID: CBPeripheral] = [:]
    private var knownNames: [UUID: String] = [:]
    private var manufacturerCompanyIDs: [UUID: UInt16] = [:]
    private var companionBeaconPeerIDs: Set<UUID> = []
    private var watchedConnectionEventPeerIDs: [UUID] = []
    private var scanTimeoutTask: Task<Void, Never>?
    private var connectTimeoutTasks: [UUID: Task<Void, Never>] = [:]

    // Reverse-BLE companion handshake state
    private var wantsCompanionScanWhenPoweredOn = false
    private var companionScanTimeoutTask: Task<Void, Never>?
    private var companionHandshakePeers: Set<UUID> = []
    private var companionReleaseTasks: [UUID: Task<Void, Never>] = [:]
    private var lastCompanionHandshakeAt: [UUID: Date] = [:]

    public override init() {
        super.init()
    }

    /// Best-effort lookup of a peer's advertised or system-known Bluetooth name by UUID.
    /// On Apple devices, `CBCentral.identifier` often matches `CBPeripheral.identifier`
    /// for the same peer, allowing automatic host labeling.
    private static let systemConnectedNameQueryServices: [CBUUID] = [
        CBUUID(string: "180F"), // Battery Service
        CBUUID(string: "180A"), // Device Information
        CBUUID(string: "1805"), // Current Time Service
        CBUUID(string: "D0611E78-BBB4-4591-A5F8-487910AE4366"), // Apple Continuity
        CBUUID(string: "7905F431-B5CE-4E99-A40F-4B1E122D00D0"), // ANCS
        CBUUID(string: "89D3502B-0F36-433A-8EF4-C502AD55F8DC")  // AMS
    ]

    private func seedConnectedPeripheralNames(from central: CBCentralManager) {
        let connected = central.retrieveConnectedPeripherals(withServices: Self.systemConnectedNameQueryServices)
        for peripheral in connected {
            discoveredPeripherals[peripheral.identifier] = peripheral
            if let name = peripheral.name, !name.isEmpty {
                knownNames[peripheral.identifier] = name
            }
        }
    }

    public func knownName(for identifier: UUID) -> String? {
        if let cached = knownNames[identifier], !cached.isEmpty {
            return cached
        }
        if let peripheral = discoveredPeripherals[identifier], let name = peripheral.name, !name.isEmpty {
            knownNames[identifier] = name
            return name
        }
        if let centralManager,
           let retrieved = centralManager.retrievePeripherals(withIdentifiers: [identifier]).first,
           let name = retrieved.name, !name.isEmpty {
            discoveredPeripherals[identifier] = retrieved
            knownNames[identifier] = name
            return name
        }
        if let centralManager, centralManager.state == .poweredOn {
            seedConnectedPeripheralNames(from: centralManager)
            if let cached = knownNames[identifier], !cached.isEmpty {
                return cached
            }
        }
        return nil
    }

    /// Returns non-invasive BLE vendor/service signals observed for a peer without opening any GATT session.
    public func peerSignals(for identifier: UUID) -> HostDeviceSignals {
        var exposesAppleServices = false
        if let centralManager, centralManager.state == .poweredOn {
            let connectedApple = centralManager.retrieveConnectedPeripherals(withServices: Self.appleServiceUUIDs)
            exposesAppleServices = connectedApple.contains { $0.identifier == identifier }
        }
        return HostDeviceSignals(
            name: knownName(for: identifier),
            isCompanionBeaconPeer: companionBeaconPeerIDs.contains(identifier),
            manufacturerCompanyID: manufacturerCompanyIDs[identifier],
            exposesAppleServices: exposesAppleServices
        )
    }

    nonisolated public static func canonicalWatchedPeerIDs(_ peerIDs: [UUID]) -> [UUID] {
        Array(Set(peerIDs)).sorted { $0.uuidString < $1.uuidString }
    }

    public func updateWatchedConnectionPeers(_ peerIDs: [UUID]) {
        let canonical = Self.canonicalWatchedPeerIDs(peerIDs)
        guard canonical != watchedConnectionEventPeerIDs else { return }
        watchedConnectionEventPeerIDs = canonical
        #if os(iOS)
        guard let centralManager, centralManager.state == .poweredOn else { return }
        registerWatchedConnectionEvents(on: centralManager)
        #endif
    }

    #if os(iOS)
    private func registerWatchedConnectionEvents(on central: CBCentralManager) {
        if watchedConnectionEventPeerIDs.isEmpty {
            central.registerForConnectionEvents(options: nil)
        } else {
            central.registerForConnectionEvents(options: [
                .peripheralUUIDs: watchedConnectionEventPeerIDs
            ])
        }
    }
    #endif

    /// Central manager options for foreground-only builds (must NOT pass `CBCentralManagerOptionRestoreIdentifierKey`
    /// without `UIBackgroundModes: bluetooth-central`, or CoreBluetooth aborts with `NSInternalInconsistencyException`).
    nonisolated public static func centralManagerInitOptions() -> [String: Any] {
        [CBCentralManagerOptionShowPowerAlertKey: true]
    }

    public func start() {
        guard centralManager == nil else { return }
        centralManager = CBCentralManager(
            delegate: self,
            queue: nil,
            options: Self.centralManagerInitOptions()
        )
    }

    /// Starts a bounded, hardware-filtered BLE scan specifically for `WindowsCompanion`'s
    /// Reverse-BLE wakeup beacon (`7E57C0DE-1812-4A4B-9C5D-B7D3E1000099`).
    public func startCompanionBeaconScan(resetCooldown: Bool = false) {
        if resetCooldown {
            lastCompanionHandshakeAt.removeAll()
        }
        guard !isScanning else { return } // Do not interrupt explicit manual device scan
        wantsCompanionScanWhenPoweredOn = true
        guard let centralManager, centralManager.state == .poweredOn else {
            start()
            return
        }
        beginCompanionBeaconScan(using: centralManager)
    }

    public func stopCompanionBeaconScan() {
        wantsCompanionScanWhenPoweredOn = false
        companionScanTimeoutTask?.cancel()
        companionScanTimeoutTask = nil
        if isScanningCompanionBeacon {
            centralManager?.stopScan()
            isScanningCompanionBeacon = false
        }
    }

    /// Called when a host subscribes to our `0x1812` HID service, allowing any active temporary
    /// Reverse-BLE companion handshake link to cleanly release shortly after Windows `HidBthLE` attaches.
    public func notifyHostSubscribedToHID(_ hostID: UUID) {
        guard companionHandshakePeers.contains(hostID) else { return }
        scheduleCompanionPeerRelease(for: hostID, delayNanoseconds: Self.companionPostHIDSubscribeHoldNanoseconds)
    }

    public func startScanning() {
        stopCompanionBeaconScan()
        guard let centralManager, centralManager.state == .poweredOn else {
            start()
            return
        }
        lastError = nil
        discoveredPeripherals = discoveredPeripherals.filter {
            connectedPeerIDs.contains($0.key) || connectingPeerIDs.contains($0.key)
        }
        nearbyDevices.removeAll()
        centralManager.scanForPeripherals(
            withServices: nil,
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: false]
        )
        isScanning = true
        scanTimeoutTask?.cancel()
        scanTimeoutTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: Self.autoStopScanNanoseconds)
            guard !Task.isCancelled else { return }
            self?.stopScanning()
        }
    }

    public func stopScanning() {
        scanTimeoutTask?.cancel()
        scanTimeoutTask = nil
        if isScanning {
            centralManager?.stopScan()
            isScanning = false
        }
        stopCompanionBeaconScan()
    }

    public func connect(to deviceID: UUID) {
        // Always stop BLE scanning before connecting so scanning does not steal radio airtime
        // from active HID mouse notifications.
        stopScanning()
        guard let centralManager, centralManager.state == .poweredOn else {
            lastError = "蓝牙未开启，无法连接附近主机。"
            return
        }
        let peripheral = discoveredPeripherals[deviceID]
            ?? centralManager.retrievePeripherals(withIdentifiers: [deviceID]).first
        guard let peripheral else {
            lastError = "当前未发现该设备，请先点击「扫描附近设备」，或在目标设备蓝牙设置中连接。"
            return
        }
        if BLEHostEligibilityPolicy.isUnsupportedHostName(peripheral.name ?? knownNames[deviceID]) {
            lastError = "不支持将 Apple Watch 等穿戴设备作为受控主机。"
            return
        }
        guard !connectedPeerIDs.contains(deviceID), !connectingPeerIDs.contains(deviceID) else { return }
        discoveredPeripherals[deviceID] = peripheral
        lastError = nil
        connectingPeerIDs.insert(deviceID)
        logger.info("Connecting nearby peer \(deviceID.uuidString, privacy: .public)")
        centralManager.connect(peripheral, options: [
            CBConnectPeripheralOptionNotifyOnConnectionKey: true,
            CBConnectPeripheralOptionNotifyOnDisconnectionKey: true
        ])
        scheduleConnectTimeout(for: deviceID, peripheral: peripheral)
    }

    public func disconnect(from deviceID: UUID) {
        lastError = nil
        cancelConnectTimeout(for: deviceID)
        cancelCompanionRelease(for: deviceID)
        companionHandshakePeers.remove(deviceID)
        connectingPeerIDs.remove(deviceID)
        connectedPeerIDs.remove(deviceID)
        if let index = nearbyDevices.firstIndex(where: { $0.id == deviceID }) {
            nearbyDevices[index].isConnected = false
        }
        guard let centralManager else { return }
        let peripheral = discoveredPeripherals[deviceID]
            ?? centralManager.retrievePeripherals(withIdentifiers: [deviceID]).first
        if let peripheral {
            centralManager.cancelPeripheralConnection(peripheral)
        }
    }

    private func scheduleConnectTimeout(for deviceID: UUID, peripheral: CBPeripheral) {
        connectTimeoutTasks[deviceID]?.cancel()
        connectTimeoutTasks[deviceID] = Task { [weak self] in
            try? await Task.sleep(nanoseconds: Self.connectTimeoutNanoseconds)
            guard let self, !Task.isCancelled else { return }
            self.connectTimeoutTasks.removeValue(forKey: deviceID)
            guard self.connectingPeerIDs.remove(deviceID) != nil else { return }
            self.centralManager?.cancelPeripheralConnection(peripheral)
            self.onConnectionEnded?(deviceID)
            self.lastError = "连接超时，请确认目标设备已解锁并开启蓝牙，或尝试重新扫描。"
        }
    }

    private func cancelConnectTimeout(for deviceID: UUID) {
        connectTimeoutTasks[deviceID]?.cancel()
        connectTimeoutTasks.removeValue(forKey: deviceID)
    }

    // MARK: - Reverse-BLE Companion Handshake Helpers

    private func beginCompanionBeaconScan(using central: CBCentralManager) {
        wantsCompanionScanWhenPoweredOn = false
        if !isScanningCompanionBeacon {
            central.scanForPeripherals(
                withServices: [HIDUUID.companionBeaconService],
                options: [CBCentralManagerScanOptionAllowDuplicatesKey: false]
            )
            isScanningCompanionBeacon = true
            logger.info("Started bounded Reverse-BLE companion beacon scan (25s)")
        }

        companionScanTimeoutTask?.cancel()
        companionScanTimeoutTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: Self.companionScanWindowNanoseconds)
            guard let self, !Task.isCancelled else { return }
            self.stopCompanionBeaconScan()
        }
    }

    private func initiateCompanionHandshake(for peripheral: CBPeripheral) {
        guard let centralManager, centralManager.state == .poweredOn else { return }
        let id = peripheral.identifier
        if companionHandshakePeers.contains(id) {
            return
        }
        if let last = lastCompanionHandshakeAt[id],
           Date().timeIntervalSince(last) < Self.companionPeerCooldownSeconds {
            return
        }
        lastCompanionHandshakeAt[id] = Date()
        companionHandshakePeers.insert(id)
        discoveredPeripherals[id] = peripheral
        peripheral.delegate = self

        // Stop scanning during connection so we don't contend with radio airtime.
        stopCompanionBeaconScan()
        logger.info("Initiating Reverse-BLE companion handshake to \(id.uuidString, privacy: .public)")
        centralManager.connect(peripheral, options: nil)
        scheduleCompanionPeerRelease(for: id, delayNanoseconds: Self.companionHandshakeHoldNanoseconds)
    }

    private func scheduleCompanionPeerRelease(for peerID: UUID, delayNanoseconds: UInt64) {
        companionReleaseTasks[peerID]?.cancel()
        companionReleaseTasks[peerID] = Task { [weak self] in
            try? await Task.sleep(nanoseconds: delayNanoseconds)
            guard let self, !Task.isCancelled else { return }
            self.companionReleaseTasks.removeValue(forKey: peerID)
            guard self.companionHandshakePeers.remove(peerID) != nil else { return }
            if let peripheral = self.discoveredPeripherals[peerID] {
                self.logger.info("Releasing temporary Reverse-BLE central handle for \(peerID.uuidString, privacy: .public)")
                self.centralManager?.cancelPeripheralConnection(peripheral)
            }
        }
    }

    private func cancelCompanionRelease(for peerID: UUID) {
        companionReleaseTasks[peerID]?.cancel()
        companionReleaseTasks.removeValue(forKey: peerID)
    }
}

extension BLEConnectionMonitor: @preconcurrency CBCentralManagerDelegate {
    public func centralManagerDidUpdateState(_ central: CBCentralManager) {
        state = central.state
        if central.state == .poweredOn {
            seedConnectedPeripheralNames(from: central)
            #if os(iOS)
            registerWatchedConnectionEvents(on: central)
            #endif
            onCentralPoweredOn?()
            if wantsCompanionScanWhenPoweredOn && !isScanning {
                beginCompanionBeaconScan(using: central)
            }
        } else {
            stopScanning()
            for task in connectTimeoutTasks.values { task.cancel() }
            connectTimeoutTasks.removeAll()
            connectingPeerIDs.removeAll()
            connectedPeerIDs.removeAll()
            nearbyDevices.removeAll()
            companionHandshakePeers.removeAll()
            for task in companionReleaseTasks.values { task.cancel() }
            companionReleaseTasks.removeAll()
        }
    }

    public func centralManager(_ central: CBCentralManager, willRestoreState dict: [String: Any]) {
        if let restored = dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral] {
            for peripheral in restored {
                discoveredPeripherals[peripheral.identifier] = peripheral
                if let name = peripheral.name, !name.isEmpty {
                    knownNames[peripheral.identifier] = name
                }
            }
        }
    }

    public func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        discoveredPeripherals[peripheral.identifier] = peripheral
        let advertisedServices = (advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID]) ?? []
        let manufacturerData = advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data
        if let companyID = HostDeviceSignals.manufacturerCompanyID(from: manufacturerData) {
            manufacturerCompanyIDs[peripheral.identifier] = companyID
        }
        if isScanningCompanionBeacon && advertisedServices.contains(HIDUUID.companionBeaconService) {
            companionBeaconPeerIDs.insert(peripheral.identifier)
            if let name = (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? peripheral.name, !name.isEmpty {
                knownNames[peripheral.identifier] = name
            }
            onPeerSignalsUpdated?(peripheral.identifier, peerSignals(for: peripheral.identifier))
            initiateCompanionHandshake(for: peripheral)
            return
        }

        guard isScanning else { return }
        let advertisedName = (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? peripheral.name
        guard let name = advertisedName, !name.isEmpty else { return }
        if BLEHostEligibilityPolicy.isUnsupportedHostName(name) {
            knownNames[peripheral.identifier] = name
            onPeerNameUpdated?(peripheral.identifier, name)
            return
        }
        knownNames[peripheral.identifier] = name
        onPeerNameUpdated?(peripheral.identifier, name)
        if manufacturerCompanyIDs[peripheral.identifier] != nil {
            onPeerSignalsUpdated?(peripheral.identifier, peerSignals(for: peripheral.identifier))
        }
        let connectable = (advertisementData[CBAdvertisementDataIsConnectable] as? NSNumber)?.boolValue ?? true
        let entry = NearbyBLEDevice(
            id: peripheral.identifier,
            name: name,
            rssi: RSSI.intValue,
            isConnectable: connectable,
            isConnected: connectedPeerIDs.contains(peripheral.identifier)
        )
        if let index = nearbyDevices.firstIndex(where: { $0.id == entry.id }) {
            nearbyDevices[index] = entry
        } else {
            nearbyDevices.append(entry)
        }
    }

    public func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        cancelConnectTimeout(for: peripheral.identifier)
        lastError = nil
        connectingPeerIDs.remove(peripheral.identifier)
        let resolvedName = peripheral.name ?? knownNames[peripheral.identifier]
        if BLEHostEligibilityPolicy.isUnsupportedHostName(resolvedName) {
            if let resolvedName, !resolvedName.isEmpty {
                knownNames[peripheral.identifier] = resolvedName
                onPeerNameUpdated?(peripheral.identifier, resolvedName)
            }
            central.cancelPeripheralConnection(peripheral)
            return
        }
        connectedPeerIDs.insert(peripheral.identifier)
        if let name = peripheral.name, !name.isEmpty {
            knownNames[peripheral.identifier] = name
            onPeerNameUpdated?(peripheral.identifier, name)
        }
        if let index = nearbyDevices.firstIndex(where: { $0.id == peripheral.identifier }) {
            nearbyDevices[index].isConnected = true
        }
        logger.info("Connected peer \(peripheral.identifier.uuidString, privacy: .public)")

        if companionHandshakePeers.contains(peripheral.identifier) {
            peripheral.delegate = self
            peripheral.discoverServices([HIDUUID.companionBeaconService])
        } else {
            onPeerConnected?(peripheral.identifier)
        }
    }

    #if os(iOS)
    public func centralManager(
        _ central: CBCentralManager,
        connectionEventDidOccur event: CBConnectionEvent,
        for peripheral: CBPeripheral
    ) {
        discoveredPeripherals[peripheral.identifier] = peripheral
        if let name = peripheral.name, !name.isEmpty {
            knownNames[peripheral.identifier] = name
            onPeerNameUpdated?(peripheral.identifier, name)
        }
        if BLEHostEligibilityPolicy.isUnsupportedHostName(peripheral.name ?? knownNames[peripheral.identifier]) {
            return
        }
        switch event {
        case .peerConnected:
            logger.info("System BLE connection event: peerConnected \(peripheral.identifier.uuidString, privacy: .public)")
            onSystemPeerConnected?(peripheral.identifier)
        case .peerDisconnected:
            logger.info("System BLE connection event: peerDisconnected \(peripheral.identifier.uuidString, privacy: .public)")
            onConnectionEnded?(peripheral.identifier)
        @unknown default:
            break
        }
    }
    #endif

    public func centralManager(
        _ central: CBCentralManager,
        didDisconnectPeripheral peripheral: CBPeripheral,
        error: Error?
    ) {
        cancelConnectTimeout(for: peripheral.identifier)
        connectingPeerIDs.remove(peripheral.identifier)
        connectedPeerIDs.remove(peripheral.identifier)
        onConnectionEnded?(peripheral.identifier)
        cancelCompanionRelease(for: peripheral.identifier)
        companionHandshakePeers.remove(peripheral.identifier)
        if let index = nearbyDevices.firstIndex(where: { $0.id == peripheral.identifier }) {
            nearbyDevices[index].isConnected = false
        }
        if let error {
            lastError = error.localizedDescription
        }
    }

    public func centralManager(
        _ central: CBCentralManager,
        didFailToConnect peripheral: CBPeripheral,
        error: Error?
    ) {
        cancelConnectTimeout(for: peripheral.identifier)
        let wasConnectingManually = connectingPeerIDs.remove(peripheral.identifier) != nil
        onConnectionEnded?(peripheral.identifier)
        cancelCompanionRelease(for: peripheral.identifier)
        companionHandshakePeers.remove(peripheral.identifier)
        if let error {
            lastError = error.localizedDescription
        } else if wasConnectingManually {
            lastError = "无法连接附近主机，请重新扫描后重试。"
        }
    }
}

extension BLEConnectionMonitor: @preconcurrency CBPeripheralDelegate {
    public func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard companionHandshakePeers.contains(peripheral.identifier) else { return }
        if let error {
            logger.error("Companion beacon discoverServices failed: \(error.localizedDescription, privacy: .public)")
            return
        }
        guard let beaconService = peripheral.services?.first(where: { $0.uuid == HIDUUID.companionBeaconService }) else {
            return
        }
        peripheral.discoverCharacteristics([HIDUUID.companionBeaconCharacteristic], for: beaconService)
    }

    public func peripheral(
        _ peripheral: CBPeripheral,
        didDiscoverCharacteristicsFor service: CBService,
        error: Error?
    ) {
        guard companionHandshakePeers.contains(peripheral.identifier) else { return }
        if let error {
            logger.error("Companion beacon discoverCharacteristics failed: \(error.localizedDescription, privacy: .public)")
            return
        }
        guard let beaconChar = service.characteristics?.first(where: { $0.uuid == HIDUUID.companionBeaconCharacteristic }) else {
            return
        }
        logger.info("Reading Reverse-BLE companion trigger characteristic on \(peripheral.identifier.uuidString, privacy: .public)")
        peripheral.readValue(for: beaconChar)
    }

    public func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateValueFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        guard companionHandshakePeers.contains(peripheral.identifier) else { return }
        if let error {
            logger.error("Companion beacon read failed: \(error.localizedDescription, privacy: .public)")
            return
        }
        logger.info("Reverse-BLE companion trigger acknowledged by \(peripheral.identifier.uuidString, privacy: .public); holding link for Windows HID rediscovery")
        // Extend hold window so Windows has plenty of time to run GetGattServicesAsync(Uncached)
        // on the live connected BLE ACL link before we release our central handle.
        scheduleCompanionPeerRelease(for: peripheral.identifier, delayNanoseconds: Self.companionHandshakeHoldNanoseconds)
    }
}
