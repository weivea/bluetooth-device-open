using System.Diagnostics;

namespace BTDevicesCompanion.Core;

public sealed record CompanionOrchestratorOptions
{
    public TimeSpan InspectionTimeout { get; init; } = TimeSpan.FromSeconds(3);
    public TimeSpan WorkerTimeout { get; init; } = TimeSpan.FromSeconds(18);
    public TimeSpan ForwardDelayWhenBeaconActive { get; init; } = TimeSpan.FromMilliseconds(1500);
    public TimeSpan ForwardWatcherSettleDelay { get; init; } = TimeSpan.FromMilliseconds(300);
    public TimeSpan ReverseWatcherSettleDelay { get; init; } = TimeSpan.FromMilliseconds(100);
    public TimeSpan PostRevivalPollTimeout { get; init; } = TimeSpan.FromSeconds(5);
    public TimeSpan PostRevivalPollInterval { get; init; } = TimeSpan.FromMilliseconds(500);
    public int ConsecutiveTimeoutsForRepairAttention { get; init; } = 2;
    public int ConsecutiveFailuresForRepairAttention { get; init; } = 3;
}

public sealed class CompanionOrchestrator : IDisposable
{
    private readonly CompanionConfig config;
    private readonly IPnpDeviceInspector inspector;
    private readonly IBleWatcherController watcher;
    private readonly IReverseBeaconController beacon;
    private readonly IRevivalWorkerRunner workerRunner;
    private readonly IBluetoothAdapterInspector? adapterInspector;
    private readonly RevivalCoordinatorPolicy policy;
    private readonly Action<string> log;
    private readonly Action<CompanionConfig> saveConfig;
    private readonly TimeProvider timeProvider;
    private readonly CompanionOrchestratorOptions options;

    private readonly object stateGate = new();
    private readonly SemaphoreSlim inspectionGate = new(1, 1);
    private readonly SemaphoreSlim revivalGate = new(1, 1);
    private readonly HashSet<string> pendingAdvertisements = new(StringComparer.OrdinalIgnoreCase);
    private readonly Dictionary<string, DeviceRevivalHealth> deviceHealth = new(StringComparer.OrdinalIgnoreCase);

    private IReadOnlyList<PairedDevice> devices = [];
    private BluetoothAdapterStatus adapterStatus = BluetoothAdapterStatus.Unknown;
    private RevivalTriggerKind? activeTrigger;
    private CancellationTokenSource? activeRevivalCts;
    private string? pendingReverseSessionDeviceId;
    private bool reverseHandoffPending;
    private int reverseDrainScheduled;
    private int radioRefreshScheduled;
    private int radioRefreshPending;
    private bool disposed;

    public event Action<CompanionSnapshot>? StateChanged;
    public event Action<string>? UserError;
    public event Action<PairedDevice, DeviceRevivalHealth>? DeviceRepairAttentionNeeded;

    public CompanionOrchestrator(
        CompanionConfig config,
        IPnpDeviceInspector inspector,
        IBleWatcherController watcher,
        IReverseBeaconController beacon,
        IRevivalWorkerRunner workerRunner,
        Action<string> log,
        Action<CompanionConfig>? saveConfig = null,
        RevivalCoordinatorPolicy? policy = null,
        TimeProvider? timeProvider = null,
        CompanionOrchestratorOptions? options = null,
        IBluetoothAdapterInspector? adapterInspector = null)
    {
        this.config = config;
        this.inspector = inspector;
        this.watcher = watcher;
        this.beacon = beacon;
        this.workerRunner = workerRunner;
        this.adapterInspector = adapterInspector;
        this.log = log;
        this.saveConfig = saveConfig ?? (c => c.Save());
        this.policy = policy ?? new RevivalCoordinatorPolicy();
        this.timeProvider = timeProvider ?? TimeProvider.System;
        this.options = options ?? new CompanionOrchestratorOptions();

        this.watcher.HidAdvertisement += OnHidAdvertisement;
        this.watcher.StoppedWithError += OnWatcherStoppedWithError;
        this.beacon.TriggerReceived += OnReverseBeaconTriggered;
        if (this.adapterInspector is not null)
            this.adapterInspector.RadioStateChanged += OnRadioStateChanged;
    }

    public CompanionConfig Config => config;

    public bool IsDeviceRevivalEnabled(PairedDevice device)
    {
        lock (stateGate)
            return DeviceFingerprintMatcher.IsRevivalEnabled(device, config);
    }

