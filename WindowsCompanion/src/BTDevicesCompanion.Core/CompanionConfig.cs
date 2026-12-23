using System.Text.Json;

namespace BTDevicesCompanion.Core;

public sealed class CompanionConfig
{
    public bool AutoReconnectEnabled { get; set; } = true;
    public List<string> DisabledDeviceAddresses { get; set; } = [];
    public List<string> PinnedDeviceAddresses { get; set; } = [];
    public bool UseActiveScanning { get; set; }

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
