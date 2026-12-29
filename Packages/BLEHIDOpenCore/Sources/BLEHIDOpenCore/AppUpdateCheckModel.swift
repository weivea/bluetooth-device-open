import Foundation

/// Parsed App Store release metadata returned by Apple's iTunes Lookup API.
public struct AppStoreReleaseInfo: Equatable, Sendable, Identifiable {
    public var id: String { version }

    public let version: String
    public let releaseNotes: String?
    public let storeURL: URL
    public let minimumOsVersion: String?
    public let trackName: String?
    public let currentVersionReleaseDate: String?

    public init(
        version: String,
        releaseNotes: String? = nil,
        storeURL: URL,
        minimumOsVersion: String? = nil,
        trackName: String? = nil,
        currentVersionReleaseDate: String? = nil
    ) {
        self.version = version
        self.releaseNotes = releaseNotes
        self.storeURL = storeURL
        self.minimumOsVersion = minimumOsVersion
        self.trackName = trackName
        self.currentVersionReleaseDate = currentVersionReleaseDate
    }
}

/// Pure outcome of evaluating an App Store Lookup response against the local app & OS version.
public enum AppUpdateEvaluation: Equatable, Sendable {
    /// A strictly newer compatible version (`remote > local` and `currentOS >= minimumOsVersion`) is live on the App Store.
    case updateAvailable(AppStoreReleaseInfo, isIgnored: Bool)
    /// Local version is already equal to or newer than the live App Store version (covers App Review testing higher candidates).
    case upToDate(currentVersion: String, storeVersion: String?)
    /// App Store Lookup returned zero results (not yet published or unavailable in the queried storefront).
    case notListedYet(currentVersion: String)
    /// A newer version exists on the App Store, but requires a higher iOS/iPadOS version than this device runs.
    case incompatibleOS(AppStoreReleaseInfo, currentOSVersion: String)
}

/// Strict semantic version comparator tailored for iOS `CFBundleShortVersionString` & App Store versions.
public enum AppVersionComparator {
    /// Compares two semantic version strings numerically.
    ///
    /// - Strips leading `v`/`V` and `+build` metadata.
    /// - Zero-pads differing component counts (`"1.0"` == `"1.0.0"`, `"1.10.0"` > `"1.2.0"`).
    /// - Treats pre-release versions (`"1.2.0-beta.1"`) as strictly lower than the corresponding release (`"1.2.0"`).
    public static func compare(_ lhs: String, _ rhs: String) -> ComparisonResult {
        let a = parse(lhs)
        let b = parse(rhs)

        let maxCount = max(a.core.count, b.core.count)
        for index in 0..<maxCount {
            let av = index < a.core.count ? a.core[index] : 0
            let bv = index < b.core.count ? b.core[index] : 0
            if av != bv {
                return av < bv ? .orderedAscending : .orderedDescending
            }
        }

        switch (a.prerelease, b.prerelease) {
        case (nil, nil):
            return .orderedSame
        case (nil, _):
            return .orderedDescending
        case (_, nil):
            return .orderedAscending
        case (let ap?, let bp?):
            let aParts = ap.split(separator: ".").map(String.init)
            let bParts = bp.split(separator: ".").map(String.init)
            let count = max(aParts.count, bParts.count)
            for idx in 0..<count {
                if idx >= aParts.count { return .orderedAscending }
                if idx >= bParts.count { return .orderedDescending }
                let segA = aParts[idx]
                let segB = bParts[idx]
                if segA == segB { continue }
                if let intA = Int(segA), let intB = Int(segB) {
                    return intA < intB ? .orderedAscending : .orderedDescending
                }
                return segA < segB ? .orderedAscending : .orderedDescending
            }
            return .orderedSame
        }
    }

    /// Returns `true` strictly when `remote > local` (NEVER `!=`, preventing false prompts during App Store Review).
    public static func isRemoteNewer(remote: String, local: String) -> Bool {
        let trimmedRemote = remote.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedLocal = local.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedRemote.isEmpty, !trimmedLocal.isEmpty else { return false }
        return compare(trimmedRemote, trimmedLocal) == .orderedDescending
    }

    /// Returns `true` when `currentOS` meets or exceeds `minimumRequiredOS` (or when no minimum is declared).
    public static func isOSSupported(currentOS: String, minimumRequiredOS: String?) -> Bool {
        guard let minimumRequiredOS else { return true }
        let trimmedMin = minimumRequiredOS.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedMin.isEmpty else { return true }
        return compare(currentOS, trimmedMin) != .orderedAscending
    }

    private struct ParsedVersion {
        let core: [Int]
        let prerelease: String?
    }

    private static func parse(_ raw: String) -> ParsedVersion {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("v") || s.hasPrefix("V") {
            s.removeFirst()
        }
        if let plusIdx = s.firstIndex(of: "+") {
            s = String(s[..<plusIdx])
        }
        let prerelease: String?
        if let dashIdx = s.firstIndex(of: "-") {
            let tail = String(s[s.index(after: dashIdx)...]).trimmingCharacters(in: .whitespacesAndNewlines)
            prerelease = tail.isEmpty ? nil : tail
            s = String(s[..<dashIdx])
        } else {
            prerelease = nil
        }

        let core = s.split(separator: ".").map { segment -> Int in
            let digits = segment.prefix { $0.isNumber }
            return Int(digits) ?? 0
        }
        return ParsedVersion(core: core.isEmpty ? [0] : core, prerelease: prerelease)
    }
}

