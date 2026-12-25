import Combine
import CoreBluetooth
import Foundation

/// High-level controller coordinating BLE HOGP transport, mouse pointer physics,
/// sticky/locked keyboard modifiers, and paced keystroke delivery.
@MainActor
public final class HIDDeviceController: ObservableObject {
    public enum ModifierLatchState: Sendable, Equatable {
        case inactive
        case oneShot
        case locked
    }

    public let peripheral: BLEHIDPeripheralManager
    public let monitor: BLEConnectionMonitor

    @Published public private(set) var pressedMouseButtons: MouseButtons = []
    @Published public private(set) var isDragLocked: Bool = false
    public private(set) var absolutePointerX: Double = 0.5
    public private(set) var absolutePointerY: Double = 0.5
    @Published public private(set) var heldModifiers: KeyboardModifiers = []
    @Published public private(set) var oneShotModifiers: KeyboardModifiers = []
    @Published public private(set) var lockedModifiers: KeyboardModifiers = []
    @Published public private(set) var physicallyHeldKeyCodes: [HIDKeyCode] = []
    @Published public private(set) var physicallyHeldConsumerUsage: ConsumerUsage = .none
    @Published public private(set) var activeHeldActions: Set<HIDHoldAction> = []
    @Published public private(set) var isTaskSwitcherActive: Bool = false
    @Published public private(set) var gamepadState: GamepadReport = .neutral
    @Published public private(set) var isBackgroundInputSuspended: Bool = false

    /// Invoked on the MainActor when a connected host sends a gamepad rumble output report (Report ID 7).
    public var onGamepadRumble: (@MainActor (GamepadRumbleCommand) -> Void)? {
        get { peripheral.onGamepadRumble }
        set { peripheral.onGamepadRumble = newValue }
    }

    /// Inter-report pacing interval (nanoseconds) so rapid consecutive identical keystrokes
    /// are not coalesced by remote HID hosts.
    public var keystrokePacingNanoseconds: UInt64 = 16_000_000

    /// Minimum key-down hold duration for Caps Lock (220ms) so macOS's built-in accidental-tap
    /// delay filter (~100–150ms) never silently discards Caps Lock presses.
    public static let capsLockHoldNanoseconds: UInt64 = 220_000_000
    /// Pacing intervals exceeding iPadOS's 30ms BLE connection interval so modifier-key chords
    /// (Cmd+Tab, Cmd+[, Cmd+Shift+4, etc.) and Consumer controls (AC Home) never collapse into
    /// a single radio burst.
    public static let modifierPreHoldNanoseconds: UInt64 = 40_000_000
    public static let shortcutKeyHoldNanoseconds: UInt64 = 40_000_000
    public static let modifierPostReleaseNanoseconds: UInt64 = 35_000_000
    public static let consumerTapHoldNanoseconds: UInt64 = 45_000_000

    public struct PacedKeyboardStep: Sendable, Equatable {
        public let report: KeyboardReport
        public let holdNanoseconds: UInt64

        public init(report: KeyboardReport, holdNanoseconds: UInt64) {
            self.report = report
            self.holdNanoseconds = holdNanoseconds
        }
    }

    private var cancellables: Set<AnyCancellable> = []
    private var pendingHostSelection: UUID?
    private var remainderX: Double = 0
    private var remainderY: Double = 0
    private var scrollRemainderX: Double = 0
    private var scrollRemainderY: Double = 0

    private struct ActiveConsumerHold {
        let token: UUID
        let usage: ConsumerUsage
        let pressStartNanos: UInt64
    }

    private struct ShortcutHoldLifecycle {
        var keyDownStartNanos: UInt64?
        var releaseRequested: Bool
        var task: Task<Void, Never>?
    }

    internal var shortcutModifierPreHoldNanoseconds: UInt64 = HIDDeviceController.modifierPreHoldNanoseconds
    internal var shortcutMinKeyHoldNanoseconds: UInt64 = HIDDeviceController.shortcutKeyHoldNanoseconds
    internal var shortcutModifierPostReleaseNanoseconds: UInt64 = HIDDeviceController.modifierPostReleaseNanoseconds
    internal var consumerMinHoldNanoseconds: UInt64 = HIDDeviceController.consumerTapHoldNanoseconds
    internal var capsLockMinHoldNanoseconds: UInt64 = HIDDeviceController.capsLockHoldNanoseconds
    internal var keyboardReportSink: ((KeyboardReport) -> Void)?
    internal var consumerReportSink: ((ConsumerReport) -> Void)?

    private var keyboardQueue: [PacedKeyboardStep] = []
    private var isDrainingKeyboardQueue = false
    private var keyboardDrainTask: Task<Void, Never>?
    private var consumerTapTask: Task<Void, Never>?
    private var globeShortcutTask: Task<Void, Never>?
    private var activeTaskSwitcherModifier: KeyboardModifiers = .leftGUI
    private var heldKeyPressStartNanos: [HIDKeyCode: UInt64] = [:]
    private var heldKeyReleaseTasks: [HIDKeyCode: Task<Void, Never>] = [:]
    private var keyboardComposer = HIDLiveKeyboardComposer()
    private var activeHoldActionsByToken: [UUID: HIDHoldAction] = [:]
    private var tokenKeyPressStartNanos: [UUID: UInt64] = [:]
    private var minHoldKeyReleaseTasks: [HIDKeyCode: Task<Void, Never>] = [:]
    private var shortcutHoldLifecycles: [UUID: ShortcutHoldLifecycle] = [:]
    private var activeConsumerHolds: [ActiveConsumerHold] = []
    private var directConsumerHold: ActiveConsumerHold?
    private var consumerMinHoldTask: Task<Void, Never>?

    public init(
        configuration: HIDDeviceConfiguration = HIDDeviceConfiguration(),
        defaults: UserDefaults = .standard
    ) {
        self.peripheral = BLEHIDPeripheralManager(configuration: configuration, defaults: defaults)
        self.monitor = BLEConnectionMonitor()

        peripheral.peerNameLookup = { [weak self] id in
            self?.monitor.knownName(for: id)
        }
        monitor.hostDeviceTypeLookup = { [weak self] id in
            self?.hostDeviceType(for: id)
        }
        monitor.onPairingRemovedDetected = { [weak self] hostID in
            self?.peripheral.refreshAdvertisingForReconnect(reason: "peer removed pairing info (\(hostID.uuidString.prefix(8)))")
        }
        monitor.onCentralPoweredOn = { [weak self] in
            guard let self else { return }
            self.peripheral.purgeUnsupportedKnownHosts { id in
                self.monitor.knownName(for: id)
            }
            if !self.isBackgroundInputSuspended && self.peripheral.bluetoothState == .poweredOn && self.peripheral.isAdvertising {
                self.monitor.startCompanionBeaconScan(resetCooldown: true)
            }
        }
        peripheral.onHostSubscribedToHID = { [weak self] hostID in
            guard let self else { return }
            self.monitor.notifyHostSubscribedToHID(hostID)
            let signals = self.monitor.peerSignals(for: hostID)
            self.peripheral.rememberHost(hostID, name: signals.name, signals: signals)
            if self.pendingHostSelection == hostID {
                self.pendingHostSelection = nil
                self.focusHost(hostID)
            }
        }
        peripheral.onBluetoothUnavailable = { [weak self] in
            guard let self else { return }
            self.pendingHostSelection = nil
            self.resetLocalInputState()
        }
        peripheral.onBluetoothPoweredOn = { [weak self] shouldAdvertise in
            guard let self else { return }
            if shouldAdvertise && !self.isBackgroundInputSuspended && self.monitor.state == .poweredOn {
                self.monitor.startCompanionBeaconScan(resetCooldown: true)
            }
        }
        monitor.onPeerConnected = { [weak self] hostID in
            guard let self else { return }
            let isExplicit = (self.pendingHostSelection == hostID)
            self.peripheral.handleBLEPeerConnected(hostID, isExplicitConnect: isExplicit)
        }
        monitor.onSystemPeerConnected = { [weak self] hostID in
            guard let self else { return }
            let isExplicit = (self.pendingHostSelection == hostID)
            self.peripheral.handleBLEPeerConnected(hostID, isExplicitConnect: isExplicit)
        }
        monitor.onConnectionEnded = { [weak self] hostID in
            if self?.pendingHostSelection == hostID {
                self?.pendingHostSelection = nil
            }
            self?.peripheral.handleBLEPeerDisconnected(hostID)
        }
        monitor.onPeerNameUpdated = { [weak self] hostID, name in
            self?.peripheral.updateKnownHostName(hostID, name: name)
        }
        monitor.onPeerSignalsUpdated = { [weak self] hostID, signals in
            self?.peripheral.updateHostSignals(signals, for: hostID)
        }

        peripheral.$knownHosts
            .map { BLEConnectionMonitor.canonicalWatchedPeerIDs($0.map(\.id)) }
            .removeDuplicates()
            .sink { [weak self] ids in
                self?.monitor.updateWatchedConnectionPeers(ids)
            }
            .store(in: &cancellables)

        // Forward nested ObservableObject changes so views observing HIDDeviceController stay in sync.
        peripheral.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        monitor.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
    }