    public CompanionSnapshot GetSnapshot()
    {
        lock (stateGate)
        {
            int online = devices.Count(d =>
                DeviceFingerprintMatcher.GetStatus(d) == DeviceStatus.Online &&
                DeviceFingerprintMatcher.IsRevivalEnabled(d, config));
            var healthCopy = new Dictionary<string, DeviceRevivalHealth>(deviceHealth, StringComparer.OrdinalIgnoreCase);
            return new CompanionSnapshot(
                config.AutoReconnectEnabled,
                activeTrigger is not null,
                beacon.IsAdvertising,
                online,
                devices,
                adapterStatus,
                healthCopy);
        }
    }

    public async Task StartAsync()
    {
        if (IsDisposed()) return;
        await RefreshAsync(waitForGate: true).ConfigureAwait(false);
        if (IsAutoReconnectEnabled() && IsBluetoothReadyOrUnknown() && !IsReviving())
            await EnsureWatcherStartedAsync().ConfigureAwait(false);
    }

    public async Task OnSystemResumeAsync()
    {
        if (IsDisposed()) return;
        log("System resume detected; refreshing BLE watcher, PnP status, and Reverse-BLE beacon.");
        await RefreshAsync(waitForGate: true).ConfigureAwait(false);
        if (IsAutoReconnectEnabled() && IsBluetoothReadyOrUnknown() && !IsReviving())
            await EnsureWatcherStartedAsync().ConfigureAwait(false);
    }

    public async Task<bool> RefreshAsync(bool waitForGate = false)
    {
        if (IsDisposed()) return false;
        bool acquired = waitForGate
            ? await inspectionGate.WaitAsync(TimeSpan.FromSeconds(2)).ConfigureAwait(false)
            : await inspectionGate.WaitAsync(0).ConfigureAwait(false);
        if (!acquired) return false;
        bool pnpUpdated = false;
        try
        {
            if (adapterInspector is not null)
            {
                try
                {
                    using var adapterCts = new CancellationTokenSource(options.InspectionTimeout);
                    var nextAdapter = await adapterInspector.InspectAsync(adapterCts.Token)
                        .WaitAsync(options.InspectionTimeout)
                        .ConfigureAwait(false);
                    lock (stateGate)
                    {
                        if (!disposed) adapterStatus = nextAdapter;
                    }
                }
                catch (Exception ex)
                {
                    log($"Bluetooth adapter inspection failed: {ex.Message}");
                }
            }

            using var timeoutCts = new CancellationTokenSource(options.InspectionTimeout);
            var snapshot = await inspector.InspectAsync(timeoutCts.Token)
                .WaitAsync(options.InspectionTimeout)
                .ConfigureAwait(false);
            lock (stateGate)
            {
                if (disposed) return false;
                devices = snapshot;
                PruneDeviceHealthLocked(snapshot);
            }
            pnpUpdated = true;
        }
        catch (Exception ex)
        {
            log($"PnP inspection failed: {ex.Message}");
        }
        finally
        {
            inspectionGate.Release();
        }

        if (!IsBluetoothReadyOrUnknown())
        {
            if (watcher.IsRunning) watcher.Stop();
            if (beacon.IsAdvertising)
                await beacon.StopAdvertisingAsync("bluetooth-unavailable").ConfigureAwait(false);
            PublishState();
            return pnpUpdated;
        }

        if (pnpUpdated)
            await SyncReverseBeaconAsync().ConfigureAwait(false);
        PublishState();
        return pnpUpdated;
    }

    public async Task<ManualReconnectResult> TriggerManualReconnectAsync()
    {
        if (IsDisposed())
            return new ManualReconnectResult(ManualReconnectOutcome.NoEligibleDevice);
        if (IsReviving())
            return new ManualReconnectResult(ManualReconnectOutcome.AlreadyInProgress);

        await RefreshAsync(waitForGate: true).ConfigureAwait(false);
        if (!IsBluetoothReadyOrUnknown())
        {
            log($"Manual reconnect skipped: Bluetooth unavailable ({adapterStatus.Availability}).");
            return new ManualReconnectResult(ManualReconnectOutcome.BluetoothUnavailable);
        }

        IReadOnlyList<PairedDevice> targets;
        PairedDevice? firstUnhealthy = null;
        int unhealthyCount = 0;
        int onlineCount = 0;
        lock (stateGate)
        {
            targets = DeviceFingerprintMatcher.SelectRevivalTargets(devices, null, config);
            if (targets.Count == 0)
            {
                var enabled = devices.Where(d => DeviceFingerprintMatcher.IsRevivalEnabled(d, config)).ToArray();
                var unhealthy = enabled.Where(d => DeviceFingerprintMatcher.GetStatus(d) == DeviceStatus.Unhealthy).ToArray();
                unhealthyCount = unhealthy.Length;
                firstUnhealthy = unhealthy.FirstOrDefault();
                onlineCount = enabled.Count(d => DeviceFingerprintMatcher.GetStatus(d) == DeviceStatus.Online);
            }
        }

        if (targets.Count == 0)
        {
            if (unhealthyCount > 0)
            {
                log($"Manual reconnect skipped: unhealthy HID node requires restart ({firstUnhealthy?.DisplayName}).");
                return new ManualReconnectResult(ManualReconnectOutcome.UnhealthyNeedsNodeRestart, unhealthyCount, firstUnhealthy?.DisplayName);
            }
            if (onlineCount > 0)
            {
                log($"Manual reconnect skipped: {onlineCount} device(s) already online.");
                return new ManualReconnectResult(ManualReconnectOutcome.AlreadyOnline, onlineCount);
            }
            log("Manual reconnect skipped: no eligible device needs revival.");
            return new ManualReconnectResult(ManualReconnectOutcome.NoEligibleDevice);
        }

        await ExecuteRevivalBatchAsync(targets, RevivalTriggerKind.Manual, triggerDetail: null).ConfigureAwait(false);
        return new ManualReconnectResult(ManualReconnectOutcome.Triggered, targets.Count, targets[0].DisplayName);
    }