/// Builds ordered Apple iTunes Lookup API candidate URLs with storefront fallback.
public enum AppStoreLookupURLBuilder {
    public static func candidateURLs(bundleId: String, countryCode: String?) -> [URL] {
        let trimmedBundleId = bundleId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedBundleId.isEmpty else { return [] }

        var urls: [URL] = []
        if let normalizedCountry = normalizedCountryCode(countryCode),
           let scoped = makeLookupURL(bundleId: trimmedBundleId, countryCode: normalizedCountry) {
            urls.append(scoped)
        }
        if let global = makeLookupURL(bundleId: trimmedBundleId, countryCode: nil) {
            urls.append(global)
        }
        return urls
    }

    public static func normalizedCountryCode(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard cleaned.count == 2, cleaned.allSatisfy({ $0.isASCII && $0.isLetter }) else {
            return nil
        }
        return cleaned
    }

    private static func makeLookupURL(bundleId: String, countryCode: String?) -> URL? {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "itunes.apple.com"
        components.path = "/lookup"
        var items = [URLQueryItem(name: "bundleId", value: bundleId)]
        if let countryCode {
            items.append(URLQueryItem(name: "country", value: countryCode))
        }
        items.append(URLQueryItem(name: "entity", value: "software"))
        components.queryItems = items
        return components.url
    }
}

/// Pure decoder, URL validator, throttle policy, and update decision evaluator for App Store Lookup JSON.
public enum AppStoreLookupEvaluator {
    public static let defaultAutomaticCheckInterval: TimeInterval = 24 * 60 * 60

    public enum ParseError: Error, Equatable, Sendable {
        case invalidJSON
        case invalidStoreURL
    }

    private struct LookupEnvelope: Decodable {
        let resultCount: Int?
        let results: [LookupEntry]?
    }

    private struct LookupEntry: Decodable {
        let bundleId: String?
        let version: String?
        let releaseNotes: String?
        let trackViewUrl: String?
        let minimumOsVersion: String?
        let trackName: String?
        let currentVersionReleaseDate: String?
    }

    /// Evaluates whether an automatic background update check should run under the 24-hour throttle.
    public static func shouldRunAutomaticCheck(
        lastCheckedAt: Date?,
        now: Date = Date(),
        minimumInterval: TimeInterval = defaultAutomaticCheckInterval
    ) -> Bool {
        guard let lastCheckedAt else { return true }
        return now.timeIntervalSince(lastCheckedAt) >= max(0, minimumInterval)
    }

    /// Strictly accepts only Apple App Store links (`apps.apple.com`, `itunes.apple.com`, or `itms-apps://`).
    public static func isValidAppStoreURL(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased() else { return false }
        if scheme == "itms-apps" || scheme == "itms-appss" {
            return true
        }
        guard scheme == "https", let host = url.host?.lowercased() else {
            return false
        }
        return host == "apps.apple.com"
            || host == "itunes.apple.com"
            || host.hasSuffix(".apps.apple.com")
            || host.hasSuffix(".itunes.apple.com")
    }

    /// Parses raw iTunes Lookup response data and computes the exact update evaluation.
    public static func evaluate(
        responseData: Data,
        expectedBundleId: String,
        currentVersion: String,
        currentOSVersion: String,
        ignoredVersion: String? = nil
    ) throws -> AppUpdateEvaluation {
        let envelope: LookupEnvelope
        do {
            envelope = try JSONDecoder().decode(LookupEnvelope.self, from: responseData)
        } catch {
            throw ParseError.invalidJSON
        }

        let entries = envelope.results ?? []
        guard !entries.isEmpty else {
            return .notListedYet(currentVersion: currentVersion)
        }

        let normalizedExpected = expectedBundleId.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let matched = entries.first {
            $0.bundleId?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == normalizedExpected
        } ?? entries.first

        guard let entry = matched,
              let remoteVersion = entry.version?.trimmingCharacters(in: .whitespacesAndNewlines),
              !remoteVersion.isEmpty else {
            return .notListedYet(currentVersion: currentVersion)
        }

        guard AppVersionComparator.isRemoteNewer(remote: remoteVersion, local: currentVersion) else {
            return .upToDate(currentVersion: currentVersion, storeVersion: remoteVersion)
        }

        guard let rawURL = entry.trackViewUrl?.trimmingCharacters(in: .whitespacesAndNewlines),
              let storeURL = URL(string: rawURL),
              isValidAppStoreURL(storeURL) else {
            throw ParseError.invalidStoreURL
        }

        let cleanedNotes = entry.releaseNotes?.trimmingCharacters(in: .whitespacesAndNewlines)
        let info = AppStoreReleaseInfo(
            version: remoteVersion,
            releaseNotes: (cleanedNotes?.isEmpty == false) ? cleanedNotes : nil,
            storeURL: storeURL,
            minimumOsVersion: entry.minimumOsVersion?.trimmingCharacters(in: .whitespacesAndNewlines),
            trackName: entry.trackName?.trimmingCharacters(in: .whitespacesAndNewlines),
            currentVersionReleaseDate: entry.currentVersionReleaseDate
        )

        guard AppVersionComparator.isOSSupported(
            currentOS: currentOSVersion,
            minimumRequiredOS: info.minimumOsVersion
        ) else {
            return .incompatibleOS(info, currentOSVersion: currentOSVersion)
        }

        let normalizedIgnored = ignoredVersion?.trimmingCharacters(in: .whitespacesAndNewlines)
        let isIgnored = (normalizedIgnored != nil && normalizedIgnored == remoteVersion)
        return .updateAvailable(info, isIgnored: isIgnored)
    }
}