    // MARK: - Connection State Summaries

    public var bluetoothState: CBManagerState { peripheral.bluetoothState }
    public var isAdvertising: Bool { peripheral.isAdvertising }
    public var isDiscoverableForNewHost: Bool { peripheral.isDiscoverableForNewHost }
    public var isAdvertisingAsleep: Bool { peripheral.isAdvertisingAsleep }
    public var isServiceReady: Bool { peripheral.isServiceReady }
    public var activeProfile: HIDDeviceProfile { peripheral.activeProfile }
    public var capabilities: HIDCapabilities { peripheral.activeProfile.capabilities }
    public var connectedHosts: [ConnectedHost] { peripheral.connectedHosts }
    public var activeHost: ConnectedHost? { peripheral.activeHost }
    public var activeHosts: [ConnectedHost] { peripheral.activeHosts }
    public var knownHosts: [KnownHost] { peripheral.knownHosts }
    public var focusedHostID: UUID? { peripheral.focusedHostID }
    public var activeHostDeviceType: HostDeviceType? {
        if let activeID = activeHost?.id ?? focusedHostID {
            return hostDeviceType(for: activeID)
        }
        return nil
    }
    public var activeHostCount: Int { peripheral.activeHosts.count }
    public var hasActiveHost: Bool { peripheral.activeHost != nil }
    public var unifiedHosts: [UnifiedHostEntry] {
        UnifiedHostListBuilder.build(
            knownHosts: peripheral.knownHosts,
            connectedHosts: peripheral.connectedHosts,
            focusedHostID: peripheral.focusedHostID,
            nearbyDevices: monitor.nearbyDevices,
            connectingPeerIDs: monitor.connectingPeerIDs,
            connectedPeerIDs: monitor.connectedPeerIDs,
            nameLookup: { [weak self] id in self?.suggestedHostName(for: id) }
        )
    }
    public var hostLEDState: KeyboardLEDState { peripheral.hostLEDState }
    public var batteryLevel: UInt8 { peripheral.batteryLevel }
    public var lastError: String? { peripheral.lastError ?? monitor.lastError }
    public var pairingRepairPromptHostID: UUID? { monitor.pairingRepairPromptHostID }

    public func dismissPairingRepairPrompt() {
        monitor.clearPairingRepairPrompt()
    }
    public var diagnosticLogs: [DiagnosticEntry] { peripheral.diagnosticLogs }

    public var effectiveModifiers: KeyboardModifiers {
        heldModifiers.union(oneShotModifiers).union(lockedModifiers)
    }

    private var restingModifiers: KeyboardModifiers {
        heldModifiers.union(lockedModifiers)
    }

    public func start() {
        // Start the companion central manager first so iOS connection event registration
        // happens before HID peripheral services are published.
        monitor.start()
        peripheral.start()
        monitor.startCompanionBeaconScan()
    }

    public func stop() {
        releaseAllInputs()
        peripheral.stop()
        monitor.stopScanning()
    }

    public func handleAppDidBecomeActive(autoAdvertise: Bool) {
        isBackgroundInputSuspended = false
        peripheral.handleAppDidBecomeActive(autoAdvertise: autoAdvertise)
        if autoAdvertise {
            monitor.startCompanionBeaconScan()
        }
    }

    public func handleAppDidEnterBackground() {
        releaseAllInputs()
        isBackgroundInputSuspended = true
        monitor.stopCompanionBeaconScan()
        peripheral.handleAppDidEnterBackground()
    }

    /// Opens a 60-second discoverable window so a new host can discover and pair,
    /// and immediately scans for any Reverse-BLE Windows Companion wakeup beacons.
    public func startDiscoverableForNewHost() {
        monitor.clearPairingRepairPrompt()
        monitor.stopScanning()
        monitor.start()
        peripheral.startDiscoverableForNewHost()
        monitor.startCompanionBeaconScan(resetCooldown: true)
    }

    public func stopDiscoverableForNewHost() {
        peripheral.stopDiscoverableForNewHost()
    }

    /// Stops advertising and pauses all connected hosts without removing `0x1812` from GATT
    /// (preserving Windows's active `BTHLEDevice\{00001812}` auto-reconnect binding).
    public func disconnectAllHostsAndStop() {
        releaseAllInputs()
        monitor.stopScanning()
        for peerID in monitor.connectedPeerIDs {
            monitor.disconnect(from: peerID)
        }
        peripheral.disconnectAllHostsAndStop()
    }

    public func pauseAllHosts() {
        resetLocalInputState()
        peripheral.pauseAllHosts()
    }

    public func scanForNearbyHosts() {
        peripheral.stopDiscoverableForNewHost()
        if !peripheral.isAdvertising {
            peripheral.start()
        }
        monitor.startScanning()
    }

    /// Connects to a remembered or nearby BLE host and focuses exclusive input once it subscribes to HID.
    public func connectNearbyDevice(_ deviceID: UUID) {
        if connectedHosts.contains(where: { $0.id == deviceID && $0.isSubscribedToHID }) {
            focusHost(deviceID)
            return
        }
        if !peripheral.isAdvertising {
            peripheral.start()
        }
        pendingHostSelection = deviceID
        if monitor.connectedPeerIDs.contains(deviceID) || peripheral.isHostTrackedWithoutHID(deviceID) {
            peripheral.triggerServiceChangedRefresh()
            peripheral.handleBLEPeerConnected(deviceID, isExplicitConnect: true)
            return
        }
        if peripheral.knownHost(for: deviceID) != nil {
            peripheral.refreshAdvertisingForReconnect(reason: "manual reconnect \(deviceID.uuidString.prefix(8))")
        }
        monitor.connect(to: deviceID)
        if !monitor.connectingPeerIDs.contains(deviceID) && !monitor.connectedPeerIDs.contains(deviceID) {
            pendingHostSelection = nil
        }
    }

    /// Cancels a central-initiated connection and pauses matching peripheral input if the peer
    /// remains subscribed via iOS's shared BLE link.
    public func disconnectNearbyDevice(_ deviceID: UUID) {
        if pendingHostSelection == deviceID { pendingHostSelection = nil }
        if activeHost?.id == deviceID { resetLocalInputState() }
        monitor.disconnect(from: deviceID)
        if peripheral.isHostTrackedWithoutHID(deviceID) {
            peripheral.handleBLEPeerDisconnected(deviceID)
        } else {
            peripheral.setHostPaused(deviceID, paused: true)
        }
    }