    public async Task SetAutoReconnectAsync(bool enabled)
    {
        if (IsDisposed()) return;
        lock (stateGate)
            config.AutoReconnectEnabled = enabled;
        PersistConfig();
        if (enabled)
        {
            await RefreshAsync(waitForGate: true).ConfigureAwait(false);
            if (IsBluetoothReadyOrUnknown() && !IsReviving())
                await EnsureWatcherStartedAsync().ConfigureAwait(false);
        }
        else
        {
            CancelActiveRevival(clearPendingReverse: true);
            watcher.Stop();
            await beacon.StopAdvertisingAsync("auto-reconnect-disabled").ConfigureAwait(false);
            PublishState();
        }
    }

    public Task SetOnboardingCompletedAsync(bool completed)
    {
        if (IsDisposed()) return Task.CompletedTask;
        bool changed;
        lock (stateGate)
        {
            changed = config.OnboardingCompleted != completed;
            config.OnboardingCompleted = completed;
        }
        if (changed)
        {
            PersistConfig();
            PublishState();
        }
        return Task.CompletedTask;
    }

    public Task SetLanguageAsync(string language)
    {
        if (IsDisposed()) return Task.CompletedTask;
        string normalized = AppLocalization.ToConfigCode(AppLocalization.ParsePreference(language));
        bool changed;
        lock (stateGate)
        {
            changed = !string.Equals(config.Language, normalized, StringComparison.OrdinalIgnoreCase);
            config.Language = normalized;
        }
        AppLocalization.SetPreference(normalized);
        if (changed)
            PersistConfig();
        PublishState();
        return Task.CompletedTask;
    }

    public async Task ToggleDeviceOverrideAsync(string address)
    {
        if (IsDisposed()) return;
        string normalized = DeviceFingerprintMatcher.NormalizeAddress(address);
        lock (stateGate)
        {
            var device = devices.FirstOrDefault(d =>
                DeviceFingerprintMatcher.NormalizeAddress(d.Address) == normalized);
            if (device is null) return;

            bool wasEnabled = DeviceFingerprintMatcher.IsRevivalEnabled(device, config);
            config.DisabledDeviceAddresses.RemoveAll(a => DeviceFingerprintMatcher.NormalizeAddress(a) == normalized);
            config.PinnedDeviceAddresses.RemoveAll(a => DeviceFingerprintMatcher.NormalizeAddress(a) == normalized);
            if (wasEnabled) config.DisabledDeviceAddresses.Add(normalized);
            else config.PinnedDeviceAddresses.Add(normalized);
            deviceHealth.Remove(normalized);
        }
        PersistConfig();

        await SyncReverseBeaconAsync("device-override-changed").ConfigureAwait(false);
        PublishState();
    }

    public void OnHidAdvertisement(string address)
    {
        string normalized = DeviceFingerprintMatcher.NormalizeAddress(address);
        lock (stateGate)
        {
            if (disposed || !config.AutoReconnectEnabled || activeTrigger is not null) return;
            if (!pendingAdvertisements.Add(normalized)) return;
        }

        _ = Task.Run(async () =>
        {
            try
            {
                await HandleForwardAdvertisementAsync(normalized).ConfigureAwait(false);
            }
            catch (Exception ex)
            {
                log($"Forward advertisement handler error ({normalized}): {ex}");
            }
            finally
            {
                lock (stateGate) pendingAdvertisements.Remove(normalized);
            }
        });
    }

