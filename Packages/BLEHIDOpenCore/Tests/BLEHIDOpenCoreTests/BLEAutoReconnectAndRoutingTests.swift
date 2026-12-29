import CoreBluetooth
import CoreBluetooth
import Foundation
import Testing
@testable import BLEHIDOpenCore

@Suite("BLE Foreground Auto-Reconnect & Persistent Host Routing")
struct BLEAutoReconnectAndRoutingTests {
    @Test("Foreground policy bounces advertising when returning from background with zero active hosts")
    func foregroundBounceWhenReturningWithoutActiveHost() {
        // Returned to foreground after 10 seconds in background with 0 active hosts -> bounce ADV + arm watchdog
        let action = BLEPeripheralReconnectPolicy.decideForegroundAction(
            autoAdvertise: true,
            wasExplicitlyStoppedByUser: false,
            hasPeripheralManager: true,
            isBluetoothPoweredOn: true,
            isServiceReady: true,
            isAdvertising: true,
            hasActiveHost: false,
            secondsSinceLastAdvertisingStart: 10.0
        )
        #expect(action == .bounceAdvertisingAndWatchdog)

        // Cold launch just started advertising 0.2s ago -> arm watchdog only, no redundant stop/start churn
        let coldAction = BLEPeripheralReconnectPolicy.decideForegroundAction(
            autoAdvertise: true,
            wasExplicitlyStoppedByUser: false,
            hasPeripheralManager: true,
            isBluetoothPoweredOn: true,
            isServiceReady: true,
            isAdvertising: true,
            hasActiveHost: false,
            secondsSinceLastAdvertisingStart: 0.2
        )
        #expect(coldAction == .armWatchdogOnly)

        // Explicit manual stop is respected when returning to foreground
        let stoppedAction = BLEPeripheralReconnectPolicy.decideForegroundAction(
            autoAdvertise: true,
            wasExplicitlyStoppedByUser: true,
            hasPeripheralManager: true,
            isBluetoothPoweredOn: true,
            isServiceReady: true,
            isAdvertising: false,
            hasActiveHost: false,
            secondsSinceLastAdvertisingStart: nil
        )
        #expect(stoppedAction == .none)

        // Auto-advertise disabled is respected
        let disabledAction = BLEPeripheralReconnectPolicy.decideForegroundAction(
            autoAdvertise: false,
            wasExplicitlyStoppedByUser: false,
            hasPeripheralManager: true,
            isBluetoothPoweredOn: true,
            isServiceReady: true,
            isAdvertising: false,
            hasActiveHost: false,
            secondsSinceLastAdvertisingStart: nil
        )
        #expect(disabledAction == .none)

        // Peripheral not initialized yet -> start peripheral
        let uninitAction = BLEPeripheralReconnectPolicy.decideForegroundAction(
            autoAdvertise: true,
            wasExplicitlyStoppedByUser: false,
            hasPeripheralManager: false,
            isBluetoothPoweredOn: false,
            isServiceReady: false,
            isAdvertising: false,
            hasActiveHost: false,
            secondsSinceLastAdvertisingStart: nil
        )
        #expect(uninitAction == .startPeripheral)

        // Active host already connected (e.g. Mac/iPad) but advertising stopped -> resume advertising
        // so additional paired hosts (e.g. Windows) can still discover & reconnect!
        let connectedNotAdvertisingAction = BLEPeripheralReconnectPolicy.decideForegroundAction(
            autoAdvertise: true,
            wasExplicitlyStoppedByUser: false,
            hasPeripheralManager: true,
            isBluetoothPoweredOn: true,
            isServiceReady: true,
            isAdvertising: false,
            hasActiveHost: true,
            secondsSinceLastAdvertisingStart: 30.0
        )
        #expect(connectedNotAdvertisingAction == .startAdvertising)

        // Active host connected AND already advertising -> stay steady without bouncing
        let connectedAndAdvertisingAction = BLEPeripheralReconnectPolicy.decideForegroundAction(
            autoAdvertise: true,
            wasExplicitlyStoppedByUser: false,
            hasPeripheralManager: true,
            isBluetoothPoweredOn: true,
            isServiceReady: true,
            isAdvertising: true,
            hasActiveHost: true,
            secondsSinceLastAdvertisingStart: 30.0
        )
        #expect(connectedAndAdvertisingAction == .none)
    }