    public func removeKnownHost(_ hostID: UUID) {
        if pendingHostSelection == hostID { pendingHostSelection = nil }
        peripheral.removeKnownHost(hostID)
    }

    public func suggestedHostName(for hostID: UUID) -> String? {
        monitor.knownName(for: hostID) ?? peripheral.knownHost(for: hostID)?.lastKnownName
    }

    public func hostDeviceType(for hostID: UUID) -> HostDeviceType? {
        peripheral.hostDeviceType(for: hostID) ?? HostDeviceType.infer(fromName: suggestedHostName(for: hostID))
    }

    public func setHostDeviceType(_ deviceType: HostDeviceType, for hostID: UUID) {
        peripheral.setHostDeviceType(deviceType, for: hostID)
    }

    public func inferHostDeviceTypeFromAliasIfUnset(_ alias: String, for hostID: UUID) {
        peripheral.inferDeviceTypeFromAliasIfUnset(alias, for: hostID)
    }

    public func restartBluetooth() {
        releaseAllInputs()
        peripheral.restart()
    }

    public func updateDeviceName(_ name: String) {
        peripheral.updateDeviceName(name)
    }

    public func updateBatteryLevel(_ level: UInt8) {
        peripheral.updateBatteryLevel(level)
    }

    public func setServiceChangedWorkaround(_ enabled: Bool) {
        peripheral.enableServiceChangedWorkaround = enabled
    }

    public func switchProfile(_ kind: HIDDeviceProfileKind) {
        releaseAllInputs()
        peripheral.switchProfile(kind)
        monitor.startCompanionBeaconScan(resetCooldown: true)
    }

    public func refreshGATTCache() {
        peripheral.triggerServiceChangedRefresh()
    }

    public func toggleHostPaused(_ hostID: UUID) {
        if activeHost != nil {
            resetLocalInputState()
        }
        peripheral.toggleHostPaused(hostID)
    }

    public func focusHost(_ hostID: UUID) {
        guard activeHost?.id != hostID else { return }
        resetLocalInputState()
        peripheral.focusHost(hostID)
    }

    private func cancelAllHoldTasksAndClearComposer() {
        for task in heldKeyReleaseTasks.values {
            task.cancel()
        }
        heldKeyReleaseTasks.removeAll()
        heldKeyPressStartNanos.removeAll()

        for task in minHoldKeyReleaseTasks.values {
            task.cancel()
        }
        minHoldKeyReleaseTasks.removeAll()
        tokenKeyPressStartNanos.removeAll()

        for lifecycle in shortcutHoldLifecycles.values {
            lifecycle.task?.cancel()
        }
        shortcutHoldLifecycles.removeAll()

        consumerMinHoldTask?.cancel()
        consumerMinHoldTask = nil
        activeConsumerHolds.removeAll()
        directConsumerHold = nil

        keyboardComposer.resetAll()
        activeHoldActionsByToken.removeAll()
        activeHeldActions.removeAll()
        heldModifiers = []
        oneShotModifiers = []
        lockedModifiers = []
        physicallyHeldKeyCodes.removeAll()
        physicallyHeldConsumerUsage = .none
    }

    private func resetLocalInputState() {
        isDragLocked = false
        pressedMouseButtons = []
        resetPointerAccumulators()
        keyboardDrainTask?.cancel()
        keyboardDrainTask = nil
        consumerTapTask?.cancel()
        consumerTapTask = nil
        globeShortcutTask?.cancel()
        globeShortcutTask = nil
        isDrainingKeyboardQueue = false
        keyboardQueue.removeAll()
        cancelAllHoldTasksAndClearComposer()
        isTaskSwitcherActive = false
        gamepadState = .neutral
    }

    public func resumeAllHosts() {
        peripheral.resumeAllHosts()
    }

    // MARK: - Mouse Controls

    /// Moves the remote mouse cursor immediately with one clamped HID report per touch callback.
    /// Keeps sub-pixel (< 1 count) fractional remainder for smooth slow motion without multi-packet bursts.
    public func movePointer(dx: Double, dy: Double) {
        guard !isBackgroundInputSuspended, dx.isFinite, dy.isFinite else { return }
        let totalX = remainderX + dx
        let totalY = remainderY + dy
        let wholeX = Int(totalX.rounded(.towardZero))
        let wholeY = Int(totalY.rounded(.towardZero))

        let clampedX = Int8(max(-127, min(127, wholeX)))
        let clampedY = Int8(max(-127, min(127, wholeY)))

        // Keep only sub-pixel remainder (< 1) when within Int8 range; never carry overflow into delayed bursts.
        remainderX = abs(wholeX) <= 127 ? (totalX - Double(wholeX)) : 0
        remainderY = abs(wholeY) <= 127 ? (totalY - Double(wholeY)) : 0

        guard clampedX != 0 || clampedY != 0 else { return }
        peripheral.sendMouseReport(
            MouseReport(buttons: pressedMouseButtons, deltaX: clampedX, deltaY: clampedY),
            coalesceable: true
        )
    }

    public func resetPointerAccumulators() {
        remainderX = 0
        remainderY = 0
        scrollRemainderX = 0
        scrollRemainderY = 0
    }

    // MARK: - Absolute Pointer Controls (Report ID 8)

    /// Positions the remote cursor directly at normalized screen coordinates `(0...1, 0...1)`.
    public func moveAbsolutePointer(normalizedX: Double, normalizedY: Double, coalesceable: Bool = true) {
        guard !isBackgroundInputSuspended, normalizedX.isFinite, normalizedY.isFinite else { return }
        let clampedX = max(0.0, min(1.0, normalizedX))
        let clampedY = max(0.0, min(1.0, normalizedY))
        absolutePointerX = clampedX
        absolutePointerY = clampedY
        peripheral.sendAbsoluteMouseReport(
            AbsoluteMouseReport(normalizedX: clampedX, normalizedY: clampedY),
            coalesceable: coalesceable
        )
    }

    /// Sends an immediate vertical scroll wheel step. Positive values scroll upward.
    public func scrollWheel(delta: Int8) {
        scroll(vertical: delta, horizontal: 0)
    }

    /// Sends an immediate 2D scroll report (vertical Wheel + horizontal AC Pan).
    public func scroll(vertical: Int8, horizontal: Int8 = 0) {
        guard !isBackgroundInputSuspended, vertical != 0 || horizontal != 0 else { return }
        peripheral.sendMouseReport(
            MouseReport(buttons: pressedMouseButtons, wheel: vertical, pan: horizontal),
            coalesceable: true
        )
    }

    /// Streams fine-grained 2D scrolling with sub-unit fractional accumulation (one BLE report per touch frame).
    public func scrollContinuous(horizontal: Double, vertical: Double) {
        guard !isBackgroundInputSuspended, horizontal.isFinite, vertical.isFinite else { return }
        let totalH = scrollRemainderX + horizontal
        let totalV = scrollRemainderY + vertical
        let wholeH = Int(totalH.rounded(.towardZero))
        let wholeV = Int(totalV.rounded(.towardZero))

        let clampedH = Int8(max(-127, min(127, wholeH)))
        let clampedV = Int8(max(-127, min(127, wholeV)))

        scrollRemainderX = abs(wholeH) <= 127 ? (totalH - Double(wholeH)) : 0
        scrollRemainderY = abs(wholeV) <= 127 ? (totalV - Double(wholeV)) : 0

        guard clampedV != 0 || clampedH != 0 else { return }
        peripheral.sendMouseReport(
            MouseReport(buttons: pressedMouseButtons, wheel: clampedV, pan: clampedH),
            coalesceable: true
        )
    }