    public void OnReverseBeaconTriggered(string sessionDeviceId)
    {
        CancellationTokenSource? forwardToPreempt = null;
        lock (stateGate)
        {
            if (disposed || !config.AutoReconnectEnabled)
            {
                log($"Reverse-BLE trigger ignored: disposed={disposed} autoReconnect={config.AutoReconnectEnabled} sessionDeviceId={sessionDeviceId}");
                return;
            }

            pendingReverseSessionDeviceId = sessionDeviceId;
            reverseHandoffPending = true;
            if (activeTrigger == RevivalTriggerKind.ForwardAdvertisement && activeRevivalCts is not null)
                forwardToPreempt = activeRevivalCts;
        }

        if (forwardToPreempt is not null)
        {
            log($"Reverse-BLE trigger preempting in-flight forward revival: sessionDeviceId={sessionDeviceId}");
            try { forwardToPreempt.Cancel(); }
            catch (ObjectDisposedException) { }
        }

        ScheduleReverseDrain();
    }

    private void ScheduleReverseDrain()
    {
        if (Interlocked.CompareExchange(ref reverseDrainScheduled, 1, 0) != 0) return;

        _ = Task.Run(async () =>
        {
            try
            {
                while (!IsDisposed())
                {
                    string? sessionDeviceId;
                    lock (stateGate)
                    {
                        sessionDeviceId = pendingReverseSessionDeviceId;
                        pendingReverseSessionDeviceId = null;
                        if (sessionDeviceId is null)
                        {
                            Volatile.Write(ref reverseDrainScheduled, 0);
                            if (pendingReverseSessionDeviceId is not null &&
                                Interlocked.CompareExchange(ref reverseDrainScheduled, 1, 0) == 0)
                                continue;
                            return;
                        }
                    }

                    await HandleReverseBeaconTriggerAsync(sessionDeviceId).ConfigureAwait(false);
                }
            }
            catch (Exception ex)
            {
                log($"Reverse-BLE drain loop error: {ex}");
            }
            finally
            {
                Volatile.Write(ref reverseDrainScheduled, 0);
                if (!IsDisposed() && HasPendingReverseTrigger())
                    ScheduleReverseDrain();
            }
        });
    }

    private async Task HandleForwardAdvertisementAsync(string advertisedAddress)
    {
        if (IsDisposed() || !IsAutoReconnectEnabled()) return;
        if (!await RefreshAsync(waitForGate: false).ConfigureAwait(false) && GetDevicesSnapshot().Count == 0) return;
        if (IsDisposed() || !IsAutoReconnectEnabled() || HasPendingReverseTrigger() || IsReviving()) return;

        IReadOnlyList<PairedDevice> targets;
        lock (stateGate)
            targets = DeviceFingerprintMatcher.SelectRevivalTargets(devices, advertisedAddress, config);
        if (targets.Count == 0) return;

        if (beacon.IsAdvertising && options.ForwardDelayWhenBeaconActive > TimeSpan.Zero)
        {
            await Task.Delay(options.ForwardDelayWhenBeaconActive).ConfigureAwait(false);
            if (IsDisposed() || !IsAutoReconnectEnabled() || HasPendingReverseTrigger() || IsReviving())
                return;
        }

        await ExecuteRevivalBatchAsync(targets, RevivalTriggerKind.ForwardAdvertisement, advertisedAddress)
            .ConfigureAwait(false);
    }

    private async Task HandleReverseBeaconTriggerAsync(string sessionDeviceId)
    {
        bool handedOff = false;
        try
        {
            if (IsDisposed() || !IsAutoReconnectEnabled()) return;
            log($"Reverse-BLE trigger received: sessionDeviceId={sessionDeviceId}");

            // Refresh PnP if quick, but never drop a live Reverse-BLE trigger if a timer refresh is already running.
            await RefreshAsync(waitForGate: true).ConfigureAwait(false);
            if (IsDisposed() || !IsAutoReconnectEnabled()) return;

            IReadOnlyList<PairedDevice> targets;
            lock (stateGate)
                targets = DeviceFingerprintMatcher.SelectReverseBeaconTargets(devices, sessionDeviceId, config);
            if (targets.Count == 0)
            {
                log($"Reverse-BLE trigger skipped: no eligible paired device needs revival (sessionDeviceId={sessionDeviceId})");
                await SyncReverseBeaconAsync("no-eligible-device").ConfigureAwait(false);
                return;
            }

            handedOff = await ExecuteRevivalBatchAsync(targets, RevivalTriggerKind.ReverseBeacon, sessionDeviceId)
                .ConfigureAwait(false);
        }
        finally
        {
            lock (stateGate)
            {
                if (pendingReverseSessionDeviceId is null)
                    reverseHandoffPending = false;
            }
            if (!handedOff && !IsDisposed() && IsAutoReconnectEnabled() && !IsReviving() && !watcher.IsRunning)
                await EnsureWatcherStartedAsync().ConfigureAwait(false);
        }
    }

