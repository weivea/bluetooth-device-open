using System.Globalization;

namespace BTDevicesCompanion.Core;

public enum AppLanguageMode
{
    System,
    ZhHans,
    En
}

/// <summary>
/// Thread-safe runtime localization coordinator for BT 外设助手 (Open Edition Windows Helper).
/// Defaults to following Windows UI culture (<c>zh*</c> -> Simplified Chinese, all others -> English)
/// and supports instant live switching without restarting the app.
/// </summary>
public static class AppLocalization
{
    private static readonly AsyncLocal<AppLanguageMode?> AsyncOverride = new();
    private static volatile int currentPreference = (int)AppLanguageMode.System;

    public static event Action? LanguageChanged;

    public static AppLanguageMode CurrentPreference =>
        AsyncOverride.Value ?? (AppLanguageMode)currentPreference;

    public static string CurrentPreferenceCode => ToConfigCode(CurrentPreference);

    public static AppLanguageMode EffectiveLanguage =>
        ResolveEffectiveLanguage(CurrentPreference, CultureInfo.CurrentUICulture.Name);

    public static bool IsEnglish => EffectiveLanguage == AppLanguageMode.En;

    public static AppLanguageMode ParsePreference(string? raw)
    {
        if (string.IsNullOrWhiteSpace(raw))
            return AppLanguageMode.System;

        string normalized = raw.Trim().ToLowerInvariant();
        return normalized switch
        {
            "zh-hans" or "zh-cn" or "zh" => AppLanguageMode.ZhHans,
            "en" or "en-us" or "en-gb" => AppLanguageMode.En,
            _ => AppLanguageMode.System
        };
    }

    public static string ToConfigCode(AppLanguageMode mode) => mode switch
    {
        AppLanguageMode.ZhHans => "zh-Hans",
        AppLanguageMode.En => "en",
        _ => "system"
    };

    public static AppLanguageMode ResolveEffectiveLanguage(AppLanguageMode preference, string? systemCultureName)
    {
        if (preference == AppLanguageMode.ZhHans) return AppLanguageMode.ZhHans;
        if (preference == AppLanguageMode.En) return AppLanguageMode.En;

        string culture = (systemCultureName ?? "en-US").Trim().ToLowerInvariant();
        return culture.StartsWith("zh", StringComparison.Ordinal)
            ? AppLanguageMode.ZhHans
            : AppLanguageMode.En;
    }

    public static void SetPreference(string? raw) => SetPreference(ParsePreference(raw));

    public static void SetPreference(AppLanguageMode mode)
    {
        int next = (int)mode;
        int prev = Interlocked.Exchange(ref currentPreference, next);
        if (prev != next)
            LanguageChanged?.Invoke();
    }

    /// <summary>
    /// Scoped async-local override for deterministic parallel unit tests across locales.
    /// </summary>
    public static IDisposable UseOverride(AppLanguageMode mode)
    {
        var previous = AsyncOverride.Value;
        AsyncOverride.Value = mode;
        return new OverrideScope(previous);
    }

    private sealed class OverrideScope(AppLanguageMode? previous) : IDisposable
    {
        public void Dispose() => AsyncOverride.Value = previous;
    }
}

public static class L
{
    public static string T(string zh, string en) => AppLocalization.IsEnglish ? en : zh;
}