    public func setMouseButton(_ button: MouseButtons, pressed: Bool) {
        guard !isBackgroundInputSuspended else { return }
        var updated = pressedMouseButtons
        if pressed {
            updated.insert(button)
        } else {
            updated.remove(button)
            if button.contains(.left) {
                isDragLocked = false
            }
        }
        guard updated != pressedMouseButtons else { return }
        pressedMouseButtons = updated
        peripheral.sendMouseReport(MouseReport(buttons: updated), coalesceable: false)
    }

    public func clickMouse(_ button: MouseButtons) {
        guard !isBackgroundInputSuspended else { return }
        if button == .left, isDragLocked {
            // Tapping while drag-locked releases the drag cleanly.
            setMouseButton(.left, pressed: false)
            return
        }
        let downButtons = pressedMouseButtons.union(button)
        let upButtons = pressedMouseButtons.subtracting(button)
        peripheral.sendMouseReport(MouseReport(buttons: downButtons), coalesceable: false)
        peripheral.sendMouseReport(MouseReport(buttons: upButtons), coalesceable: false)
    }

    public func setDragLock(_ locked: Bool) {
        isDragLocked = locked
        setMouseButton(.left, pressed: locked)
    }

    public func toggleDragLock() {
        setDragLock(!isDragLocked)
    }

    public func releaseAllMouseButtons() {
        isDragLocked = false
        resetPointerAccumulators()
        guard !pressedMouseButtons.isEmpty else { return }
        pressedMouseButtons = []
        peripheral.sendMouseReport(.neutral, coalesceable: false)
    }

    // MARK: - Keyboard Controls

    public func modifierState(for modifier: KeyboardModifiers) -> ModifierLatchState {
        if lockedModifiers.contains(modifier) { return .locked }
        if oneShotModifiers.contains(modifier) { return .oneShot }
        return .inactive
    }

    /// Cycles a modifier through: inactive -> one-shot (auto-clears on next key) -> locked -> inactive.
    public func cycleModifier(_ modifier: KeyboardModifiers) {
        let previousLocked = lockedModifiers
        if lockedModifiers.contains(modifier) {
            lockedModifiers.remove(modifier)
            oneShotModifiers.remove(modifier)
        } else if oneShotModifiers.contains(modifier) {
            oneShotModifiers.remove(modifier)
            lockedModifiers.insert(modifier)
        } else {
            oneShotModifiers.insert(modifier)
        }
        keyboardComposer.lockedModifiers = lockedModifiers
        if lockedModifiers != previousLocked {
            sendLiveKeyboardReport()
        }
    }

    /// Directly updates a physical momentary modifier key (pressed down on touch-down, released on touch-up).
    public func setHeldModifier(_ modifier: KeyboardModifiers, pressed: Bool) {
        guard !isBackgroundInputSuspended else { return }
        var updated = keyboardComposer.directHeldModifiers
        if pressed {
            updated.insert(modifier)
            oneShotModifiers.remove(modifier)
            lockedModifiers.remove(modifier)
            keyboardComposer.lockedModifiers = lockedModifiers
        } else {
            updated.remove(modifier)
        }
        guard updated != keyboardComposer.directHeldModifiers else { return }
        keyboardComposer.directHeldModifiers = updated
        syncPublishedKeyboardState()
        let report = keyboardComposer.composedReport()
        if isDrainingKeyboardQueue || !keyboardQueue.isEmpty {
            enqueueKeyboardSteps([PacedKeyboardStep(report: report, holdNanoseconds: 0)])
        } else {
            emitKeyboardReport(report)
        }
    }

    /// Pure physical key press / release with 6-key rollover and zero synthetic repeat or hold delay.
    /// Pressing immediately adds `keyCode` to the live HID Keyboard Report; releasing immediately removes it.
    public func setPhysicalKey(_ keyCode: HIDKeyCode, pressed: Bool) {
        guard !isBackgroundInputSuspended else { return }
        if pressed {
            guard !keyboardComposer.directPhysicalKeys.contains(keyCode) else { return }
            if let pendingTask = minHoldKeyReleaseTasks.removeValue(forKey: keyCode) {
                pendingTask.cancel()
                keyboardComposer.minHoldReleasingKeys.removeAll { $0 == keyCode }
                emitKeyboardReport(keyboardComposer.composedReport())
            }
            if keyboardComposer.directPhysicalKeys.count >= KeyboardReport.maxSimultaneousKeys {
                keyboardComposer.directPhysicalKeys.removeFirst()
            }
            keyboardComposer.directPhysicalKeys.append(keyCode)
        } else {
            guard let index = keyboardComposer.directPhysicalKeys.firstIndex(of: keyCode) else { return }
            keyboardComposer.directPhysicalKeys.remove(at: index)
        }
        syncPublishedKeyboardState()
        sendLiveKeyboardReport()
    }

    public func isHoldingAction(_ action: HIDHoldAction) -> Bool {
        activeHeldActions.contains(action)
    }

    /// Starts holding any keyboard- or HID-mappable action (single key, modifier, composite shortcut chord,
    /// or Consumer usage such as Fn/Globe and media controls) immediately upon touch-down.
    /// Always pair with `endHoldAction(_:)` on touch-up / cancellation / disappear.
    @discardableResult
    public func beginHoldAction(_ action: HIDHoldAction) -> UUID? {
        guard !isBackgroundInputSuspended else { return nil }
        switch action {
        case .key(let keyCode):
            return beginKeyHold(keyCode)

        case .modifier(let modifier):
            guard !modifier.isEmpty else { return nil }
            let token = UUID()
            oneShotModifiers.remove(modifier)
            lockedModifiers.remove(modifier)
            keyboardComposer.lockedModifiers = lockedModifiers
            keyboardComposer.tokenModifierHolds.append(
                HIDLiveKeyboardComposer.ModifierHoldEntry(token: token, modifiers: modifier)
            )
            activeHoldActionsByToken[token] = action
            syncPublishedKeyboardState()
            sendLiveKeyboardReport()
            return token

        case .shortcut(let keyCode, let modifiers):
            if modifiers.isEmpty {
                return beginKeyHold(keyCode)
            }
            return beginShortcutHold(keyCode: keyCode, modifiers: modifiers)

        case .consumer(let usage):
            guard usage != .none else { return nil }
            return beginConsumerHold(usage)
        }
    }

    /// Ends a physical hold started with `beginHoldAction(_:)`, releasing the key/chord/consumer usage cleanly.
    /// Normal holds release immediately (0ms delay); ultra-short quick taps enforce BLE-safe minimum holds
    /// (16ms normal keys, 40ms/35ms shortcut chords, 45ms consumer keys, 220ms Caps Lock on macOS).
    public func endHoldAction(_ token: UUID?) {
        guard let token, let action = activeHoldActionsByToken.removeValue(forKey: token) else { return }
        switch action {
        case .key(let keyCode):
            endKeyHold(token: token, keyCode: keyCode)

        case .modifier:
            keyboardComposer.tokenModifierHolds.removeAll { $0.token == token }
            syncPublishedKeyboardState()
            sendLiveKeyboardReport()

        case .shortcut:
            syncPublishedHoldActions()
            endShortcutHold(token: token)

        case .consumer:
            syncPublishedHoldActions()
            endConsumerHold(token: token)
        }
    }

    private func beginKeyHold(_ keyCode: HIDKeyCode) -> UUID {
        let token = UUID()
        if let pendingTask = minHoldKeyReleaseTasks.removeValue(forKey: keyCode) {
            pendingTask.cancel()
            keyboardComposer.minHoldReleasingKeys.removeAll { $0 == keyCode }
            emitKeyboardReport(keyboardComposer.composedReport())
        }
        keyboardComposer.tokenKeyHolds.append(
            HIDLiveKeyboardComposer.KeyHoldEntry(token: token, keyCode: keyCode)
        )
        tokenKeyPressStartNanos[token] = DispatchTime.now().uptimeNanoseconds
        activeHoldActionsByToken[token] = .key(keyCode)
        syncPublishedKeyboardState()
        sendLiveKeyboardReport()
        return token
    }

