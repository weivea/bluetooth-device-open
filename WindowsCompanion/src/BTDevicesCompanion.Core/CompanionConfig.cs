using System.Text.Json;

namespace BTDevicesCompanion.Core;

public sealed record CompanionConfigLoadResult(
    CompanionConfig Config,
    bool RecoveredFromCorruption,
    string? BackupPath = null,
    string? WarningMessage = null);

public sealed class CompanionConfig
{
    public bool AutoReconnectEnabled { get; set; } = true;
    public List<string> DisabledDeviceAddresses { get; set; } = [];
    public List<string> PinnedDeviceAddresses { get; set; } = [];
    public bool UseActiveScanning { get; set; }
    public bool OnboardingCompleted { get; set; }
    public string Language { get; set; } = "system";

    public static string DefaultDirectory => Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "BTDevicesCompanion");
    public static string DefaultPath => Path.Combine(DefaultDirectory, "config.json");

    public static CompanionConfig Load(string? path = null)
    {
        path ??= DefaultPath;
        if (!File.Exists(path)) return new CompanionConfig();
        var config = JsonSerializer.Deserialize<CompanionConfig>(File.ReadAllText(path))
            ?? throw new InvalidDataException("Config contains JSON null.");
        if (config.DisabledDeviceAddresses is null || config.PinnedDeviceAddresses is null)
            throw new InvalidDataException("Address lists must not be null.");
        return config;
    }

    public static CompanionConfigLoadResult LoadSafe(string? path = null, Action<string>? log = null)
    {
        path ??= DefaultPath;
        if (!File.Exists(path))
            return new CompanionConfigLoadResult(new CompanionConfig(), RecoveredFromCorruption: false);

        try
        {
            return new CompanionConfigLoadResult(Load(path), RecoveredFromCorruption: false);
        }
        catch (Exception ex) when (ex is JsonException or InvalidDataException or IOException or UnauthorizedAccessException)
        {
            string? backupPath = null;
            try
            {
                string fullPath = Path.GetFullPath(path);
                backupPath = $"{fullPath}.corrupt.{DateTimeOffset.Now:yyyyMMdd-HHmmss}";
                File.Move(fullPath, backupPath, overwrite: true);
            }
            catch (Exception backupEx)
            {
                log?.Invoke($"Failed to back up corrupted config '{path}': {backupEx.Message}");
                backupPath = null;
            }

            log?.Invoke($"Config '{path}' was corrupted and reset to defaults (backup='{backupPath ?? "none"}'): {ex.Message}");
            var defaults = new CompanionConfig();
            try
            {
                defaults.Save(path);
            }
            catch (Exception saveEx)
            {
                log?.Invoke($"Failed to persist recovered default config '{path}': {saveEx.Message}");
            }

            string warning = backupPath is not null
                ? L.T(
                    $"检测到配置文件损坏，已将原文件备份至 {Path.GetFileName(backupPath)} 并恢复默认设置。",
                    $"Corrupted config detected. Backed up to {Path.GetFileName(backupPath)} and restored defaults.")
                : L.T(
                    "检测到配置文件损坏，已自动恢复默认设置。",
                    "Corrupted config detected. Default settings have been restored.");
            return new CompanionConfigLoadResult(defaults, RecoveredFromCorruption: true, backupPath, warning);
        }
    }

    public void Save(string? path = null)
    {
        path ??= DefaultPath;
        string fullPath = Path.GetFullPath(path);
        Directory.CreateDirectory(Path.GetDirectoryName(fullPath)!);
        string temporary = fullPath + ".tmp";
        File.WriteAllText(temporary, JsonSerializer.Serialize(this, new JsonSerializerOptions { WriteIndented = true }));
        File.Move(temporary, fullPath, true);
    }
}