    @Test("Host selection never activates more than one device")
    func persistentExclusiveHostFocusAndPause() {
        let mac = UUID()
        let windows = UUID()
        let ipad = UUID()

        var pref = HostRoutingPreference()
        // Nothing receives input until a host is selected.
        #expect(pref.shouldStartPaused(for: mac))
        #expect(pref.shouldStartPaused(for: windows))

        // User chooses exclusive control on Windows PC
        pref.focus(windows)
        #expect(pref.focusedHostID == windows)
        #expect(pref.shouldStartPaused(for: windows) == false)
        #expect(pref.shouldStartPaused(for: mac) == true)
        #expect(pref.shouldStartPaused(for: ipad) == true)

        // Resuming another host switches focus rather than enabling both.
        pref.setPaused(mac, paused: false, knownHostIDs: [mac, windows, ipad])
        #expect(pref.focusedHostID == mac)
        #expect(pref.shouldStartPaused(for: windows))
        #expect(pref.shouldStartPaused(for: mac) == false)
        #expect(pref.shouldStartPaused(for: ipad) == true)

        // Pausing all clears focus and keeps every host paused.
        pref.clearFocusAndPauseAll(knownHostIDs: [mac, windows, ipad])
        #expect(pref.focusedHostID == nil)
        #expect(pref.shouldStartPaused(for: mac))
        #expect(pref.shouldStartPaused(for: windows))
        #expect(pref.shouldStartPaused(for: ipad))

        // A cleared selection never makes all hosts active.
        pref.resumeAll()
        #expect(pref.focusedHostID == nil)
        #expect(pref.shouldStartPaused(for: mac))
        #expect(pref.shouldStartPaused(for: ipad))
    }

    @Test("BLEHIDPeripheralManager persists focused host and pauseAllHosts clears focus cleanly")
    @MainActor
    func peripheralManagerPersistsRoutingAcrossLaunches() {
        let suiteName = "test.ble.routing.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let targetHost = UUID()
        defaults.set(targetHost.uuidString, forKey: "ble.routing.focusedHostID")

        let restored = BLEHIDPeripheralManager(defaults: defaults)
        #expect(restored.focusedHostID == targetHost)

        restored.pauseAllHosts()
        #expect(restored.focusedHostID == nil)
        #expect(restored.lastError == nil)

        let relaunched = BLEHIDPeripheralManager(defaults: defaults)
        #expect(relaunched.focusedHostID == nil)
    }

    @Test("Known hosts persist across relaunches, migrate legacy names, and support removal")
    @MainActor
    func knownHostsPersistAndMigrate() {
        let suiteName = "test.ble.hosts.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let legacyHost = UUID()
        defaults.set([legacyHost.uuidString: "MacBook Pro"], forKey: "ble.knownHostNames")

        let migrated = BLEHIDPeripheralManager(defaults: defaults)
        #expect(migrated.knownHost(for: legacyHost)?.lastKnownName == "MacBook Pro")

        let ipad = UUID()
        let earlier = Date(timeIntervalSince1970: 1_700_000_000)
        let later = Date(timeIntervalSince1970: 1_700_001_000)
        migrated.rememberHost(ipad, name: "iPad Air", connectedAt: earlier)
        migrated.rememberHost(ipad, name: nil, connectedAt: later)

        let reloaded = BLEHIDPeripheralManager(defaults: defaults)
        #expect(reloaded.knownHost(for: ipad)?.lastKnownName == "iPad Air")
        #expect(reloaded.knownHost(for: ipad)?.lastConnectedAt == later)

        defaults.set(ipad.uuidString, forKey: "ble.routing.focusedHostID")
        let withFocus = BLEHIDPeripheralManager(defaults: defaults)
        #expect(withFocus.focusedHostID == ipad)
        withFocus.removeKnownHost(ipad)
        #expect(withFocus.knownHost(for: ipad) == nil)
        #expect(withFocus.focusedHostID == nil)
    }