    private async Task<bool> ExecuteRevivalBatchAsync(
        IReadOnlyList<PairedDevice> targets,
        RevivalTriggerKind trigger,
        string? triggerDetail)
    {
        // Forward attempts skip immediately if another revival is already holding the gate;
        // ReverseBeacon and Manual wait for the gate (forward is already preempted for ReverseBeacon).
        bool entered = trigger == RevivalTriggerKind.ForwardAdvertisement
            ? await revivalGate.WaitAsync(0).ConfigureAwait(false)
            : await revivalGate.WaitAsync(TimeSpan.FromSeconds(5)).ConfigureAwait(false);
        if (!entered) return false;

        bool executedAny = false;
        try
        {
            foreach (var candidate in targets)
            {
                if (IsDisposed()) break;
                if (!IsAutoReconnectEnabled() && trigger != RevivalTriggerKind.Manual) break;
                if (trigger == RevivalTriggerKind.ForwardAdvertisement && HasPendingReverseTrigger()) break;

                PairedDevice? device;
                lock (stateGate)
                {
                    device = devices.FirstOrDefault(d =>
                        DeviceFingerprintMatcher.NormalizeAddress(d.Address) ==
                        DeviceFingerprintMatcher.NormalizeAddress(candidate.Address));
                    if (device is not null && !DeviceFingerprintMatcher.CanRevive(device, config))
                        device = null;
                }
                if (device is null) continue;

                var startTime = timeProvider.GetUtcNow();
                if (!policy.TryBegin(device.Address, startTime, trigger))
                {
                    if (trigger == RevivalTriggerKind.ReverseBeacon)
                        log($"Reverse-BLE trigger throttled by policy: {device.Address} sessionDeviceId={triggerDetail}");
                    continue;
                }

                executedAny = true;
                await ExecuteSingleRevivalLockedAsync(device, trigger, triggerDetail).ConfigureAwait(false);
            }
            return executedAny;
        }
        finally
        {
            revivalGate.Release();
        }
    }

