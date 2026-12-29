import Foundation
import Testing
@testable import BLEHIDOpenCore

@Suite("Open Edition App Store Version Update Check")
struct AppUpdateCheckTests {
    @Test("SemVer comparator orders numeric segments, zero-padding, and prereleases strictly")
    func semVerComparison() {
        #expect(AppVersionComparator.isRemoteNewer(remote: "1.1.0", local: "1.0.9"))
        #expect(AppVersionComparator.isRemoteNewer(remote: "1.10.0", local: "1.2.0"))
        #expect(AppVersionComparator.isRemoteNewer(remote: "1.0.1", local: "1.0"))
        #expect(AppVersionComparator.isRemoteNewer(remote: "v2.0.0", local: "1.9.9"))
        #expect(AppVersionComparator.isRemoteNewer(remote: "1.2.0", local: "1.2.0-beta.1"))
        #expect(AppVersionComparator.isRemoteNewer(remote: "1.2.0-beta.2", local: "1.2.0-beta.1"))

        // Critical App Review invariant: NEVER report an update when remote <= local
        #expect(!AppVersionComparator.isRemoteNewer(remote: "1.0.0", local: "1.0"))
        #expect(!AppVersionComparator.isRemoteNewer(remote: "1.0.0", local: "1.0.0"))
        #expect(!AppVersionComparator.isRemoteNewer(remote: "1.0.0", local: "1.1.0"))
        #expect(!AppVersionComparator.isRemoteNewer(remote: "1.2.0-beta.1", local: "1.2.0"))
    }

    @Test("Lookup URL builder produces country-scoped URL first with global fallback")
    func lookupURLBuilder() {
        let cnURLs = AppStoreLookupURLBuilder.candidateURLs(
            bundleId: "io.github.weivea.bluetooth-devices-open",
            countryCode: "CN"
        )
        #expect(cnURLs.count == 2)
        #expect(cnURLs[0].absoluteString.contains("bundleId=io.github.weivea.bluetooth-devices-open"))
        #expect(cnURLs[0].absoluteString.contains("country=cn"))
        #expect(!cnURLs[1].absoluteString.contains("country="))

        let fallbackOnly = AppStoreLookupURLBuilder.candidateURLs(
            bundleId: "io.github.weivea.bluetooth-devices-open",
            countryCode: "invalid-region"
        )
        #expect(fallbackOnly.count == 1)
        #expect(!fallbackOnly[0].absoluteString.contains("country="))
    }

    @Test("Evaluator detects available update, honors ignored version, and validates Apple Store URL")
    func evaluatorAvailableAndIgnored() throws {
        let json = """
        {
          "resultCount": 1,
          "results": [
            {
              "bundleId": "io.github.weivea.bluetooth-devices-open",
              "version": "1.2.0",
              "releaseNotes": "1. 优化纯蓝牙子面板与深浅色适配\\n2. 提升跨平台重连稳定性",
              "trackViewUrl": "https://apps.apple.com/cn/app/bt-open/id987654321?uo=4",
              "minimumOsVersion": "17.0",
              "trackName": "BT 外设"
            }
          ]
        }
        """.data(using: .utf8)!

        let available = try AppStoreLookupEvaluator.evaluate(
            responseData: json,
            expectedBundleId: "io.github.weivea.bluetooth-devices-open",
            currentVersion: "1.0.0",
            currentOSVersion: "18.2",
            ignoredVersion: nil
        )
        guard case .updateAvailable(let info, let isIgnored) = available else {
            Issue.record("Expected updateAvailable, got \(available)")
            return
        }
        #expect(info.version == "1.2.0")
        #expect(info.releaseNotes?.contains("子面板") == true)
        #expect(!isIgnored)

        let ignored = try AppStoreLookupEvaluator.evaluate(
            responseData: json,
            expectedBundleId: "io.github.weivea.bluetooth-devices-open",
            currentVersion: "1.0.0",
            currentOSVersion: "18.2",
            ignoredVersion: "1.2.0"
        )
        guard case .updateAvailable(_, let ignoredFlag) = ignored else {
            Issue.record("Expected ignored updateAvailable")
            return
        }
        #expect(ignoredFlag)
    }

    @Test("Evaluator handles App Review candidate > store, notListedYet, incompatibleOS, and rejects non-Apple URLs")
    func evaluatorEdgeCases() throws {
        let reviewJSON = """
        {
          "resultCount": 1,
          "results": [
            {
              "bundleId": "io.github.weivea.bluetooth-devices-open",
              "version": "1.0.0",
              "trackViewUrl": "https://apps.apple.com/us/app/id987654321",
              "minimumOsVersion": "17.0"
            }
          ]
        }
        """.data(using: .utf8)!

        let reviewOutcome = try AppStoreLookupEvaluator.evaluate(
            responseData: reviewJSON,
            expectedBundleId: "io.github.weivea.bluetooth-devices-open",
            currentVersion: "1.1.0",
            currentOSVersion: "18.0"
        )
        #expect(reviewOutcome == .upToDate(currentVersion: "1.1.0", storeVersion: "1.0.0"))

        let emptyJSON = #"{"resultCount":0,"results":[]}"#.data(using: .utf8)!
        let notListed = try AppStoreLookupEvaluator.evaluate(
            responseData: emptyJSON,
            expectedBundleId: "io.github.weivea.bluetooth-devices-open",
            currentVersion: "1.0.0",
            currentOSVersion: "18.0"
        )
        #expect(notListed == .notListedYet(currentVersion: "1.0.0"))

        let higherOSJSON = """
        {
          "resultCount": 1,
          "results": [
            {
              "bundleId": "io.github.weivea.bluetooth-devices-open",
              "version": "2.0.0",
              "trackViewUrl": "https://apps.apple.com/app/id987654321",
              "minimumOsVersion": "19.0"
            }
          ]
        }
        """.data(using: .utf8)!

        let incompatible = try AppStoreLookupEvaluator.evaluate(
            responseData: higherOSJSON,
            expectedBundleId: "io.github.weivea.bluetooth-devices-open",
            currentVersion: "1.0.0",
            currentOSVersion: "17.6"
        )
        if case .incompatibleOS(let info, let os) = incompatible {
            #expect(info.version == "2.0.0")
            #expect(os == "17.6")
        } else {
            Issue.record("Expected incompatibleOS, got \(incompatible)")
        }

        let badURLJSON = """
        {
          "resultCount": 1,
          "results": [
            {
              "bundleId": "io.github.weivea.bluetooth-devices-open",
              "version": "2.0.0",
              "trackViewUrl": "https://evil.example.com/app.ipa"
            }
          ]
        }
        """.data(using: .utf8)!

        #expect(throws: AppStoreLookupEvaluator.ParseError.invalidStoreURL) {
            _ = try AppStoreLookupEvaluator.evaluate(
                responseData: badURLJSON,
                expectedBundleId: "io.github.weivea.bluetooth-devices-open",
                currentVersion: "1.0.0",
                currentOSVersion: "18.0"
            )
        }
    }

    @Test("Automatic check throttle respects 24-hour cooldown")
    func throttlePolicy() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(AppStoreLookupEvaluator.shouldRunAutomaticCheck(lastCheckedAt: nil, now: now))
        #expect(!AppStoreLookupEvaluator.shouldRunAutomaticCheck(lastCheckedAt: now.addingTimeInterval(-3600), now: now))
        #expect(AppStoreLookupEvaluator.shouldRunAutomaticCheck(lastCheckedAt: now.addingTimeInterval(-86_400), now: now))
    }
}
