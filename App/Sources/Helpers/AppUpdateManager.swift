import BLEHIDOpenCore
import Foundation
import SwiftUI
import UIKit

/// UI-facing state of the App Store Lookup version update check.
enum AppUpdateCheckPhase: Equatable {
    case idle
    case checking
    case updateAvailable(AppStoreReleaseInfo)
    case upToDate(String)
    case notListedYet(String)
    case incompatibleOS(AppStoreReleaseInfo, currentOS: String)
    case failed(String)
}

/// Non-blocking, App Store Review-compliant version update manager powered by Apple's iTunes Lookup API.
///
/// Key guarantees:
/// - Queries `https://itunes.apple.com/lookup?bundleId=...` only (zero extra iOS permissions; pure foreground BLE edition).
/// - Strictly checks `remoteSemVer > localSemVer` and `currentOS >= minimumOsVersion`.
/// - Automatic check is deferred 2s after launch and throttled to once per 24 hours.
/// - Respects user's "暂不提示此版本" dismissal until a newer version is released or user taps "检查更新".
@MainActor
final class AppUpdateManager: ObservableObject {
    private enum StorageKey {
        static let lastCheckedAt = "appUpdate.lastCheckedAt"
        static let ignoredVersion = "appUpdate.ignoredVersion"
    }

    @Published private(set) var phase: AppUpdateCheckPhase = .idle
    @Published private(set) var availableUpdate: AppStoreReleaseInfo?
    @Published private(set) var ignoredVersion: String?
    @Published private(set) var lastCheckedAt: Date?

    private let defaults: UserDefaults
    private let session: URLSession
    private var activeTask: Task<Void, Never>?
    private var hasScheduledDeferredCheck = false
    private let isPreviewOverride: Bool

    init(defaults: UserDefaults = .standard, session: URLSession = .shared) {
        self.defaults = defaults
        self.session = session

        let savedTimestamp = defaults.double(forKey: StorageKey.lastCheckedAt)
        if savedTimestamp > 0 {
            self.lastCheckedAt = Date(timeIntervalSince1970: savedTimestamp)
        }
        self.ignoredVersion = defaults.string(forKey: StorageKey.ignoredVersion)

        var previewActive = false
        #if DEBUG
        if let idx = ProcessInfo.processInfo.arguments.firstIndex(of: "-previewUpdateVersion"),
           idx + 1 < ProcessInfo.processInfo.arguments.count {
            let previewVersion = ProcessInfo.processInfo.arguments[idx + 1]
            if let previewURL = URL(string: "https://apps.apple.com/app/id0000000000") {
                let info = AppStoreReleaseInfo(
                    version: previewVersion,
                    releaseNotes: AppL10n.tr("1. 新增 App Store 版本更新检测与更新日志展示\n2. 全面适配深色/浅色系统外观与跨系统面板分组\n3. 优化纯蓝牙 BLE HID 跨平台重连稳定性"),
                    storeURL: previewURL,
                    minimumOsVersion: "17.0",
                    trackName: AppL10n.tr("BT 外设")
                )
                self.availableUpdate = info
                self.phase = .updateAvailable(info)
                previewActive = true
            }
        }
        #endif
        self.isPreviewOverride = previewActive
    }

    var bundleIdentifier: String {
        Bundle.main.bundleIdentifier ?? "io.github.weivea.bluetooth-devices-open"
    }