    private async Task ExecuteSingleRevivalLockedAsync(
        PairedDevice device,
        RevivalTriggerKind trigger,
        string? triggerDetail)
    {
        using var attemptCts = new CancellationTokenSource();
        lock (stateGate)
        {
            if (disposed)
            {
                policy.Cancel(device.Address);
                return;
            }
            activeTrigger = trigger;
            activeRevivalCts = attemptCts;
            if (trigger == RevivalTriggerKind.ReverseBeacon && pendingReverseSessionDeviceId is null)
                reverseHandoffPending = false;
        }
        PublishState();

        var elapsed = Stopwatch.StartNew();
        bool success = false;
        bool timedOut = false;
        bool preempted = false;
        bool watcherWasPaused = false;
        string? failureReason = null;

        try
        {
            if (trigger == RevivalTriggerKind.ForwardAdvertisement && triggerDetail is not null)
                log($"HID advertisement received: {triggerDetail}");
            else if (trigger == RevivalTriggerKind.ReverseBeacon)
                log($"Reverse-BLE revival matched: address={device.Address} deviceId={device.DeviceId} sessionDeviceId={triggerDetail}");

            log($"Revival started: {device.Address} trigger={trigger}");

            if (trigger == RevivalTriggerKind.ReverseBeacon && beacon.IsAdvertising)
                await beacon.StopAdvertisingAsync("reverse-trigger", attemptCts.Token).ConfigureAwait(false);

            if (watcher.IsRunning)
            {
                var settle = trigger == RevivalTriggerKind.ReverseBeacon
                    ? options.ReverseWatcherSettleDelay
                    : options.ForwardWatcherSettleDelay;
                try
                {
                    await watcher.PauseAsync(settle, attemptCts.Token).ConfigureAwait(false);
                    watcherWasPaused = true;
                    log($"BLE watcher paused: status={watcher.StatusDescription} settleMs={(int)settle.TotalMilliseconds}");
                }
                catch (OperationCanceledException) when (attemptCts.IsCancellationRequested)
                {
                    throw;
                }
                catch (Exception ex) when (trigger != RevivalTriggerKind.ForwardAdvertisement)
                {
                    // Never allow a wedged passive BLE watcher to abort a live Reverse-BLE or Manual revival.
                    watcherWasPaused = true;
                    log($"BLE watcher pause failed ({ex.Message}); proceeding with {trigger} revival anyway.");
                }
            }

            var workerResult = await workerRunner.RunAsync(device.DeviceId, options.WorkerTimeout, attemptCts.Token)
                .ConfigureAwait(false);

            switch (workerResult.Outcome)
            {
                case RevivalWorkerOutcome.Succeeded:
                    success = await PollPostRevivalPnPAsync(device.Address, elapsed, attemptCts.Token)
                        .ConfigureAwait(false);
                    if (!success)
                        failureReason = "GATT enumeration succeeded, but native HID nodes stayed offline";
                    log($"Revival completed: {device.Address} trigger={trigger} online={success} elapsedMs={elapsed.ElapsedMilliseconds}");
                    break;

                case RevivalWorkerOutcome.TimedOut:
                    timedOut = true;
                    failureReason = workerResult.Detail ?? "WinRT GATT revival timed out";
                    log($"Revival timed out: {device.Address} trigger={trigger} exitCode={workerResult.ExitCode} detail={workerResult.Detail} elapsedMs={elapsed.ElapsedMilliseconds}");
                    break;

                case RevivalWorkerOutcome.Cancelled:
                    preempted = true;
                    log($"Revival cancelled: {device.Address} trigger={trigger} elapsedMs={elapsed.ElapsedMilliseconds}");
                    break;

                default:
                    failureReason = workerResult.Detail ?? $"BLE worker failed (exit={workerResult.ExitCode})";
                    log($"Revival failed: {device.Address} trigger={trigger} exitCode={workerResult.ExitCode} detail={workerResult.Detail} elapsedMs={elapsed.ElapsedMilliseconds}");
                    break;
            }
        }
        catch (OperationCanceledException)
        {
            preempted = true;
            log($"Revival preempted/cancelled: {device.Address} trigger={trigger} elapsedMs={elapsed.ElapsedMilliseconds}");
        }
        catch (TimeoutException ex)
        {
            timedOut = true;
            failureReason = ex.Message;
            log($"Revival timed out: {device.Address} trigger={trigger}: {ex.Message}");
        }
        catch (Exception ex)
        {
            failureReason = ex.Message;
            log($"Revival failed: {device.Address} trigger={trigger}: {ex}");
        }
        finally
        {
            var completedAt = timeProvider.GetUtcNow();
            if (preempted)
                policy.Cancel(device.Address);
            else
                policy.Complete(device.Address, completedAt, success, trigger, timedOut);

            DeviceRevivalHealth? repairAttentionAlert = null;
            lock (stateGate)
            {
                activeTrigger = null;
                activeRevivalCts = null;
                if (!preempted)
                    repairAttentionAlert = RecordRevivalOutcomeLocked(device.Address, completedAt, success, timedOut, failureReason);
            }

            if (!IsDisposed())
            {
                // If a Reverse-BLE trigger preempted us and is waiting next, skip restarting the watcher
                // only to pause it again milliseconds later.
                bool handoffToReverse = preempted && HasPendingReverseTrigger();
                if (!handoffToReverse && IsAutoReconnectEnabled() && IsBluetoothReadyOrUnknown() && (watcherWasPaused || !watcher.IsRunning))
                    await EnsureWatcherStartedAsync().ConfigureAwait(false);

                if (!handoffToReverse)
                    await SyncReverseBeaconAsync(success ? "device-online" : "no-eligible-device").ConfigureAwait(false);

                PublishState();
                log($"Revival released: {device.Address} trigger={trigger} online={success} timedOut={timedOut} preempted={preempted} beaconAdvertising={beacon.IsAdvertising} elapsedMs={elapsed.ElapsedMilliseconds}");

                if (repairAttentionAlert is not null)
                {
                    log($"Repair attention triggered: address={device.Address} timeouts={repairAttentionAlert.ConsecutiveTimeouts} failures={repairAttentionAlert.ConsecutiveFailures} reason={repairAttentionAlert.LastFailureReason}");
                    DeviceRepairAttentionNeeded?.Invoke(device, repairAttentionAlert);
                }
            }
        }
    }

    private async Task<bool> PollPostRevivalPnPAsync(
        string address,
        Stopwatch revivalElapsed,
        CancellationToken cancellationToken)
    {
        var pollElapsed = Stopwatch.StartNew();
        log($"{address} PostRevivalPnPCheck started elapsedMs={revivalElapsed.ElapsedMilliseconds}");
        DeviceStatus lastStatus = DeviceStatus.Unknown;

        while (true)
        {
            var remaining = options.PostRevivalPollTimeout - pollElapsed.Elapsed;
            if (remaining <= TimeSpan.Zero) break;

            var delay = remaining < options.PostRevivalPollInterval ? remaining : options.PostRevivalPollInterval;
            await Task.Delay(delay, cancellationToken).ConfigureAwait(false);

            try
            {
                using var inspectCts = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken);
                inspectCts.CancelAfter(options.InspectionTimeout);
                var snapshot = await inspector.InspectAsync(inspectCts.Token)
                    .WaitAsync(options.InspectionTimeout, cancellationToken)
                    .ConfigureAwait(false);
                lock (stateGate)
                {
                    if (!disposed) devices = snapshot;
                }
                var current = snapshot.FirstOrDefault(d =>
                    DeviceFingerprintMatcher.NormalizeAddress(d.Address) ==
                    DeviceFingerprintMatcher.NormalizeAddress(address));
                lastStatus = current is null ? DeviceStatus.Unknown : DeviceFingerprintMatcher.GetStatus(current);
                if (lastStatus == DeviceStatus.Online)
                {
                    log($"{address} PostRevivalPnPCheck completed elapsedMs={revivalElapsed.ElapsedMilliseconds} status=Online");
                    return true;
                }
            }
            catch (OperationCanceledException) when (cancellationToken.IsCancellationRequested)
            {
                throw;
            }
            catch (Exception ex)
            {
                log($"{address} PostRevivalPnPCheck poll failed: {ex.Message}");
            }
        }