    private func endKeyHold(token: UUID, keyCode: HIDKeyCode) {
        let startNanos = tokenKeyPressStartNanos.removeValue(forKey: token)
        keyboardComposer.tokenKeyHolds.removeAll { $0.token == token }
        syncPublishedKeyboardState()

        if keyboardComposer.isSingleKeyHeld(keyCode) {
            return
        }

        let minHold = (keyCode == .capsLock) ? capsLockMinHoldNanoseconds : keystrokePacingNanoseconds
        let now = DispatchTime.now().uptimeNanoseconds
        let elapsed: UInt64 = if let startNanos, now >= startNanos { now - startNanos } else { minHold }
        let remaining = elapsed < minHold ? (minHold - elapsed) : 0

        minHoldKeyReleaseTasks[keyCode]?.cancel()
        if remaining == 0 {
            minHoldKeyReleaseTasks.removeValue(forKey: keyCode)
            keyboardComposer.minHoldReleasingKeys.removeAll { $0 == keyCode }
            sendLiveKeyboardReport()
        } else {
            if !keyboardComposer.minHoldReleasingKeys.contains(keyCode) {
                keyboardComposer.minHoldReleasingKeys.append(keyCode)
            }
            minHoldKeyReleaseTasks[keyCode] = Task { [weak self] in
                try? await Task.sleep(nanoseconds: remaining)
                guard let self, !Task.isCancelled else { return }
                self.minHoldKeyReleaseTasks.removeValue(forKey: keyCode)
                self.keyboardComposer.minHoldReleasingKeys.removeAll { $0 == keyCode }
                self.sendLiveKeyboardReport()
            }
        }
    }

    private func beginShortcutHold(keyCode: HIDKeyCode, modifiers: KeyboardModifiers) -> UUID {
        let token = UUID()

        // If a previous quick tap of the same key is still finishing its key-down hold,
        // drop its keyCode right now so rapid double-taps (e.g. Cmd+V, Cmd+Z) register twice cleanly.
        var droppedStaleKey = false
        for index in keyboardComposer.shortcutHolds.indices {
            let existing = keyboardComposer.shortcutHolds[index]
            if existing.keyCode == keyCode,
               existing.phase == .keyDown,
               shortcutHoldLifecycles[existing.token]?.releaseRequested == true {
                shortcutHoldLifecycles[existing.token]?.task?.cancel()
                keyboardComposer.shortcutHolds[index].phase = .modifierPostHold
                droppedStaleKey = true
                scheduleShortcutPostReleaseCleanup(for: existing.token)
            }
        }
        if droppedStaleKey {
            sendLiveKeyboardReport()
        }

        keyboardComposer.shortcutHolds.append(
            HIDLiveKeyboardComposer.ShortcutHoldEntry(
                token: token,
                keyCode: keyCode,
                modifiers: modifiers,
                phase: .modifierPreHold
            )
        )
        activeHoldActionsByToken[token] = .shortcut(keyCode: keyCode, modifiers: modifiers)
        syncPublishedHoldActions()

        // Assert modifiers immediately on touch-down (t = 0ms).
        sendLiveKeyboardReport()

        let preHoldNanos = shortcutModifierPreHoldNanoseconds
        let preHoldTask = Task { [weak self] in
            if preHoldNanos > 0 {
                try? await Task.sleep(nanoseconds: preHoldNanos)
            }
            guard let self, !Task.isCancelled else { return }
            self.enterShortcutKeyDownPhase(for: token)
        }
        shortcutHoldLifecycles[token] = ShortcutHoldLifecycle(
            keyDownStartNanos: nil,
            releaseRequested: false,
            task: preHoldTask
        )
        return token
    }

    private func enterShortcutKeyDownPhase(for token: UUID) {
        guard let idx = keyboardComposer.shortcutHolds.firstIndex(where: { $0.token == token }),
              var lifecycle = shortcutHoldLifecycles[token] else {
            return
        }
        keyboardComposer.shortcutHolds[idx].phase = .keyDown
        lifecycle.keyDownStartNanos = DispatchTime.now().uptimeNanoseconds
        lifecycle.task = nil
        shortcutHoldLifecycles[token] = lifecycle
        sendLiveKeyboardReport()

        if lifecycle.releaseRequested {
            beginShortcutReleaseFlow(for: token)
        }
    }

    private func endShortcutHold(token: UUID) {
        guard let idx = keyboardComposer.shortcutHolds.firstIndex(where: { $0.token == token }),
              var lifecycle = shortcutHoldLifecycles[token] else {
            return
        }
        lifecycle.releaseRequested = true
        shortcutHoldLifecycles[token] = lifecycle

        switch keyboardComposer.shortcutHolds[idx].phase {
        case .modifierPreHold:
            break
        case .keyDown:
            beginShortcutReleaseFlow(for: token)
        case .modifierPostHold:
            break
        }
    }

    private func beginShortcutReleaseFlow(for token: UUID) {
        guard let idx = keyboardComposer.shortcutHolds.firstIndex(where: { $0.token == token }),
              var lifecycle = shortcutHoldLifecycles[token] else {
            return
        }
        let keyCode = keyboardComposer.shortcutHolds[idx].keyCode
        let minKeyHold = (keyCode == .capsLock) ? capsLockMinHoldNanoseconds : shortcutMinKeyHoldNanoseconds
        let now = DispatchTime.now().uptimeNanoseconds
        let elapsed: UInt64 = if let start = lifecycle.keyDownStartNanos, now >= start { now - start } else { minKeyHold }
        let remainingKeyHold = elapsed < minKeyHold ? (minKeyHold - elapsed) : 0

        lifecycle.task?.cancel()
        if remainingKeyHold == 0 {
            keyboardComposer.shortcutHolds[idx].phase = .modifierPostHold
            lifecycle.task = nil
            shortcutHoldLifecycles[token] = lifecycle
            sendLiveKeyboardReport()
            scheduleShortcutPostReleaseCleanup(for: token)
        } else {
            let task = Task { [weak self] in
                try? await Task.sleep(nanoseconds: remainingKeyHold)
                guard let self, !Task.isCancelled else { return }
                guard let currentIdx = self.keyboardComposer.shortcutHolds.firstIndex(where: { $0.token == token }) else {
                    return
                }
                self.keyboardComposer.shortcutHolds[currentIdx].phase = .modifierPostHold
                self.sendLiveKeyboardReport()
                self.scheduleShortcutPostReleaseCleanup(for: token)
            }
            lifecycle.task = task
            shortcutHoldLifecycles[token] = lifecycle
        }
    }