    var currentVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? "1.0.0"
    }

    var currentBuild: String {
        (Bundle.main.infoDictionary?["CFBundleVersion"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? "1"
    }

    var currentOSVersion: String {
        UIDevice.current.systemVersion
    }

    var hasUnignoredUpdate: Bool {
        guard let availableUpdate else { return false }
        return ignoredVersion != availableUpdate.version
    }

    /// Triggers a silent, 24-hour-throttled automatic update check after a brief grace delay
    /// so BLE advertising gets full startup priority.
    func checkAutomaticallyIfNeeded() {
        guard !isPreviewOverride else { return }
        guard activeTask == nil else { return }
        guard AppStoreLookupEvaluator.shouldRunAutomaticCheck(lastCheckedAt: lastCheckedAt) else { return }
        guard !hasScheduledDeferredCheck else { return }
        hasScheduledDeferredCheck = true

        activeTask = Task { [weak self] in
            defer {
                self?.hasScheduledDeferredCheck = false
                self?.activeTask = nil
            }
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard let self, !Task.isCancelled else { return }
            await self.performLookup(userInitiated: false)
        }
    }

    /// User-initiated manual update check from Settings ("检查更新").
    /// Bypasses the 24-hour throttle and clears any ignored-version suppression so feedback is immediate.
    func checkNow() {
        activeTask?.cancel()
        hasScheduledDeferredCheck = false
        clearIgnoredVersion()

        activeTask = Task { [weak self] in
            defer { self?.activeTask = nil }
            guard let self else { return }
            await self.performLookup(userInitiated: true)
        }
    }

    func ignoreCurrentAvailableUpdate() {
        guard let version = availableUpdate?.version else { return }
        ignoredVersion = version
        defaults.set(version, forKey: StorageKey.ignoredVersion)
    }

    private func clearIgnoredVersion() {
        ignoredVersion = nil
        defaults.removeObject(forKey: StorageKey.ignoredVersion)
    }

    private func performLookup(userInitiated: Bool) async {
        if userInitiated {
            phase = .checking
        }

        let bundleId = bundleIdentifier
        let localVersion = currentVersion
        let osVersion = currentOSVersion
        let regionCode = Locale.current.region?.identifier
        let urls = AppStoreLookupURLBuilder.candidateURLs(bundleId: bundleId, countryCode: regionCode)
        guard !urls.isEmpty else {
            if userInitiated {
                phase = .failed(AppL10n.tr("无法读取应用 Bundle ID"))
            }
            return
        }

        var lastNetworkError: Error?
        var finalEvaluation: AppUpdateEvaluation?

        for url in urls {
            guard !Task.isCancelled else { return }
            var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
            request.setValue("application/json", forHTTPHeaderField: "Accept")

            do {
                let (data, response) = try await session.data(for: request)
                if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                    lastNetworkError = URLError(.badServerResponse)
                    continue
                }

                let evaluation = try AppStoreLookupEvaluator.evaluate(
                    responseData: data,
                    expectedBundleId: bundleId,
                    currentVersion: localVersion,
                    currentOSVersion: osVersion,
                    ignoredVersion: userInitiated ? nil : ignoredVersion
                )

                // If country-scoped lookup returned empty, fall through to global storefront URL.
                if case .notListedYet = evaluation, url != urls.last {
                    finalEvaluation = evaluation
                    continue
                }
                finalEvaluation = evaluation
                break
            } catch is CancellationError {
                return
            } catch {
                lastNetworkError = error
                continue
            }
        }

        guard !Task.isCancelled else { return }

        if let evaluation = finalEvaluation {
            let now = Date()
            lastCheckedAt = now
            defaults.set(now.timeIntervalSince1970, forKey: StorageKey.lastCheckedAt)
            apply(evaluation: evaluation, userInitiated: userInitiated)
        } else if userInitiated {
            let detail = Self.friendlyErrorMessage(for: lastNetworkError)
            phase = .failed(detail)
        }
    }

    private func apply(evaluation: AppUpdateEvaluation, userInitiated: Bool) {
        switch evaluation {
        case .updateAvailable(let info, let isIgnored):
            availableUpdate = info
            if userInitiated || !isIgnored {
                phase = .updateAvailable(info)
            } else {
                phase = .idle
            }
        case .upToDate(let current, _):
            availableUpdate = nil
            phase = userInitiated ? .upToDate(current) : .idle
        case .notListedYet(let current):
            availableUpdate = nil
            phase = userInitiated ? .notListedYet(current) : .idle
        case .incompatibleOS(let info, let currentOS):
            availableUpdate = nil
            phase = userInitiated ? .incompatibleOS(info, currentOS: currentOS) : .idle
        }
    }

    private static func friendlyErrorMessage(for error: Error?) -> String {
        if let urlError = error as? URLError {
            switch urlError.code {
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed:
                return AppL10n.tr("当前无网络连接，请联网后重试")
            case .timedOut:
                return AppL10n.tr("连接 App Store 超时，请稍后重试")
            default:
                break
            }
        }
        return AppL10n.tr("暂时无法连接 App Store，请稍后重试")
    }
}
