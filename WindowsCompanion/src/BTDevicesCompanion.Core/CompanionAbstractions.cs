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

public sealed record CompanionSnapshot(
    bool AutoReconnectEnabled,
    bool IsReviving,
    bool IsBeaconAdvertising,
    int OnlineDeviceCount,
    IReadOnlyList<PairedDevice> Devices);
