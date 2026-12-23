namespace BTDevicesCompanion.Core;

public sealed record DeviceNode(string InstanceId, bool IsPresent, uint? ProblemCode);

public sealed record PairedDevice(string Address, string DeviceId, string DisplayName, IReadOnlyList<DeviceNode> Nodes);

public enum DeviceStatus { Unknown, Online, NeedsRevival, Unhealthy }

public static class DeviceFingerprintMatcher
{
    public const string HidService = "00001812-0000-1000-8000-00805F9B34FB";
    public const string MarkerService = "7E57C0DE-1812-4A4B-9C5D-B7D3E1000001";
    public const string BeaconService = "7E57C0DE-1812-4A4B-9C5D-B7D3E1000099";
    public const string BeaconTriggerCharacteristic = "7E57C0DE-1812-4A4B-9C5D-B7D3E100009A";
    private static readonly string[] AppleServices =
    [
        "7905F431-B5CE-4E99-A40F-4B1E122D00D0",
        "89D3502B-0F36-433A-8EF4-C502AD55F8DC",
        "D0611E78-BBB4-4591-A5F8-487910AE4366",
        "9FA480E0-4967-4542-9390-D343DC5D04AE"
    ];

    public static string NormalizeAddress(string address) =>
        address.Replace(":", "", StringComparison.Ordinal).Replace("-", "", StringComparison.Ordinal).ToUpperInvariant();

    public static string? TryExtractRemoteAddressFromDeviceId(string? deviceId)
    {
        if (string.IsNullOrWhiteSpace(deviceId)) return null;
        string trimmed = deviceId.Trim();
        string full = NormalizeAddress(trimmed);
        if (IsValidHexAddress(full)) return full;
        int dash = trimmed.LastIndexOf('-');
        if (dash >= 0 && dash + 1 < trimmed.Length)
        {
            string suffix = NormalizeAddress(trimmed[(dash + 1)..]);
            if (IsValidHexAddress(suffix)) return suffix;
        }
        return null;
    }

    private static bool IsValidHexAddress(string value) =>
        value.Length == 12 && value.All(char.IsAsciiHexDigit);

    private static bool IsNode(DeviceNode node, string prefix, string uuid) =>
        node.InstanceId.StartsWith($"{prefix}\\{{{uuid}}}_", StringComparison.OrdinalIgnoreCase);

    public static bool IsHealthy(DeviceNode node) => node.IsPresent && node.ProblemCode == 0;
    public static bool HasProblem(DeviceNode node) => node.IsPresent && node.ProblemCode is not null and not 0;
    public static bool HasHidService(PairedDevice device) => device.Nodes.Any(n => IsNode(n, "BTHLEDEVICE", HidService));
    public static bool HasHidCollection(PairedDevice device) => device.Nodes.Any(n => IsNode(n, "HID", HidService));
    public static IReadOnlyList<DeviceNode> GetUnhealthyHidServices(PairedDevice device) =>
        device.Nodes.Where(n => IsNode(n, "BTHLEDEVICE", HidService) && HasProblem(n)).ToArray();
    public static bool HasTrustedFingerprint(PairedDevice device) =>
        device.Nodes.Any(n => IsNode(n, "BTHLEDEVICE", MarkerService) ||
                              AppleServices.Any(uuid => IsNode(n, "BTHLEDEVICE", uuid)));

    public static DeviceStatus GetStatus(PairedDevice device)
    {
        var services = device.Nodes.Where(n => IsNode(n, "BTHLEDEVICE", HidService)).ToArray();
        var collections = device.Nodes.Where(n => IsNode(n, "HID", HidService)).ToArray();
        if (services.Any(IsHealthy) && collections.Any(IsHealthy))
            return DeviceStatus.Online;
        if (services.Length == 0 && collections.Length == 0)
            return DeviceStatus.Unknown;
        if (services.Any(HasProblem))
            return DeviceStatus.Unhealthy;
        return services.Any(n => n.IsPresent) && collections.Any(n => n.IsPresent)
            ? DeviceStatus.Unhealthy
            : DeviceStatus.NeedsRevival;
    }

    public static bool IsRevivalEnabled(PairedDevice device, CompanionConfig config)
    {
        string address = NormalizeAddress(device.Address);
        return !config.DisabledDeviceAddresses.Any(a => NormalizeAddress(a) == address) &&
               (HasTrustedFingerprint(device) || config.PinnedDeviceAddresses.Any(a => NormalizeAddress(a) == address));
    }

    public static bool CanRevive(PairedDevice device, CompanionConfig config) =>
        IsRevivalEnabled(device, config) && GetStatus(device) is DeviceStatus.NeedsRevival or DeviceStatus.Unknown;

    public static bool ShouldAdvertiseReverseBeacon(IReadOnlyList<PairedDevice> devices, CompanionConfig config) =>
        config.AutoReconnectEnabled && devices.Any(d => CanRevive(d, config));

    public static IReadOnlyList<PairedDevice> SelectRevivalTargets(
        IReadOnlyList<PairedDevice> devices, string? advertisedAddress, CompanionConfig config)
    {
        if (advertisedAddress is not null)
        {
            string address = NormalizeAddress(advertisedAddress);
            var exact = devices.FirstOrDefault(d => NormalizeAddress(d.Address) == address && CanRevive(d, config));
            if (exact is not null) return [exact];
        }

        return devices.Where(d => CanRevive(d, config)).ToArray();
    }

    public static IReadOnlyList<PairedDevice> SelectReverseBeaconTargets(
        IReadOnlyList<PairedDevice> devices, string? sessionDeviceId, CompanionConfig config)
    {
        if (!string.IsNullOrWhiteSpace(sessionDeviceId))
        {
            var exactId = devices.FirstOrDefault(d =>
                string.Equals(d.DeviceId, sessionDeviceId, StringComparison.OrdinalIgnoreCase) && CanRevive(d, config));
            if (exactId is not null) return [exactId];

            string? extractedAddress = TryExtractRemoteAddressFromDeviceId(sessionDeviceId);
            if (extractedAddress is not null)
                return SelectRevivalTargets(devices, extractedAddress, config);
        }

        return devices.Where(d => CanRevive(d, config)).ToArray();
    }
}
