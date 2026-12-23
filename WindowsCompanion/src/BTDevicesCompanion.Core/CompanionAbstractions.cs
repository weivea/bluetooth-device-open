namespace BTDevicesCompanion.Core;

public interface IPnpDeviceInspector
{
    Task<IReadOnlyList<PairedDevice>> InspectAsync(CancellationToken cancellationToken = default);
}

public interface IBleWatcherController : IDisposable
{
    event Action<string>? HidAdvertisement;
    event Action<string>? StoppedWithError;

    bool IsRunning { get; }
    string StatusDescription { get; }

    Task StartAsync(CancellationToken cancellationToken = default);
    Task PauseAsync(TimeSpan settleDelay, CancellationToken cancellationToken = default);
    void Stop();
}

public interface IReverseBeaconController : IDisposable
{
    event Action<string>? TriggerReceived;

    bool IsAdvertising { get; }

    Task<bool> StartAdvertisingAsync(CancellationToken cancellationToken = default);
    Task StopAdvertisingAsync(string reason, CancellationToken cancellationToken = default);
}

public enum RevivalWorkerOutcome
{
    Succeeded,
    Failed,
    TimedOut,
    Cancelled
}

public sealed record RevivalWorkerResult(RevivalWorkerOutcome Outcome, int? ExitCode = null, string? Detail = null);

public interface IRevivalWorkerRunner : IDisposable
{
    Task<RevivalWorkerResult> RunAsync(string deviceId, TimeSpan timeout, CancellationToken cancellationToken = default);
}

public enum BluetoothRadioAvailability
{
    Unknown,
    Available,
    RadioOff,
    NoAdapter,
    UnsupportedLowEnergy
}

public sealed record BluetoothAdapterStatus(
    BluetoothRadioAvailability Availability,
    string? AdapterName,
    string? BluetoothAddress,
    bool IsLowEnergySupported,
    bool IsPeripheralRoleSupported,
    string? Detail = null)
{
    public static BluetoothAdapterStatus Unknown { get; } =
        new(BluetoothRadioAvailability.Unknown, null, null, false, false);

    public bool IsBluetoothReady => Availability == BluetoothRadioAvailability.Available;
}

public interface IBluetoothAdapterInspector : IDisposable
{
    event Action? RadioStateChanged;

    Task<BluetoothAdapterStatus> InspectAsync(CancellationToken cancellationToken = default);
}

public sealed record DeviceRevivalHealth(
    int ConsecutiveTimeouts,
    int ConsecutiveFailures,
    DateTimeOffset? LastFailureAt,
    string? LastFailureReason,
    bool NeedsRepairAttention);

public enum ManualReconnectOutcome
{
    Triggered,
    AlreadyOnline,
    UnhealthyNeedsNodeRestart,
    NoEligibleDevice,
    BluetoothUnavailable,
    AlreadyInProgress
}

public sealed record ManualReconnectResult(
    ManualReconnectOutcome Outcome,
    int TargetCount = 0,
    string? DeviceDisplayName = null);

public sealed record CompanionSnapshot(
    bool AutoReconnectEnabled,
    bool IsReviving,
    bool IsBeaconAdvertising,
    int OnlineDeviceCount,
    IReadOnlyList<PairedDevice> Devices,
    BluetoothAdapterStatus? AdapterStatus = null,
    IReadOnlyDictionary<string, DeviceRevivalHealth>? DeviceHealth = null);