        log($"{address} PostRevivalPnPCheck completed elapsedMs={revivalElapsed.ElapsedMilliseconds} status={lastStatus}");
        return false;
    }

    private async Task SyncReverseBeaconAsync(string stopReason = "no-eligible-device")
    {
        if (IsDisposed()) return;
        bool shouldAdvertise;
        string effectiveStopReason = stopReason;
        lock (stateGate)
        {
            bool suppressForReverseRevival = activeTrigger == RevivalTriggerKind.ReverseBeacon;
            if (adapterStatus.Availability is BluetoothRadioAvailability.RadioOff
                or BluetoothRadioAvailability.NoAdapter
                or BluetoothRadioAvailability.UnsupportedLowEnergy)
            {
                shouldAdvertise = false;
                effectiveStopReason = "bluetooth-unavailable";
            }
            else if (adapterStatus.Availability == BluetoothRadioAvailability.Available &&
                     !adapterStatus.IsPeripheralRoleSupported)
            {
                shouldAdvertise = false;
                effectiveStopReason = "peripheral-role-unsupported";
            }
            else
            {
                shouldAdvertise = !suppressForReverseRevival &&
                    DeviceFingerprintMatcher.ShouldAdvertiseReverseBeacon(devices, config);
            }
        }

        try
        {
            if (shouldAdvertise)
                await beacon.StartAdvertisingAsync().ConfigureAwait(false);
            else if (beacon.IsAdvertising)
                await beacon.StopAdvertisingAsync(effectiveStopReason).ConfigureAwait(false);
        }
        catch (Exception ex)
        {
            log($"Reverse-BLE beacon sync error: {ex.Message}");
        }
    }

    private void OnRadioStateChanged()
    {
        if (IsDisposed()) return;
        Interlocked.Exchange(ref radioRefreshPending, 1);
        ScheduleRadioDrain();
    }

    private void ScheduleRadioDrain()
    {
        if (Interlocked.CompareExchange(ref radioRefreshScheduled, 1, 0) != 0) return;

        _ = Task.Run(async () =>
        {
            try
            {
                while (!IsDisposed() && Interlocked.Exchange(ref radioRefreshPending, 0) != 0)
                    await OnBluetoothRadioChangedAsync().ConfigureAwait(false);
            }
            catch (Exception ex)
            {
                log($"Bluetooth radio state refresh failed: {ex.Message}");
            }
            finally
            {
                Volatile.Write(ref radioRefreshScheduled, 0);
                if (!IsDisposed() && Volatile.Read(ref radioRefreshPending) != 0)
                    ScheduleRadioDrain();
            }
        });
    }

    private async Task OnBluetoothRadioChangedAsync()
    {
        if (IsDisposed()) return;
        log("Bluetooth radio state change detected; refreshing adapter, watcher, PnP status, and Reverse-BLE beacon.");
        await RefreshAsync(waitForGate: true).ConfigureAwait(false);
        if (!IsDisposed() && IsAutoReconnectEnabled() && IsBluetoothReadyOrUnknown() && !IsReviving() && !watcher.IsRunning)
            await EnsureWatcherStartedAsync().ConfigureAwait(false);
    }

    private DeviceRevivalHealth? RecordRevivalOutcomeLocked(
        string address,
        DateTimeOffset completedAt,
        bool success,
        bool timedOut,
        string? failureReason)
    {
        string normalized = DeviceFingerprintMatcher.NormalizeAddress(address);
        if (success)
        {
            deviceHealth.Remove(normalized);
            return null;
        }

        deviceHealth.TryGetValue(normalized, out var previous);
        int nextTimeouts = timedOut ? (previous?.ConsecutiveTimeouts ?? 0) + 1 : 0;
        int nextFailures = (previous?.ConsecutiveFailures ?? 0) + 1;
        bool wasAttention = previous?.NeedsRepairAttention ?? false;
        bool needsAttention =
            nextTimeouts >= options.ConsecutiveTimeoutsForRepairAttention ||
            nextFailures >= options.ConsecutiveFailuresForRepairAttention;

        var updated = new DeviceRevivalHealth(
            nextTimeouts,
            nextFailures,
            completedAt,
            failureReason,
            needsAttention);
        deviceHealth[normalized] = updated;
        return !wasAttention && needsAttention ? updated : null;
    }

    private void PruneDeviceHealthLocked(IReadOnlyList<PairedDevice> snapshot)
    {
        if (deviceHealth.Count == 0) return;
        var activeAddresses = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        foreach (var device in snapshot)
        {
            string normalized = DeviceFingerprintMatcher.NormalizeAddress(device.Address);
            if (!DeviceFingerprintMatcher.IsRevivalEnabled(device, config) ||
                DeviceFingerprintMatcher.GetStatus(device) == DeviceStatus.Online)
            {
                deviceHealth.Remove(normalized);
            }
            else
            {
                activeAddresses.Add(normalized);
            }
        }

        foreach (string tracked in deviceHealth.Keys.ToArray())
        {
            if (!activeAddresses.Contains(tracked))
                deviceHealth.Remove(tracked);
        }
    }

    private async Task EnsureWatcherStartedAsync()
    {
        if (IsDisposed() || !IsAutoReconnectEnabled() || !IsBluetoothReadyOrUnknown()) return;
        try
        {
            await watcher.StartAsync().ConfigureAwait(false);
        }
        catch (Exception ex)
        {
            log($"BLE watcher start failed: {ex.Message}");
        }
    }

    private void OnWatcherStoppedWithError(string error)
    {
        if (IsDisposed()) return;
        log($"BLE watcher stopped with error: {error}");
    }

    private void PersistConfig()
    {
        try
        {
            CompanionConfig snapshot;
            lock (stateGate)
            {
                snapshot = new CompanionConfig
                {
                    AutoReconnectEnabled = config.AutoReconnectEnabled,
                    UseActiveScanning = config.UseActiveScanning,
                    OnboardingCompleted = config.OnboardingCompleted,
                    DisabledDeviceAddresses = [.. config.DisabledDeviceAddresses],
                    PinnedDeviceAddresses = [.. config.PinnedDeviceAddresses]
                };
            }
            saveConfig(snapshot);
        }
        catch (Exception ex)
        {
            log($"Cannot save configuration: {ex}");
            UserError?.Invoke(L.T($"无法保存配置：{ex.Message}", $"Failed to save config: {ex.Message}"));
        }
    }

    private void CancelActiveRevival(bool clearPendingReverse)
    {
        CancellationTokenSource? cts;
        lock (stateGate)
        {
            if (clearPendingReverse)
            {
                pendingReverseSessionDeviceId = null;
                reverseHandoffPending = false;
            }
            cts = activeRevivalCts;
        }
        if (cts is not null)
        {
            try { cts.Cancel(); }
            catch (ObjectDisposedException) { }
        }
    }

    private IReadOnlyList<PairedDevice> GetDevicesSnapshot()
    {
        lock (stateGate) return devices;
    }

    private bool IsAutoReconnectEnabled()
    {
        lock (stateGate) return config.AutoReconnectEnabled;
    }

    private bool IsBluetoothReadyOrUnknown()
    {
        lock (stateGate)
            return adapterStatus.Availability is BluetoothRadioAvailability.Unknown or BluetoothRadioAvailability.Available;
    }

    private bool HasPendingReverseTrigger()
    {
        lock (stateGate) return pendingReverseSessionDeviceId is not null || reverseHandoffPending;
    }

    private bool IsReviving()
    {
        lock (stateGate) return activeTrigger is not null;
    }

    private bool IsDisposed()
    {
        lock (stateGate) return disposed;
    }

    private void PublishState()
    {
        if (IsDisposed()) return;
        StateChanged?.Invoke(GetSnapshot());
    }

    public void Dispose()
    {
        CancellationTokenSource? cts;
        lock (stateGate)
        {
            if (disposed) return;
            disposed = true;
            pendingReverseSessionDeviceId = null;
            cts = activeRevivalCts;
        }

        if (cts is not null)
        {
            try { cts.Cancel(); }
            catch (ObjectDisposedException) { }
        }

        watcher.HidAdvertisement -= OnHidAdvertisement;
        watcher.StoppedWithError -= OnWatcherStoppedWithError;
        beacon.TriggerReceived -= OnReverseBeaconTriggered;
        if (adapterInspector is not null)
        {
            adapterInspector.RadioStateChanged -= OnRadioStateChanged;
            adapterInspector.Dispose();
        }

        beacon.Dispose();
        watcher.Dispose();
        workerRunner.Dispose();
    }
}