    @Test("Unified host list groups connected and remembered hosts ahead of unverified nearby devices")
    func unifiedHostListOrderingAndGrouping() {
        let activeID = UUID()
        let standbyID = UUID()
        let connectingID = UUID()
        let waitingHIDID = UUID()
        let offlineFocusedID = UUID()
        let offlineRecentID = UUID()
        let offlineOlderID = UUID()
        let bandStrongID = UUID()
        let bandWeakID = UUID()

        let hidChar = HIDUUID.report.uuidString
        let now = Date()

        let entries = UnifiedHostListBuilder.build(
            knownHosts: [
                KnownHost(id: offlineOlderID, lastKnownName: "Old Mac", lastConnectedAt: now.addingTimeInterval(-3600)),
                KnownHost(id: offlineRecentID, lastKnownName: "Recent iPad", lastConnectedAt: now.addingTimeInterval(-60)),
                KnownHost(id: activeID, lastKnownName: "iPad Air", lastConnectedAt: now),
                KnownHost(id: standbyID, lastKnownName: "MacBook Pro", lastConnectedAt: now.addingTimeInterval(-10))
            ],
            connectedHosts: [
                ConnectedHost(id: standbyID, subscribedCharacteristics: [hidChar], isPaused: true),
                ConnectedHost(id: activeID, subscribedCharacteristics: [hidChar], isPaused: false)
            ],
            focusedHostID: activeID,
            nearbyDevices: [
                NearbyBLEDevice(id: bandWeakID, name: "Nearby Laptop", rssi: -82, isConnectable: true),
                NearbyBLEDevice(id: bandStrongID, name: "Xiaomi Band", rssi: -45, isConnectable: true),
                NearbyBLEDevice(id: waitingHIDID, name: "Some BLE", rssi: -50, isConnectable: true, isConnected: true)
            ],
            connectingPeerIDs: [connectingID],
            connectedPeerIDs: [waitingHIDID],
            nameLookup: { _ in nil }
        )

        #expect(entries.map(\.id) == [
            activeID,
            standbyID,
            connectingID,
            waitingHIDID,
            offlineRecentID,
            offlineOlderID,
            bandStrongID,
            bandWeakID
        ])
        #expect(entries.map(\.state) == [
            .active,
            .connectedStandby,
            .connecting,
            .bleConnectedWaitingHID,
            .offlineKnown,
            .offlineKnown,
            .nearbyDiscovered,
            .nearbyDiscovered
        ])

        // When the focused host goes offline while another host is still connected,
        // the standby host remains standby (never auto-activated) and the offline focused host is surfaced.
        let offlineEntries = UnifiedHostListBuilder.build(
            knownHosts: [
                KnownHost(id: offlineFocusedID, lastKnownName: "MacBook Pro", lastConnectedAt: now),
                KnownHost(id: standbyID, lastKnownName: "iPad Air", lastConnectedAt: now.addingTimeInterval(-30))
            ],
            connectedHosts: [
                ConnectedHost(id: standbyID, subscribedCharacteristics: [hidChar], isPaused: true)
            ],
            focusedHostID: offlineFocusedID,
            nearbyDevices: [],
            connectingPeerIDs: [],
            connectedPeerIDs: [],
            nameLookup: { _ in nil }
        )

        #expect(offlineEntries.map(\.id) == [standbyID, offlineFocusedID])
        #expect(offlineEntries.map(\.state) == [.connectedStandby, .offlineFocused])
    }

    @Test("HostDeviceType infers OS from host names, migrates legacy values, and preserves manual overrides")
    @MainActor
    func hostDeviceTypeInferenceAndPersistence() {
        #expect(HostDeviceType.infer(fromName: "Alex 的 MacBook Pro") == .macOS)
        #expect(HostDeviceType.infer(fromName: "小明的 iPad (2)") == .iPadOS)
        #expect(HostDeviceType.infer(fromName: "DESKTOP-9A3K2P") == .windows)
        #expect(HostDeviceType.infer(fromName: "客厅小米电视") == .androidTV)
        #expect(HostDeviceType.infer(fromName: "Google TV Shield") == .androidTV)
        #expect(HostDeviceType.infer(fromName: "Android Tablet") == .androidTablet)
        #expect(HostDeviceType.infer(fromName: "Galaxy Tab S9") == .androidTablet)
        #expect(HostDeviceType.infer(fromName: "OPPO Pad") == .androidTablet)
        #expect(HostDeviceType.infer(fromName: "Xiaomi Pad 6") == .androidTablet)
        #expect(HostDeviceType.infer(fromName: "HUAWEI MatePad") == .androidTablet)
        #expect(HostDeviceType.infer(fromName: "ThinkPad X1") == .windows)
        #expect(HostDeviceType.infer(fromName: "IdeaPad Pro") == .windows)
        #expect(HostDeviceType.infer(fromName: "Android TV") == .androidTV)
        #expect(HostDeviceType.infer(fromName: "Android") == .androidTV)
        #expect(HostDeviceType.infer(fromName: "Host 1234ABCD") == nil)
        #expect(HostDeviceType.fromStoredRawValue("windowsLinux") == .windows)

        let suiteName = "test.ble.devicetype.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let host = UUID()
        let manager = BLEHIDPeripheralManager(defaults: defaults)
        manager.rememberHost(host, name: "小明的 iPad (2)")
        #expect(manager.hostDeviceType(for: host) == .iPadOS)

        // Manual override persists across relaunches and is never overwritten by name updates
        manager.setHostDeviceType(.androidTV, for: host)
        manager.rememberHost(host, name: "MacBook Pro")
        let relaunched = BLEHIDPeripheralManager(defaults: defaults)
        #expect(relaunched.hostDeviceType(for: host) == .androidTV)
        relaunched.setHostDeviceType(.androidTablet, for: host)
        #expect(BLEHIDPeripheralManager(defaults: defaults).hostDeviceType(for: host) == .androidTablet)
    }

    @Test("Multi-signal HostDeviceType inference detects custom-named Windows hosts without misclassifying Mac, iPad, or Android")
    @MainActor
    func multiSignalHostDeviceTypeInference() throws {
        // Custom Windows hostname like WORKSTATION subscribed to HOGP without Apple/Boot signals -> .windows
        #expect(HostDeviceType.infer(fromName: "WORKSTATION") == nil)
        #expect(HostDeviceType.infer(from: HostDeviceSignals(name: "WORKSTATION", isSubscribedToHID: true)) == .windows)
        #expect(HostDeviceType.infer(from: HostDeviceSignals(name: "WORKSTATION", isSubscribedToHID: false)) == nil)

        // WindowsCompanion beacon & Microsoft 0x0006 company ID -> .windows
        #expect(HostDeviceSignals.manufacturerCompanyID(from: Data([0x06, 0x00, 0x01])) == 0x0006)
        #expect(HostDeviceSignals.manufacturerCompanyID(from: Data([0x4C, 0x00, 0x10])) == 0x004C)
        #expect(HostDeviceSignals.manufacturerCompanyID(from: Data([0x06])) == nil)
        #expect(HostDeviceType.infer(from: HostDeviceSignals(name: "WORKSTATION", isCompanionBeaconPeer: true)) == .windows)
        #expect(HostDeviceType.infer(from: HostDeviceSignals(name: "WORKSTATION", manufacturerCompanyID: 0x0006)) == .windows)

        // Custom-named Apple host with Apple 0x004C or Continuity service -> .macOS, while explicit iPad name stays .iPadOS
        #expect(HostDeviceType.infer(from: HostDeviceSignals(name: "Workstation", manufacturerCompanyID: 0x004C, isSubscribedToHID: true)) == .macOS)
        #expect(HostDeviceType.infer(from: HostDeviceSignals(name: "Workstation", exposesAppleServices: true, isSubscribedToHID: true)) == .macOS)
        #expect(HostDeviceType.infer(from: HostDeviceSignals(name: "小明的 iPad", manufacturerCompanyID: 0x004C, exposesAppleServices: true, isSubscribedToHID: true)) == .iPadOS)

        // Custom-named Android host subscribing to Boot + Report in Report Mode -> .androidTablet (upgrading provisional .windows)
        #expect(HostDeviceType.infer(from: HostDeviceSignals(name: "MySlate", subscribesToBootInReportMode: true, isSubscribedToHID: true)) == .androidTablet)

        // End-to-end persistence & signal upgrade inside BLEHIDPeripheralManager
        let suiteName = "test.ble.signals.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        // Legacy persisted KnownHost without isDeviceTypeUserSelected & nil deviceType
        let workstationID = UUID()
        let legacyJSON = """
        [{"id":"\(workstationID.uuidString)","lastKnownName":"WORKSTATION","lastConnectedAt":0}]
        """.data(using: .utf8)!
        defaults.set(legacyJSON, forKey: "ble.knownHosts")

        let manager = BLEHIDPeripheralManager(defaults: defaults)
        #expect(manager.knownHost(for: workstationID)?.isDeviceTypeUserSelected == false)
        manager.rememberHost(workstationID, name: "WORKSTATION", signals: HostDeviceSignals(name: "WORKSTATION", isSubscribedToHID: true))
        #expect(manager.hostDeviceType(for: workstationID) == .windows)

        // Late-arriving stronger signal upgrades provisional auto-inferred type when not user-locked
        let customMacID = UUID()
        manager.rememberHost(customMacID, name: nil, signals: HostDeviceSignals(isSubscribedToHID: true))
        #expect(manager.hostDeviceType(for: customMacID) == .windows)
        manager.updateKnownHostName(customMacID, name: "Alex 的 MacBook Pro")
        #expect(manager.hostDeviceType(for: customMacID) == .macOS)

        // Late-arriving Android Boot subscription upgrades provisional .windows -> .androidTablet
        let customAndroidID = UUID()
        manager.rememberHost(customAndroidID, name: "CustomDevice", signals: HostDeviceSignals(name: "CustomDevice", isSubscribedToHID: true))
        #expect(manager.hostDeviceType(for: customAndroidID) == .windows)
        manager.updateHostSignals(HostDeviceSignals(subscribesToBootInReportMode: true, isSubscribedToHID: true), for: customAndroidID)
        #expect(manager.hostDeviceType(for: customAndroidID) == .androidTablet)

        // User manual selection locks deviceType so later signals or aliases never overwrite it
        manager.setHostDeviceType(.macOS, for: workstationID)
        manager.updateHostSignals(HostDeviceSignals(isCompanionBeaconPeer: true, isSubscribedToHID: true), for: workstationID)
        manager.inferDeviceTypeFromAliasIfUnset("Windows 办公机", for: workstationID)
        #expect(manager.hostDeviceType(for: workstationID) == .macOS)
        #expect(BLEHIDPeripheralManager(defaults: defaults).hostDeviceType(for: workstationID) == .macOS)
    }

    @Test("Stale GATT cache policy refreshes once when host subscribes without reading live Report Map")
    func staleGATTCachePolicyDetectsIPadCachedHandles() {
        let expected: Set<UInt8> = [1, 8, 2, 5, 6]

        // iCloud-paired iPad reused darwin-bt-remote's cached handles (never read Report Map, only hit 3 of 5 input reports)
        #expect(BLEStaleGATTCachePolicy.shouldRefreshForSubscribedHost(
            enableWorkaround: true,
            hasReadReportMapInSession: false,
            hasAlreadyRefreshedHost: false,
            subscribedInputReportIDs: [1, 8, 2],
            expectedInputReportIDs: expected,
            isTriggeredByExplicitHostFocus: false
        ) == true)

        // Same-app clean reconnect hit all 5 expected reports -> stay quiet on passive subscribe
        #expect(BLEStaleGATTCachePolicy.shouldRefreshForSubscribedHost(
            enableWorkaround: true,
            hasReadReportMapInSession: false,
            hasAlreadyRefreshedHost: false,
            subscribedInputReportIDs: expected,
            expectedInputReportIDs: expected,
            isTriggeredByExplicitHostFocus: false
        ) == false)

        // Healthy Windows host reconnecting with valid cached GATT table subscribes to all expected
        // input reports without re-reading Report Map -> NEVER emit disruptive mid-session Service Changed!
        #expect(BLEStaleGATTCachePolicy.shouldRefreshForSubscribedHost(
            enableWorkaround: true,
            hasReadReportMapInSession: false,
            hasAlreadyRefreshedHost: false,
            subscribedInputReportIDs: expected,
            expectedInputReportIDs: expected,
            isTriggeredByExplicitHostFocus: true
        ) == false)

        // Mismatched/partial cache on explicit focus -> still refreshes once to heal stale handles
        #expect(BLEStaleGATTCachePolicy.shouldRefreshForSubscribedHost(
            enableWorkaround: true,
            hasReadReportMapInSession: false,
            hasAlreadyRefreshedHost: false,
            subscribedInputReportIDs: [1, 2],
            expectedInputReportIDs: expected,
            isTriggeredByExplicitHostFocus: true
        ) == true)

        // Already refreshed once OR host already read fresh Report Map -> never loop
        #expect(BLEStaleGATTCachePolicy.shouldRefreshForSubscribedHost(
            enableWorkaround: true,
            hasReadReportMapInSession: false,
            hasAlreadyRefreshedHost: true,
            subscribedInputReportIDs: [1, 8, 2],
            expectedInputReportIDs: expected,
            isTriggeredByExplicitHostFocus: true
        ) == false)

        #expect(BLEStaleGATTCachePolicy.shouldRefreshForSubscribedHost(
            enableWorkaround: true,
            hasReadReportMapInSession: true,
            hasAlreadyRefreshedHost: false,
            subscribedInputReportIDs: [1, 2],
            expectedInputReportIDs: expected,
            isTriggeredByExplicitHostFocus: true
        ) == false)
    }

    @Test("Startup Service Changed policy wakes silent bonded Android hosts without disrupting active Windows hosts")
    func startupServiceChangedPolicyForSilentAndroidReconnect() {
        let androidPad = UUID()
        let windowsPC = UUID()
        let macBook = UUID()
        let now = Date()

        let knownHosts = [
            KnownHost(id: androidPad, lastKnownName: "OPPO Pad", lastConnectedAt: now, deviceType: .androidTablet),
            KnownHost(id: windowsPC, lastKnownName: "DESKTOP-WIN", lastConnectedAt: now, deviceType: .windows),
            KnownHost(id: macBook, lastKnownName: "MacBook Pro", lastConnectedAt: now, deviceType: .macOS)
        ]

        // Focused Android host has not subscribed after restart -> emit once
        #expect(BLEStartupServiceChangedPolicy.shouldEmitStartupRefresh(
            enableWorkaround: true,
            hasEmittedForCurrentSession: false,
            focusedHostID: androidPad,
            knownHosts: knownHosts,
            subscribedHostIDs: [macBook]
        ) == true)

        // Focused Windows host already subscribed -> stay silent so mshidumdf is untouched
        #expect(BLEStartupServiceChangedPolicy.shouldEmitStartupRefresh(
            enableWorkaround: true,
            hasEmittedForCurrentSession: false,
            focusedHostID: windowsPC,
            knownHosts: knownHosts,
            subscribedHostIDs: [windowsPC]
        ) == false)

        // Focused Windows host NOT yet subscribed (starting hidbthle.sys) -> stay silent to prevent Code 10
        #expect(BLEStartupServiceChangedPolicy.shouldEmitStartupRefresh(
            enableWorkaround: true,
            hasEmittedForCurrentSession: false,
            focusedHostID: windowsPC,
            knownHosts: knownHosts,
            subscribedHostIDs: []
        ) == false)

        // Focused Android host, but a Windows host is actively starting (tracked) -> stay silent to prevent Code 10
        #expect(BLEStartupServiceChangedPolicy.shouldEmitStartupRefresh(
            enableWorkaround: true,
            hasEmittedForCurrentSession: false,
            focusedHostID: androidPad,
            knownHosts: knownHosts,
            subscribedHostIDs: [],
            trackedHostIDs: [windowsPC]
        ) == false)

        // Focused Mac already subscribed and Windows is NOT subscribed, while a known Android tablet
        // hasn't subscribed yet -> emit once so Android can appear as standby
        #expect(BLEStartupServiceChangedPolicy.shouldEmitStartupRefresh(
            enableWorkaround: true,
            hasEmittedForCurrentSession: false,
            focusedHostID: macBook,
            knownHosts: knownHosts,
            subscribedHostIDs: [macBook]
        ) == true)

        // Already emitted once in this session or workaround disabled -> never loop
        #expect(BLEStartupServiceChangedPolicy.shouldEmitStartupRefresh(
            enableWorkaround: true,
            hasEmittedForCurrentSession: true,
            focusedHostID: androidPad,
            knownHosts: knownHosts,
            subscribedHostIDs: []
        ) == false)

        #expect(BLEStartupServiceChangedPolicy.shouldEmitStartupRefresh(
            enableWorkaround: false,
            hasEmittedForCurrentSession: false,
            focusedHostID: androidPad,
            knownHosts: knownHosts,
            subscribedHostIDs: []
        ) == false)
    }

    @Test("Boot protocol routing skips hosts already receiving Report protocol notifications in Report Mode")
    func bootProtocolRoutingPreventsAndroidDualSendLoop() {
        let androidPad = UUID()
        let bootOnlyHost = UUID()

        // In Report Mode (0x01), Android subscribes to both 0x2A4D and 0x2A22/0x2A33.
        // Only boot-only hosts should receive Boot characteristic notifications.
        #expect(HIDBootProtocolRouting.bootRecipientIDs(
            bootSubscriberIDs: [androidPad, bootOnlyHost],
            reportRecipientIDs: [androidPad],
            protocolMode: 0x01
        ) == [bootOnlyHost])

        // In Boot Mode (0x00), all Boot subscribers receive Boot characteristic notifications.
        #expect(HIDBootProtocolRouting.bootRecipientIDs(
            bootSubscriberIDs: [androidPad, bootOnlyHost],
            reportRecipientIDs: [androidPad],
            protocolMode: 0x00
        ) == [androidPad, bootOnlyHost])
    }

    @Test("Watched connection peer IDs canonicalize order and duplicates so host re-sorting avoids event storms")
    func watchedConnectionPeerIDsCanonicalizeSetOrder() {
        let hostA = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
        let hostB = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!
        let hostC = UUID(uuidString: "33333333-3333-3333-3333-333333333333")!

        let order1 = BLEConnectionMonitor.canonicalWatchedPeerIDs([hostB, hostA, hostB])
        let order2 = BLEConnectionMonitor.canonicalWatchedPeerIDs([hostA, hostB])
        #expect(order1 == order2)
        #expect(order1 == [hostA, hostB])

        let withAddedHost = BLEConnectionMonitor.canonicalWatchedPeerIDs([hostB, hostC, hostA])
        #expect(withAddedHost != order1)
        #expect(withAddedHost == [hostA, hostB, hostC])
    }

    @Test("Foreground-only BLEConnectionMonitor omits CBCentralManagerOptionRestoreIdentifierKey")
    func centralManagerOptionsOmitBackgroundRestoreIdentifier() {
        let options = BLEConnectionMonitor.centralManagerInitOptions()
        #expect(options[CBCentralManagerOptionRestoreIdentifierKey] == nil)
        #expect((options[CBCentralManagerOptionShowPowerAlertKey] as? Bool) == true)
    }

    @Test("HIDDeviceController releases active inputs and suspends mouse, keyboard, and gamepad input while backgrounded")
    @MainActor
    func backgroundSuspendsKeyboardMouseAndGamepadInputs() {
        let controller = HIDDeviceController(configuration: HIDDeviceConfiguration(deviceName: "TestBG"))
        controller.setMouseButton(.left, pressed: true)
        controller.setHeldModifier(.leftGUI, pressed: true)
        controller.setGamepadButton(.south, pressed: true)
        #expect(controller.pressedMouseButtons.contains(.left))
        #expect(controller.heldModifiers.contains(.leftGUI))
        #expect(controller.gamepadState.buttons.contains(.south))

        // Entering background releases all active inputs and suspends keyboard/mouse/gamepad state mutation.
        controller.handleAppDidEnterBackground()
        #expect(controller.isBackgroundInputSuspended)
        #expect(controller.pressedMouseButtons.isEmpty)
        #expect(controller.heldModifiers.isEmpty)
        #expect(controller.gamepadState == .neutral)

        controller.setMouseButton(.left, pressed: true)
        controller.moveAbsolutePointer(normalizedX: 0.9, normalizedY: 0.1)
        controller.setHeldModifier(.leftShift, pressed: true)
        controller.setGamepadButton(.east, pressed: true)
        #expect(controller.pressedMouseButtons.isEmpty)
        #expect(controller.absolutePointerX == 0.5)
        #expect(controller.heldModifiers.isEmpty)
        #expect(controller.gamepadState == .neutral)

        // Returning to foreground immediately re-enables keyboard/mouse/gamepad inputs.
        controller.handleAppDidBecomeActive(autoAdvertise: false)
        #expect(!controller.isBackgroundInputSuspended)
        controller.setMouseButton(.right, pressed: true)
        controller.moveAbsolutePointer(normalizedX: 0.8, normalizedY: 0.2)
        #expect(controller.pressedMouseButtons.contains(.right))
        #expect(controller.absolutePointerX == 0.8)
    }

    @Test("BLEHostEligibilityPolicy blocks Apple Watch across discovery, known hosts, focus, and unified lists without false positives")
    @MainActor
    func appleWatchBlockedEverywhereWithoutFalsePositives() throws {
        for name in [
            "Apple Watch",
            "Apple\u{00A0}Watch",
            "小明’s Apple\u{00A0}Watch",
            "小明的Apple\u{202F}Watch Ultra 2",
            "Alex’s Apple Watch",
            "Alex's Apple Watch Ultra 2",
            "小明的 Apple Watch Series 10",
            "我的苹果手表",
            "Alex's Watch",
            "Watch Ultra 2",
            "Watch SE",
            "我的手表",
            "Watch7,4",
            "Watch"
        ] {
            #expect(BLEHostEligibilityPolicy.isUnsupportedHostName(name))
        }

        for name in [
            "MacBook Pro",
            "Alex's iPad Pro",
            "DESKTOP-WIN11",
            "Overwatch-PC",
            "Nightwatch-Linux",
            "OPPO Pad 3 Pro",
            nil,
            ""
        ] {
            #expect(!BLEHostEligibilityPolicy.isUnsupportedHostName(name))
        }

        let suite = "test.open.watch.block.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let watchID = UUID()
        let macID = UUID()
        let preSeeded = [
            KnownHost(id: watchID, lastKnownName: "Alex’s Apple Watch", lastConnectedAt: Date()),
            KnownHost(id: macID, lastKnownName: "MacBook Pro", lastConnectedAt: Date().addingTimeInterval(-60))
        ]
        defaults.set(try JSONEncoder().encode(preSeeded), forKey: "ble.knownHosts")
        defaults.set(watchID.uuidString, forKey: "ble.routing.focusedHostID")

        let manager = BLEHIDPeripheralManager(defaults: defaults)
        #expect(manager.knownHost(for: watchID) == nil)
        #expect(manager.knownHost(for: macID) != nil)
        #expect(manager.focusedHostID == nil)
        #expect(manager.isUnsupportedHost(watchID))

        let lateWatchID = UUID()
        manager.rememberHost(lateWatchID, name: nil)
        manager.updateKnownHostName(lateWatchID, name: "Apple Watch Ultra")
        #expect(manager.knownHost(for: lateWatchID) == nil)
        #expect(manager.isUnsupportedHost(lateWatchID))

        let unnamedWatchID = UUID()
        manager.rememberHost(unnamedWatchID, name: nil)
        manager.purgeUnsupportedKnownHosts { id in
            id == unnamedWatchID ? "Alex’s Apple Watch" : "MacBook Pro"
        }
        #expect(manager.knownHost(for: unnamedWatchID) == nil)

        let entries = UnifiedHostListBuilder.build(
            knownHosts: manager.knownHosts,
            connectedHosts: [],
            focusedHostID: nil,
            nearbyDevices: [
                NearbyBLEDevice(id: watchID, name: "Alex’s Apple Watch", rssi: -45, isConnectable: true, isConnected: true),
                NearbyBLEDevice(id: macID, name: "MacBook Pro", rssi: -55, isConnectable: true, isConnected: false)
            ],
            connectingPeerIDs: [],
            connectedPeerIDs: [watchID],
            nameLookup: { $0 == watchID ? "Alex’s Apple Watch" : "MacBook Pro" }
        )
        #expect(entries.map(\.id) == [macID])
    }

    @Test("BLEPeerWakeRecoveryPolicy schedules 2-step wake recovery for Android sleep/wake while protecting starting and healthy Windows sessions")
    func peerWakeRecoveryPolicyScheduleAndWindowsGuard() {
        #expect(BLEPeerWakeRecoveryPolicy.retrySchedule(
            enableWorkaround: true,
            isSubscribedToHID: true,
            isExplicitConnect: false,
            isKnownHost: true,
            isWakeExitSuspend: true,
            hostDeviceType: .androidTablet,
            hasActiveOrStartingWindowsHost: false
        ).isEmpty)

        // Connecting Windows host MUST NOT receive unsolicited Service Changed mid-startup (prevents Code 10 / 0xC00000E5).
        #expect(BLEPeerWakeRecoveryPolicy.retrySchedule(
            enableWorkaround: true,
            isSubscribedToHID: false,
            isExplicitConnect: false,
            isKnownHost: true,
            isWakeExitSuspend: false,
            hostDeviceType: .windows,
            hasActiveOrStartingWindowsHost: false
        ).isEmpty)

        let wakeSteps = BLEPeerWakeRecoveryPolicy.retrySchedule(
            enableWorkaround: true,
            isSubscribedToHID: false,
            isExplicitConnect: false,
            isKnownHost: true,
            isWakeExitSuspend: true,
            hostDeviceType: .androidTablet,
            hasActiveOrStartingWindowsHost: false
        )
        #expect(wakeSteps.count == 2)
        #expect(wakeSteps.allSatisfy { $0.ignoreCooldown })

        #expect(BLEPeerWakeRecoveryPolicy.retrySchedule(
            enableWorkaround: true,
            isSubscribedToHID: false,
            isExplicitConnect: false,
            isKnownHost: true,
            isWakeExitSuspend: false,
            hostDeviceType: .androidTablet,
            hasActiveOrStartingWindowsHost: true
        ).isEmpty)

        let explicitSteps = BLEPeerWakeRecoveryPolicy.retrySchedule(
            enableWorkaround: true,
            isSubscribedToHID: false,
            isExplicitConnect: true,
            isKnownHost: true,
            isWakeExitSuspend: false,
            hostDeviceType: .windows,
            hasActiveOrStartingWindowsHost: true
        )
        #expect(explicitSteps.count == 2)
        #expect(explicitSteps.allSatisfy { $0.ignoreCooldown })
    }

    @Test("BLEConnectionErrorFormatter localizes Peer removed pairing information with OS-specific guidance")
    func connectionErrorFormatterTranslatesPairingRemoved() {
        AppLocalization.withOverride(.zhHans) {
            let cbErr = NSError(
                domain: CBErrorDomain,
                code: CBError.Code.peerRemovedPairingInformation.rawValue,
                userInfo: [NSLocalizedDescriptionKey: "Peer removed pairing information"]
            )
            let macAssessment = BLEConnectionErrorFormatter.assess(error: cbErr, hostDeviceType: .macOS)
            #expect(macAssessment.isPairingRemoved)
            #expect(macAssessment.userMessage.contains("关闭再打开蓝牙"))
            #expect(macAssessment.userMessage.contains("忽略此设备"))

            let androidAssessment = BLEConnectionErrorFormatter.assess(error: cbErr, hostDeviceType: .androidTablet)
            #expect(androidAssessment.isPairingRemoved)
            #expect(androidAssessment.userMessage.contains("忽略此设备"))
        }
    }

    @Test("Turning Bluetooth off or resetting clears connected hosts, service readiness, local inputs, and flags GATT reinstall")
    @MainActor
    func bluetoothPowerOffClearsConnectedHostsAndRequiresServiceReinstall() throws {
        let suiteName = "BLEHIDOpenCoreTests.BTPowerOff.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let controller = HIDDeviceController(
            configuration: HIDDeviceConfiguration(deviceName: "TestBTPowerOff"),
            defaults: defaults
        )
        let peripheral = controller.peripheral
        let pixelID = UUID()
        peripheral.rememberHost(pixelID, name: "Pixel 7")

        // Simulate an active HID-subscribed session with held inputs.
        peripheral.applyTestConnectedSession(
            hosts: [
                ConnectedHost(
                    id: pixelID,
                    subscribedCharacteristics: [HIDUUID.report.uuidString],
                    subscribedInputReportIDs: [HIDReportID.keyboard.rawValue, HIDReportID.mouse.rawValue],
                    isPaused: false
                )
            ],
            serviceReady: true,
            advertising: true,
            discoverable: true,
            shouldAdvertise: true,
            ledState: .capsLock
        )
        peripheral.focusHost(pixelID)
        controller.monitor.applyTestPeerState(
            connected: [pixelID],
            nearby: [NearbyBLEDevice(id: pixelID, name: "Pixel 7", rssi: -52, isConnectable: true, isConnected: true)],
            scanning: true
        )
        controller.setMouseButton(.left, pressed: true)
        controller.setHeldModifier(.leftGUI, pressed: true)

        #expect(controller.hasActiveHost)
        #expect(controller.unifiedHosts.first?.state == .active)

        // Powering iOS Bluetooth OFF must immediately drop stale connected hosts and GATT readiness
        // (CoreBluetooth does not fire didUnsubscribeFrom and wipes published services).
        peripheral.handleBluetoothStateUpdate(.poweredOff)
        controller.monitor.handleCentralStateUpdate(.poweredOff)

        #expect(peripheral.bluetoothState == .poweredOff)
        #expect(peripheral.connectedHosts.isEmpty)
        #expect(!peripheral.isServiceReady)
        #expect(!peripheral.isAdvertising)
        #expect(!peripheral.isDiscoverableForNewHost)
        #expect(peripheral.hostLEDState.isEmpty)
        #expect(peripheral.isPendingServiceReinstallAfterRadioReset)
        #expect(!controller.hasActiveHost)
        #expect(controller.pressedMouseButtons.isEmpty)
        #expect(controller.heldModifiers.isEmpty)
        #expect(controller.monitor.connectedPeerIDs.isEmpty)
        #expect(controller.monitor.connectingPeerIDs.isEmpty)
        #expect(controller.monitor.nearbyDevices.isEmpty)
        #expect(!controller.monitor.isScanning)
        #expect(controller.unifiedHosts.first?.id == pixelID)
        #expect(controller.unifiedHosts.first?.state == .offlineFocused)

        // Same invariant holds for .resetting (CoreBluetooth daemon crash/restart).
        peripheral.applyTestConnectedSession(
            hosts: [
                ConnectedHost(
                    id: pixelID,
                    subscribedCharacteristics: [HIDUUID.report.uuidString],
                    subscribedInputReportIDs: [HIDReportID.mouse.rawValue],
                    isPaused: false
                )
            ],
            serviceReady: true,
            advertising: true
        )
        peripheral.handleBluetoothStateUpdate(.resetting)
        #expect(peripheral.connectedHosts.isEmpty)
        #expect(!peripheral.isServiceReady)
        #expect(peripheral.isPendingServiceReinstallAfterRadioReset)
    }
}
