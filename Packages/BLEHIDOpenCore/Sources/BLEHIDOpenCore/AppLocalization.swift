import Foundation

/// User-selectable app display language shared across `BT 外设` (Open Edition) iOS App and `BLEHIDOpenCore`.
public enum AppLanguage: String, CaseIterable, Identifiable, Codable, Sendable {
    /// Follow the operating system's preferred language (`zh*` -> Simplified Chinese, all other locales -> English).
    case system = "system"
    case zhHans = "zh-Hans"
    case english = "en"

    public var id: String { rawValue }

    /// Native human-readable label displayed in language pickers.
    public var nativeDisplayName: String {
        switch self {
        case .system:
            return AppLocalization.isEnglish ? "Follow System" : "跟随系统"
        case .zhHans:
            return "简体中文"
        case .english:
            return "English"
        }
    }
}

/// Thread-safe, zero-dependency runtime localization coordinator for `BLEHIDOpenCore` and the Open iOS app.
public enum AppLocalization {
    public static let defaultsKey = "settings.appLanguage"
    public static let languageDidChangeNotification = Notification.Name("io.github.weivea.bluetooth-devices-open.languageDidChange")

    private final class StateBox: @unchecked Sendable {
        let lock = NSLock()
        var cachedBundles: [String: Bundle] = [:]
    }

    private static let state = StateBox()
    @TaskLocal private static var taskOverride: AppLanguage?

    /// Pure deterministic resolution: maps `.system` against ordered system language identifiers.
    public static func resolveEffectiveLanguage(
        preference: AppLanguage,
        systemLanguages: [String] = Locale.preferredLanguages
    ) -> AppLanguage {
        switch preference {
        case .zhHans:
            return .zhHans
        case .english:
            return .english
        case .system:
            let primary = (systemLanguages.first ?? "en").lowercased()
            return primary.hasPrefix("zh") ? .zhHans : .english
        }
    }

    public static var preferredLanguage: AppLanguage {
        get {
            if let overrideValue = taskOverride {
                return overrideValue
            }
            if let raw = UserDefaults.standard.string(forKey: defaultsKey),
               let parsed = AppLanguage(rawValue: raw) {
                return parsed
            }
            return .system
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: defaultsKey)
            NotificationCenter.default.post(name: languageDidChangeNotification, object: newValue)
        }
    }

    public static var effectiveLanguage: AppLanguage {
        resolveEffectiveLanguage(preference: preferredLanguage)
    }

    public static var effectiveLanguageCode: String {
        effectiveLanguage.rawValue
    }

    public static var effectiveLocale: Locale {
        Locale(identifier: effectiveLanguageCode)
    }

    public static var isEnglish: Bool {
        effectiveLanguage == .english
    }

    public static func string(forKey key: String, in targetBundle: Bundle) -> String {
        let code = effectiveLanguageCode
        guard let langBundle = localizedBundle(for: code, in: targetBundle) else {
            return key
        }
        return langBundle.localizedString(forKey: key, value: key, table: nil)
    }

    public static func format(_ key: String, in targetBundle: Bundle, _ args: [CVarArg]) -> String {
        let template = string(forKey: key, in: targetBundle)
        guard !args.isEmpty else { return template }
        return String(format: template, locale: effectiveLocale, arguments: args)
    }

    public static func withOverride<T>(_ language: AppLanguage, body: () throws -> T) rethrows -> T {
        try $taskOverride.withValue(language, operation: body)
    }

    private static func localizedBundle(for code: String, in baseBundle: Bundle) -> Bundle? {
        let cacheKey = "\(baseBundle.bundlePath)::\(code)"
        state.lock.lock()
        if let cached = state.cachedBundles[cacheKey] {
            state.lock.unlock()
            return cached
        }
        state.lock.unlock()

        let candidates = code == "zh-Hans" ? ["zh-Hans", "zh_CN", "zh"] : [code, "Base"]
        for candidate in candidates {
            if let path = baseBundle.path(forResource: candidate, ofType: "lproj"),
               let bundle = Bundle(path: path) {
                state.lock.lock()
                state.cachedBundles[cacheKey] = bundle
                state.lock.unlock()
                return bundle
            }
        }
        return nil
    }
}

enum CoreL10n {
    static func tr(_ key: String) -> String {
        AppLocalization.string(forKey: key, in: .module)
    }

    static func tr(_ key: String, _ args: CVarArg...) -> String {
        AppLocalization.format(key, in: .module, args)
    }
}