    private func scheduleShortcutPostReleaseCleanup(for token: UUID) {
        let postNanos = shortcutModifierPostReleaseNanoseconds
        if postNanos == 0 {
            finishShortcutHold(for: token)
            return
        }
        let cleanupTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: postNanos)
            guard let self, !Task.isCancelled else { return }
            self.finishShortcutHold(for: token)
        }
        if var lifecycle = shortcutHoldLifecycles[token] {
            lifecycle.task?.cancel()
            lifecycle.task = cleanupTask
            shortcutHoldLifecycles[token] = lifecycle
        }
    }

    private func finishShortcutHold(for token: UUID) {
        shortcutHoldLifecycles.removeValue(forKey: token)
        keyboardComposer.shortcutHolds.removeAll { $0.token == token }
        sendLiveKeyboardReport()
    }

    private func beginConsumerHold(_ usage: ConsumerUsage) -> UUID {
        let token = UUID()
        consumerTapTask?.cancel()
        consumerTapTask = nil
        consumerMinHoldTask?.cancel()
        consumerMinHoldTask = nil

        activeConsumerHolds.append(
            ActiveConsumerHold(
                token: token,
                usage: usage,
                pressStartNanos: DispatchTime.now().uptimeNanoseconds
            )
        )
        activeHoldActionsByToken[token] = .consumer(usage)
        syncPublishedHoldActions()
        physicallyHeldConsumerUsage = usage
        emitConsumerReport(ConsumerReport(usage: usage))
        return token
    }

    private func endConsumerHold(token: UUID) {
        guard let idx = activeConsumerHolds.firstIndex(where: { $0.token == token }) else { return }
        let removed = activeConsumerHolds.remove(at: idx)
        finishConsumerRelease(pressStartNanos: removed.pressStartNanos)
    }

    private func finishConsumerRelease(pressStartNanos: UInt64) {
        if let fallback = activeConsumerHolds.last ?? directConsumerHold {
            consumerMinHoldTask?.cancel()
            consumerMinHoldTask = nil
            physicallyHeldConsumerUsage = fallback.usage
            emitConsumerReport(ConsumerReport(usage: fallback.usage))
            return
        }

        physicallyHeldConsumerUsage = .none
        let minHold = consumerMinHoldNanoseconds
        let now = DispatchTime.now().uptimeNanoseconds
        let elapsed = now >= pressStartNanos ? (now - pressStartNanos) : minHold
        let remaining = elapsed < minHold ? (minHold - elapsed) : 0

        consumerMinHoldTask?.cancel()
        if remaining == 0 {
            consumerMinHoldTask = nil
            emitConsumerReport(.released)
        } else {
            consumerMinHoldTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: remaining)
                guard let self, !Task.isCancelled else { return }
                self.consumerMinHoldTask = nil
                guard self.activeConsumerHolds.isEmpty && self.directConsumerHold == nil else { return }
                self.emitConsumerReport(.released)
            }
        }
    }

    private func syncPublishedKeyboardState() {
        heldModifiers = keyboardComposer.activeHeldModifiers
        physicallyHeldKeyCodes = keyboardComposer.activePhysicalKeys
        syncPublishedHoldActions()
    }

    private func syncPublishedHoldActions() {
        activeHeldActions = Set(activeHoldActionsByToken.values)
    }

    private func sendLiveKeyboardReport() {
        emitKeyboardReport(keyboardComposer.composedReport())
    }

    private func emitKeyboardReport(_ report: KeyboardReport) {
        keyboardReportSink?(report)
        peripheral.sendKeyboardReport(report)
    }

    private func emitConsumerReport(_ report: ConsumerReport) {
        consumerReportSink?(report)
        peripheral.sendConsumerReport(report)
    }

    public func clearAllModifiers() {
        let hadActive = !restingModifiers.isEmpty || !keyboardComposer.tokenModifierHolds.isEmpty
        keyboardComposer.directHeldModifiers = []
        keyboardComposer.tokenModifierHolds.removeAll()
        keyboardComposer.lockedModifiers = []
        for (token, action) in activeHoldActionsByToken {
            if case .modifier = action {
                activeHoldActionsByToken.removeValue(forKey: token)
            }
        }
        heldModifiers = []
        oneShotModifiers = []
        lockedModifiers = []
        isTaskSwitcherActive = false
        syncPublishedHoldActions()
        if hadActive {
            let report = keyboardComposer.composedReport()
            if isDrainingKeyboardQueue || !keyboardQueue.isEmpty {
                enqueueKeyboardSteps([PacedKeyboardStep(report: report, holdNanoseconds: 0)])
            } else {
                emitKeyboardReport(report)
            }
        }
    }

    public static func buildKeyPressSequence(
        keyCode: HIDKeyCode,
        combinedModifiers: KeyboardModifiers,
        restingModifiers: KeyboardModifiers,
        keystrokePacingNanoseconds: UInt64 = 16_000_000,
        capsLockHoldNanoseconds: UInt64 = HIDDeviceController.capsLockHoldNanoseconds
    ) -> [PacedKeyboardStep] {
        var steps: [PacedKeyboardStep] = []
        let hasTransientModifiers = !combinedModifiers.isEmpty && combinedModifiers != restingModifiers
        if hasTransientModifiers {
            steps.append(
                PacedKeyboardStep(
                    report: KeyboardReport(modifiers: combinedModifiers, keyCodes: []),
                    holdNanoseconds: modifierPreHoldNanoseconds
                )
            )
        }
        let keyHold: UInt64
        if keyCode == .capsLock {
            keyHold = capsLockHoldNanoseconds
        } else if hasTransientModifiers {
            keyHold = max(keystrokePacingNanoseconds, shortcutKeyHoldNanoseconds)
        } else {
            keyHold = keystrokePacingNanoseconds
        }
        steps.append(
            PacedKeyboardStep(
                report: KeyboardReport(modifiers: combinedModifiers, keyCodes: [keyCode]),
                holdNanoseconds: keyHold
            )
        )
        if hasTransientModifiers {
            // Release the key while modifiers are still down, then release modifiers in the next
            // BLE connection interval so iPadOS/macOS SpringBoard never drops the chord.
            steps.append(
                PacedKeyboardStep(
                    report: KeyboardReport(modifiers: combinedModifiers, keyCodes: []),
                    holdNanoseconds: modifierPostReleaseNanoseconds
                )
            )
        }
        steps.append(
            PacedKeyboardStep(
                report: KeyboardReport(modifiers: restingModifiers, keyCodes: []),
                holdNanoseconds: keystrokePacingNanoseconds
            )
        )
        return steps
    }

    public func pressKey(_ keyCode: HIDKeyCode, extraModifiers: KeyboardModifiers = []) {
        guard !isBackgroundInputSuspended else { return }
        let combined = effectiveModifiers.union(extraModifiers)
        let resting = restingModifiers
        let steps = Self.buildKeyPressSequence(
            keyCode: keyCode,
            combinedModifiers: combined,
            restingModifiers: resting,
            keystrokePacingNanoseconds: keystrokePacingNanoseconds
        )
        enqueueKeyboardSteps(steps)
        if !oneShotModifiers.isEmpty {
            oneShotModifiers = []
        }
    }

    /// Holds a physical key continuously down while the user's finger stays on the keycap.
    /// Useful for `Caps Lock` on macOS (quick tap ≥220ms toggles IME/Caps; long hold ≥500ms toggles Caps LED on Chinese IME).
    public func beginHoldKey(_ keyCode: HIDKeyCode) {
        guard !isBackgroundInputSuspended else { return }
        heldKeyReleaseTasks[keyCode]?.cancel()
        heldKeyReleaseTasks.removeValue(forKey: keyCode)
        heldKeyPressStartNanos[keyCode] = DispatchTime.now().uptimeNanoseconds
        let combined = effectiveModifiers
        peripheral.sendKeyboardReport(KeyboardReport(modifiers: combined, keyCodes: [keyCode]))
        if !oneShotModifiers.isEmpty {
            oneShotModifiers = []
        }
    }

    /// Releases a key started with `beginHoldKey`, enforcing `minimumHoldNanoseconds` on quick taps.
    public func endHoldKey(
        _ keyCode: HIDKeyCode,
        minimumHoldNanoseconds: UInt64 = HIDDeviceController.capsLockHoldNanoseconds
    ) {
        let start = heldKeyPressStartNanos.removeValue(forKey: keyCode) ?? 0
        let now = DispatchTime.now().uptimeNanoseconds
        let elapsed = now >= start ? (now - start) : minimumHoldNanoseconds
        let remaining = elapsed < minimumHoldNanoseconds ? (minimumHoldNanoseconds - elapsed) : 0

        heldKeyReleaseTasks[keyCode]?.cancel()
        if remaining == 0 {
            heldKeyReleaseTasks.removeValue(forKey: keyCode)
            peripheral.sendKeyboardReport(KeyboardReport(modifiers: restingModifiers))
        } else {
            heldKeyReleaseTasks[keyCode] = Task { [weak self] in
                try? await Task.sleep(nanoseconds: remaining)
                guard let self, !Task.isCancelled else { return }
                self.heldKeyReleaseTasks.removeValue(forKey: keyCode)
                self.peripheral.sendKeyboardReport(KeyboardReport(modifiers: self.restingModifiers))
            }
        }
    }

    /// Opens the native floating App Switcher by holding `modifier` (`⌘` on iPadOS/macOS, `Alt` on Android)
    /// for >1 BLE connection interval (45ms) before tapping `Tab` (or `Shift+Tab` when `backward` is true),
    /// keeping `modifier` held so the task list stays visible until confirmed or cancelled.
    public func triggerOrStepTaskSwitcher(
        modifier: KeyboardModifiers? = nil,
        backward: Bool = false
    ) {
        let resolvedModifier = modifier ?? (isTaskSwitcherActive ? activeTaskSwitcherModifier : .leftGUI)
        if isTaskSwitcherActive && activeTaskSwitcherModifier != resolvedModifier {
            keyboardComposer.directHeldModifiers.remove(activeTaskSwitcherModifier)
        }
        let needsInitialModifierHold = !isTaskSwitcherActive || !keyboardComposer.directHeldModifiers.contains(resolvedModifier)
        isTaskSwitcherActive = true
        activeTaskSwitcherModifier = resolvedModifier
        if needsInitialModifierHold {
            keyboardComposer.directHeldModifiers.insert(resolvedModifier)
            oneShotModifiers.remove(resolvedModifier)
            lockedModifiers.remove(resolvedModifier)
            keyboardComposer.lockedModifiers = lockedModifiers
        }
        syncPublishedKeyboardState()
        let resting = restingModifiers
        let stepModifiers = backward ? resting.union(.leftShift) : resting
        var steps: [PacedKeyboardStep] = []
        if needsInitialModifierHold {
            steps.append(
                PacedKeyboardStep(
                    report: KeyboardReport(modifiers: resting, keyCodes: []),
                    holdNanoseconds: max(Self.modifierPreHoldNanoseconds, 45_000_000)
                )
            )
        }
        if backward {
            steps.append(
                PacedKeyboardStep(
                    report: KeyboardReport(modifiers: stepModifiers, keyCodes: []),
                    holdNanoseconds: Self.modifierPreHoldNanoseconds
                )
            )
        }
        steps.append(
            PacedKeyboardStep(
                report: KeyboardReport(modifiers: stepModifiers, keyCodes: [.tab]),
                holdNanoseconds: max(Self.shortcutKeyHoldNanoseconds, 45_000_000)
            )
        )
        if backward {
            steps.append(
                PacedKeyboardStep(
                    report: KeyboardReport(modifiers: stepModifiers, keyCodes: []),
                    holdNanoseconds: Self.modifierPostReleaseNanoseconds
                )
            )
        }
        steps.append(
            PacedKeyboardStep(
                report: KeyboardReport(modifiers: resting, keyCodes: []),
                holdNanoseconds: Self.modifierPostReleaseNanoseconds
            )
        )
        enqueueKeyboardSteps(steps)
    }

    /// Confirms the highlighted/hovered app in the floating App Switcher by releasing the held switcher modifier.
    public func confirmTaskSwitcher(modifier: KeyboardModifiers? = nil) {
        guard isTaskSwitcherActive else { return }
        let targetModifier = modifier ?? activeTaskSwitcherModifier
        isTaskSwitcherActive = false
        activeTaskSwitcherModifier = .leftGUI
        setHeldModifier(targetModifier, pressed: false)
    }

    /// Dismisses the floating App Switcher without switching apps (`Esc` while modifier is held, then release it).
    public func cancelTaskSwitcher(modifier: KeyboardModifiers? = nil) {
        guard isTaskSwitcherActive else { return }
        let targetModifier = modifier ?? activeTaskSwitcherModifier
        let held = restingModifiers
        isTaskSwitcherActive = false
        activeTaskSwitcherModifier = .leftGUI
        keyboardComposer.directHeldModifiers.remove(targetModifier)
        syncPublishedKeyboardState()
        let afterRelease = restingModifiers
        enqueueKeyboardSteps([
            PacedKeyboardStep(
                report: KeyboardReport(modifiers: held, keyCodes: [.escape]),
                holdNanoseconds: Self.shortcutKeyHoldNanoseconds
            ),
            PacedKeyboardStep(
                report: KeyboardReport(modifiers: held, keyCodes: []),
                holdNanoseconds: Self.modifierPostReleaseNanoseconds
            ),
            PacedKeyboardStep(
                report: KeyboardReport(modifiers: afterRelease, keyCodes: []),
                holdNanoseconds: 0
            )
        ])
    }

    /// Sends an Apple Globe (`0x029D`) + Key chord over Consumer Report ID 5 + Keyboard Report ID 2.
    /// Used on iPadOS for native system shortcuts such as Globe+Up (App Switcher) and Globe+H (Home).
    public func pressGlobeShortcut(_ keyCode: HIDKeyCode, modifiers: KeyboardModifiers = []) {
        guard !isBackgroundInputSuspended else { return }
        globeShortcutTask?.cancel()
        let resting = restingModifiers
        let holdNanos: UInt64 = 28_000_000
        globeShortcutTask = Task { [weak self] in
            guard let self else { return }
            self.peripheral.sendConsumerReport(ConsumerReport(usage: .acKeyboardLayoutSelect))
            try? await Task.sleep(nanoseconds: holdNanos)
            guard !Task.isCancelled else {
                self.peripheral.sendConsumerReport(.released)
                return
            }
            self.peripheral.sendKeyboardReport(KeyboardReport(modifiers: modifiers, keyCodes: [keyCode]))
            try? await Task.sleep(nanoseconds: holdNanos)
            guard !Task.isCancelled else {
                self.peripheral.sendKeyboardReport(KeyboardReport(modifiers: self.restingModifiers, keyCodes: []))
                self.peripheral.sendConsumerReport(.released)
                return
            }
            self.peripheral.sendKeyboardReport(KeyboardReport(modifiers: resting, keyCodes: []))
            try? await Task.sleep(nanoseconds: holdNanos)
            self.peripheral.sendConsumerReport(.released)
            self.globeShortcutTask = nil
        }
    }

    /// Sends a single key combination directly (ignoring latched modifiers), useful for shortcut buttons.
    public func pressShortcut(_ keyCode: HIDKeyCode, modifiers: KeyboardModifiers) {
        guard !isBackgroundInputSuspended else { return }
        let steps = Self.buildKeyPressSequence(
            keyCode: keyCode,
            combinedModifiers: modifiers,
            restingModifiers: restingModifiers,
            keystrokePacingNanoseconds: keystrokePacingNanoseconds
        )
        enqueueKeyboardSteps(steps)
    }

    public func typeCharacter(_ character: Character) {
        guard !isBackgroundInputSuspended, let stroke = USKeyboardLayout.keyStroke(for: character) else { return }
        let combined = effectiveModifiers.union(stroke.modifiers)
        let steps = Self.buildKeyPressSequence(
            keyCode: stroke.keyCode,
            combinedModifiers: combined,
            restingModifiers: restingModifiers,
            keystrokePacingNanoseconds: keystrokePacingNanoseconds
        )
        enqueueKeyboardSteps(steps)
        if !oneShotModifiers.isEmpty {
            oneShotModifiers = []
        }
    }

    public func typeText(_ text: String) {
        guard !isBackgroundInputSuspended, !text.isEmpty else { return }
        let latched = effectiveModifiers
        let resting = restingModifiers
        var steps: [PacedKeyboardStep] = []
        steps.reserveCapacity(text.count * 2)
        for character in text {
            guard let stroke = USKeyboardLayout.keyStroke(for: character) else { continue }
            steps.append(
                PacedKeyboardStep(
                    report: KeyboardReport(modifiers: latched.union(stroke.modifiers), keyCodes: [stroke.keyCode]),
                    holdNanoseconds: keystrokePacingNanoseconds
                )
            )
            steps.append(
                PacedKeyboardStep(
                    report: KeyboardReport(modifiers: resting, keyCodes: []),
                    holdNanoseconds: keystrokePacingNanoseconds
                )
            )
        }
        guard !steps.isEmpty else { return }
        enqueueKeyboardSteps(steps)
        if !oneShotModifiers.isEmpty {
            oneShotModifiers = []
        }
    }

    public func releaseAllKeys() {
        keyboardDrainTask?.cancel()
        keyboardDrainTask = nil
        consumerTapTask?.cancel()
        consumerTapTask = nil
        globeShortcutTask?.cancel()
        globeShortcutTask = nil
        isDrainingKeyboardQueue = false
        keyboardQueue.removeAll()
        cancelAllHoldTasksAndClearComposer()
        isTaskSwitcherActive = false
        emitKeyboardReport(.released)
    }

    // MARK: - Consumer Media Controls

    public func tapConsumer(_ usage: ConsumerUsage) {
        guard usage != .none else { return }
        consumerTapTask?.cancel()
        consumerMinHoldTask?.cancel()
        consumerMinHoldTask = nil
        emitConsumerReport(ConsumerReport(usage: usage))
        consumerTapTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: Self.consumerTapHoldNanoseconds)
            guard let self, !Task.isCancelled else { return }
            self.emitConsumerReport(.released)
            self.consumerTapTask = nil
        }
    }

    public func setConsumerKey(_ usage: ConsumerUsage, pressed: Bool) {
        if pressed {
            guard !isBackgroundInputSuspended, usage != .none else { return }
            consumerTapTask?.cancel()
            consumerTapTask = nil
            consumerMinHoldTask?.cancel()
            consumerMinHoldTask = nil
            guard directConsumerHold?.usage != usage else { return }
            directConsumerHold = ActiveConsumerHold(
                token: UUID(),
                usage: usage,
                pressStartNanos: DispatchTime.now().uptimeNanoseconds
            )
            physicallyHeldConsumerUsage = usage
            emitConsumerReport(ConsumerReport(usage: usage))
        } else {
            consumerTapTask?.cancel()
            consumerTapTask = nil
            guard let existing = directConsumerHold else { return }
            directConsumerHold = nil
            finishConsumerRelease(pressStartNanos: existing.pressStartNanos)
        }
    }

    // MARK: - Gamepad Controls

    public func setGamepadButton(_ button: GamepadButtons, pressed: Bool) {
        guard !isBackgroundInputSuspended else { return }
        var updated = gamepadState
        if pressed {
            updated.buttons.insert(button)
        } else {
            updated.buttons.remove(button)
        }
        guard updated != gamepadState else { return }
        gamepadState = updated
        peripheral.sendGamepadReport(updated, coalesceable: false)
    }

    /// Sets the dedicated Xbox Series X Share / Switch Capture button (Byte 15 bit 0, Consumer Record 0x00B2).
    public func setGamepadShare(pressed: Bool) {
        guard !isBackgroundInputSuspended, gamepadState.sharePressed != pressed else { return }
        var updated = gamepadState
        updated.sharePressed = pressed
        gamepadState = updated
        peripheral.sendGamepadReport(updated, coalesceable: false)
    }

    /// Sets the Left Trigger (LT / ZL / Brake) analog depression in `[0.0, 1.0]` (0...1023).
    public func setLeftTrigger(_ normalized: Double) {
        guard !isBackgroundInputSuspended else { return }
        let value = GamepadReport.encodeTrigger(normalized)
        guard gamepadState.leftTrigger != value else { return }
        var updated = gamepadState
        updated.leftTrigger = value
        let isDiscreteEdge = value == 0 || value == GamepadReport.triggerMax
        gamepadState = updated
        peripheral.sendGamepadReport(updated, coalesceable: !isDiscreteEdge)
    }

    /// Sets the Right Trigger (RT / ZR / Accelerator) analog depression in `[0.0, 1.0]` (0...1023).
    public func setRightTrigger(_ normalized: Double) {
        guard !isBackgroundInputSuspended else { return }
        let value = GamepadReport.encodeTrigger(normalized)
        guard gamepadState.rightTrigger != value else { return }
        var updated = gamepadState
        updated.rightTrigger = value
        let isDiscreteEdge = value == 0 || value == GamepadReport.triggerMax
        gamepadState = updated
        peripheral.sendGamepadReport(updated, coalesceable: !isDiscreteEdge)
    }

    public func setGamepadHat(_ direction: GamepadHatDirection) {
        guard !isBackgroundInputSuspended, gamepadState.hat != direction else { return }
        var updated = gamepadState
        updated.hat = direction
        gamepadState = updated
        peripheral.sendGamepadReport(updated, coalesceable: false)
    }

    public func setLeftStick(x: Double, y: Double) {
        guard !isBackgroundInputSuspended else { return }
        let newX = GamepadReport.encodeAxis(x)
        let newY = GamepadReport.encodeAxis(y)
        guard gamepadState.leftX != newX || gamepadState.leftY != newY else { return }
        var updated = gamepadState
        updated.leftX = newX
        updated.leftY = newY
        gamepadState = updated
        let isReleasingToCenter = (newX == GamepadReport.axisCenter && newY == GamepadReport.axisCenter)
        peripheral.sendGamepadReport(updated, coalesceable: !isReleasingToCenter)
    }

    public func setRightStick(x: Double, y: Double) {
        guard !isBackgroundInputSuspended else { return }
        let newX = GamepadReport.encodeAxis(x)
        let newY = GamepadReport.encodeAxis(y)
        guard gamepadState.rightX != newX || gamepadState.rightY != newY else { return }
        var updated = gamepadState
        updated.rightX = newX
        updated.rightY = newY
        gamepadState = updated
        let isReleasingToCenter = (newX == GamepadReport.axisCenter && newY == GamepadReport.axisCenter)
        peripheral.sendGamepadReport(updated, coalesceable: !isReleasingToCenter)
    }

    public func resetGamepad() {
        guard gamepadState != .neutral else { return }
        gamepadState = .neutral
        peripheral.sendGamepadReport(.neutral, coalesceable: false)
    }

    public func releaseAllInputs() {
        releaseAllMouseButtons()
        releaseAllKeys()
        physicallyHeldConsumerUsage = .none
        emitConsumerReport(.released)
        resetGamepad()
    }

    private func enqueueKeyboardSteps(_ steps: [PacedKeyboardStep]) {
        guard !steps.isEmpty else { return }
        keyboardQueue.append(contentsOf: steps)
        guard !isDrainingKeyboardQueue else { return }
        isDrainingKeyboardQueue = true
        keyboardDrainTask = Task { [weak self] in
            await self?.drainKeyboardQueue()
        }
    }

    private func drainKeyboardQueue() async {
        while !Task.isCancelled, !keyboardQueue.isEmpty {
            let next = keyboardQueue.removeFirst()
            emitKeyboardReport(next.report)
            if next.holdNanoseconds > 0 {
                try? await Task.sleep(nanoseconds: next.holdNanoseconds)
            }
        }
        isDrainingKeyboardQueue = false
    }
}
