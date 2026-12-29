using BTDevicesCompanion.Core;
using System.Diagnostics;

namespace BTDevicesCompanion.Tests;

public class CompanionTests
{
    [Fact]
    public async Task ChildTimeoutKillsWorkerAndAllowsAnotherAttempt()
    {
        using var runner = new ChildProcessRunner();
        int pid = 0;
        var info = new ProcessStartInfo("dotnet") { UseShellExecute = false, CreateNoWindow = true };
        info.ArgumentList.Add("--version");
        await Assert.ThrowsAsync<TimeoutException>(() => runner.RunAsync(info, TimeSpan.FromTicks(1), message =>
        {
            if (message.StartsWith("Worker launched pid=", StringComparison.Ordinal))
                pid = int.Parse(message["Worker launched pid=".Length..]);
        }));
        Assert.NotEqual(0, pid);
        Assert.Throws<ArgumentException>(() => Process.GetProcessById(pid));
        Assert.Equal(0, await runner.RunAsync(info, TimeSpan.FromSeconds(10), _ => { }));
    }

    [Fact]
    public async Task ChildExitCodeIsNotMaskedAsSuccess()
    {
        using var runner = new ChildProcessRunner();
        var info = new ProcessStartInfo("dotnet") { UseShellExecute = false, CreateNoWindow = true };
        info.ArgumentList.Add("--definitely-invalid-companion-test-option");
        Assert.NotEqual(0, await runner.RunAsync(info, TimeSpan.FromSeconds(10), _ => { }));
    }

    [Fact]
    public async Task BlockedNativeStageDoesNotHoldCallerOrPolicyInFlight()
    {
        using var release = new ManualResetEventSlim();
        var finished = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        var policy = new RevivalCoordinatorPolicy();
        var now = DateTimeOffset.UtcNow;
        Assert.True(policy.TryBegin(Address, now));
        try
        {
            await Assert.ThrowsAsync<TimeoutException>(() => BoundedWorker.RunAsync(() =>
            {
                release.Wait();
                finished.SetResult();
                return Task.FromResult(true);
            }, TimeSpan.FromMilliseconds(100), _ => { }));
        }
        finally
        {
            policy.Complete(Address, now, false);
            release.Set();
        }
        await finished.Task.WaitAsync(TimeSpan.FromSeconds(5));
        Assert.True(policy.TryBegin(Address, now.AddSeconds(1)));
    }

    [Fact]
    public async Task BoundedWorkerReturnsSuccessAndReportsLateFailures()
    {
        Assert.Equal(42, await BoundedWorker.RunAsync(() => Task.FromResult(42), TimeSpan.FromSeconds(1), _ => { }));
        var release = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        var reported = new TaskCompletionSource<Exception>(TaskCreationOptions.RunContinuationsAsynchronously);
        await Assert.ThrowsAsync<TimeoutException>(() => BoundedWorker.RunAsync<int>(async () =>
        {
            await release.Task;
            throw new InvalidOperationException("late failure");
        }, TimeSpan.FromMilliseconds(100), ex => reported.TrySetResult(ex)));
        release.SetResult();
        Assert.IsType<InvalidOperationException>(await reported.Task.WaitAsync(TimeSpan.FromSeconds(5)));
    }

    private const string Address = "A1B2C3D4E5F6";
    private const string OtherAddress = "111111111111";
    private const string Apple = "7905F431-B5CE-4E99-A40F-4B1E122D00D0";
    private static DeviceNode Service(string uuid, bool present = false, uint? problem = 45) =>
        new($@"BTHLEDEVICE\{{{uuid}}}_{Address}\instance", present, problem);
    private static DeviceNode Hid(bool present = false, uint? problem = 45) =>
        new($@"HID\{{{DeviceFingerprintMatcher.HidService}}}_{Address}&COL01\instance", present, problem);
    private static PairedDevice Device(string name, params DeviceNode[] nodes) => new(Address, "id", name, nodes);

    [Theory]
    [InlineData("BT Devices")]
    [InlineData("A renamed phone")]
    [InlineData("Xbox Wireless Controller")]
    public void ApplePhantomMatchesRegardlessOfName(string name)
    {
        var device = Device(name, Service(Apple, true, 0), Service(DeviceFingerprintMatcher.HidService));
        Assert.True(DeviceFingerprintMatcher.CanRevive(device, new()));
    }

    [Fact]
    public void EligibleExactAddressWinsOverFallback()
    {
        var exact = Device("phone", Service(Apple, true, 0), Service(DeviceFingerprintMatcher.HidService));
        var fallback = Device("other phone", Service(DeviceFingerprintMatcher.MarkerService)) with { Address = OtherAddress };
        var targets = DeviceFingerprintMatcher.SelectRevivalTargets([fallback, exact], "a1:b2:c3:d4:e5:f6", new());
        Assert.Same(exact, Assert.Single(targets));
    }

    [Theory]
    [InlineData(OtherAddress)]
    [InlineData("222222222222")]
    [InlineData(null)]
    public void UnpinnedHardwareIsSkippedOnExactMatchAndFallback(string? advertisement)
    {
        var mouse = Device("mouse", Service(DeviceFingerprintMatcher.HidService)) with { Address = OtherAddress };
        var phone = Device("phone", Service(Apple, true, 0));
        var targets = DeviceFingerprintMatcher.SelectRevivalTargets([mouse, phone], advertisement, new());
        Assert.Same(phone, Assert.Single(targets));
    }

    [Fact]
    public void PinOptsInNonAppleHid()
    {
        var mouse = Device("mouse", Service(DeviceFingerprintMatcher.HidService));
        var config = new CompanionConfig { PinnedDeviceAddresses = ["a1-b2-c3-d4-e5-f6"] };
        Assert.False(DeviceFingerprintMatcher.IsRevivalEnabled(mouse, new()));
        Assert.True(DeviceFingerprintMatcher.IsRevivalEnabled(mouse, config));
        Assert.Same(mouse, Assert.Single(DeviceFingerprintMatcher.SelectRevivalTargets([mouse], Address, config)));
    }

    [Fact]
    public void MarkerMatchesEvenWhenPhantomAndHidNodesAreMissing()
    {
        var device = Device("anything", Service(DeviceFingerprintMatcher.MarkerService));
        Assert.True(DeviceFingerprintMatcher.CanRevive(device, new()));
    }

    [Fact]
    public void MissingServiceOrPhantomCollectionsCanTriggerRevival()
    {
        var apple = Service(Apple, true, 0);
        var missingService = Device("phone", apple, Hid(true, 0));
        var phantomCollections = Device("phone", apple, Service(DeviceFingerprintMatcher.HidService, true, 0), Hid());
        Assert.True(DeviceFingerprintMatcher.CanRevive(missingService, new()));
        Assert.True(DeviceFingerprintMatcher.CanRevive(phantomCollections, new()));
    }

    [Fact]
    public void HealthyExactMatchFallsBackEvenWhenPinned()
    {
        var device = Device("phone", Service(DeviceFingerprintMatcher.MarkerService),
            Service(DeviceFingerprintMatcher.HidService, true, 0), Hid(true, 0),
            new DeviceNode($@"HID\{{{DeviceFingerprintMatcher.HidService}}}_{Address}&COL02\instance", false, 45));
        var fallback = Device("other phone", Service(Apple, true, 0)) with { Address = OtherAddress };
        var config = new CompanionConfig { PinnedDeviceAddresses = [Address] };
        Assert.Equal(DeviceStatus.Online, DeviceFingerprintMatcher.GetStatus(device));
        Assert.Same(fallback, Assert.Single(DeviceFingerprintMatcher.SelectRevivalTargets([device, fallback], Address, config)));
    }

    [Theory]
    [InlineData(Address)]
    [InlineData(null)]
    public void DisabledOverridesMarkerAndPin(string? advertisement)
    {
        var device = Device("phone", Service(DeviceFingerprintMatcher.MarkerService));
        var config = new CompanionConfig { DisabledDeviceAddresses = ["a1:b2:c3:d4:e5:f6"], PinnedDeviceAddresses = [Address] };
        Assert.False(DeviceFingerprintMatcher.IsRevivalEnabled(device, config));
        Assert.Empty(DeviceFingerprintMatcher.SelectRevivalTargets([device], advertisement, config));
    }

    [Fact]
    public void PresentProblemNodeIsUnhealthyButNotMissing()
    {
        var device = Device("phone", Service(Apple, true, 0), Service(DeviceFingerprintMatcher.HidService, true, 10), Hid(true, 0));
        Assert.Equal(DeviceStatus.Unhealthy, DeviceFingerprintMatcher.GetStatus(device));
        Assert.False(DeviceFingerprintMatcher.CanRevive(device, new()));
    }

    [Fact]
    public void PolicyAppliesBackoffAndSuccessSettlePerDevice()
    {
        var policy = new RevivalCoordinatorPolicy();
        var time = DateTimeOffset.UtcNow;
        Assert.True(policy.TryBegin(Address, time));
        Assert.False(policy.TryBegin(Address, time));
        policy.Complete(Address, time, false);
        Assert.False(policy.TryBegin(Address, time.AddMilliseconds(999)));
        Assert.True(policy.TryBegin(Address, time.AddSeconds(1)));
        policy.Complete(Address, time, false);
        Assert.False(policy.TryBegin(Address, time.AddSeconds(1.9)));
        Assert.True(policy.TryBegin(Address, time.AddSeconds(2)));
        policy.Complete(Address, time, true);
        Assert.False(policy.TryBegin(Address, time.AddSeconds(7.99)));
        Assert.True(policy.TryBegin("111111111111", time));
        Assert.True(policy.TryBegin(Address, time.AddSeconds(8)));
    }

    [Fact]
    public void BackoffCapsAtSixtySeconds()
    {
        var policy = new RevivalCoordinatorPolicy();
        var time = DateTimeOffset.UtcNow;
        for (int i = 0; i < 10; i++)
        {
            Assert.True(policy.TryBegin(Address, time));
            policy.Complete(Address, time, false);
            time = time.AddSeconds(60);
        }
        Assert.True(policy.TryBegin(Address, time));
        policy.Complete(Address, time, false);
        Assert.False(policy.TryBegin(Address, time.AddSeconds(59)));
        Assert.True(policy.TryBegin(Address, time.AddSeconds(60)));
    }

    [Fact]
    public void ConfigRoundTripsOverrides()
    {
        string path = Path.Combine(Path.GetTempPath(), $"companion-{Guid.NewGuid():N}.json");
        try
        {
            var config = new CompanionConfig { AutoReconnectEnabled = false, UseActiveScanning = false,
                DisabledDeviceAddresses = [Address], PinnedDeviceAddresses = ["123456789ABC"] };
            config.Save(path);
            var loaded = CompanionConfig.Load(path);
            Assert.False(loaded.AutoReconnectEnabled);
            Assert.False(loaded.UseActiveScanning);
            Assert.Equal(config.DisabledDeviceAddresses, loaded.DisabledDeviceAddresses);
            Assert.Equal(config.PinnedDeviceAddresses, loaded.PinnedDeviceAddresses);
        }
        finally { File.Delete(path); }
    }

    [Fact]
    public async Task ChildCancellationImmediatelyKillsWorker()
    {
        using var runner = new ChildProcessRunner();
        using var cts = new CancellationTokenSource();
        var launched = new TaskCompletionSource<int>(TaskCreationOptions.RunContinuationsAsynchronously);
        var info = new ProcessStartInfo("powershell.exe") { UseShellExecute = false, CreateNoWindow = true };
        info.ArgumentList.Add("-NoProfile");
        info.ArgumentList.Add("-Command");
        info.ArgumentList.Add("Start-Sleep -Seconds 30");

        var runTask = runner.RunAsync(info, TimeSpan.FromSeconds(30), msg =>
        {
            if (msg.StartsWith("Worker launched pid=", StringComparison.Ordinal))
                launched.TrySetResult(int.Parse(msg["Worker launched pid=".Length..]));
        }, cts.Token);

        int pid = await launched.Task.WaitAsync(TimeSpan.FromSeconds(5));
        cts.Cancel();
        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => runTask.WaitAsync(TimeSpan.FromSeconds(5)));
        Assert.Throws<ArgumentException>(() => Process.GetProcessById(pid));
    }

    [Fact]
    public void ReverseBeaconAdvertisesOnlyWhenAutoReconnectEnabledAndEligibleDeviceNeedsRevival()
    {
        var needsRevival = Device("phone", Service(Apple, true, 0), Service(DeviceFingerprintMatcher.HidService));
        var online = Device("phone", Service(Apple, true, 0), Service(DeviceFingerprintMatcher.HidService, true, 0), Hid(true, 0));
        var unpinnedMouse = Device("mouse", Service(DeviceFingerprintMatcher.HidService)) with { Address = OtherAddress };
        var unhealthy = Device("phone", Service(Apple, true, 0), Service(DeviceFingerprintMatcher.HidService, true, 10), Hid(true, 0));

        Assert.True(DeviceFingerprintMatcher.ShouldAdvertiseReverseBeacon([needsRevival], new CompanionConfig { AutoReconnectEnabled = true }));
        Assert.False(DeviceFingerprintMatcher.ShouldAdvertiseReverseBeacon([needsRevival], new CompanionConfig { AutoReconnectEnabled = false }));
        Assert.False(DeviceFingerprintMatcher.ShouldAdvertiseReverseBeacon([online], new CompanionConfig { AutoReconnectEnabled = true }));
        Assert.False(DeviceFingerprintMatcher.ShouldAdvertiseReverseBeacon([unpinnedMouse], new CompanionConfig { AutoReconnectEnabled = true }));
        Assert.False(DeviceFingerprintMatcher.ShouldAdvertiseReverseBeacon([unhealthy], new CompanionConfig { AutoReconnectEnabled = true }));
        Assert.False(DeviceFingerprintMatcher.ShouldAdvertiseReverseBeacon([needsRevival], new CompanionConfig
        {
            AutoReconnectEnabled = true,
            DisabledDeviceAddresses = [Address]
        }));
    }

    [Fact]
    public void ReverseBeaconTargetResolutionMatchesExactIdExtractedAddressOrEligibleFallback()
    {
        const string aepId = "BluetoothLE#BluetoothLE04:7f:0e:00:03:44-a1:b2:c3:d4:e5:f6";
        var phoneA = new PairedDevice(Address, aepId, "phoneA", [Service(Apple, true, 0), Service(DeviceFingerprintMatcher.HidService)]);
        var phoneB = new PairedDevice(OtherAddress, "BluetoothLE#BluetoothLE04:7f:0e:00:03:44-11:11:11:11:11:11", "phoneB", [Service(DeviceFingerprintMatcher.MarkerService)]);
        var mouse = new PairedDevice("222222222222", "BluetoothLE#BluetoothLE04:7f:0e:00:03:44-22:22:22:22:22:22", "mouse", [Service(DeviceFingerprintMatcher.HidService)]);

        Assert.Equal("A1B2C3D4E5F6", DeviceFingerprintMatcher.TryExtractRemoteAddressFromDeviceId(aepId));
        Assert.Null(DeviceFingerprintMatcher.TryExtractRemoteAddressFromDeviceId("not-an-address"));

        Assert.Same(phoneA, Assert.Single(DeviceFingerprintMatcher.SelectReverseBeaconTargets([phoneB, phoneA, mouse], aepId, new())));
        Assert.Same(phoneA, Assert.Single(DeviceFingerprintMatcher.SelectReverseBeaconTargets([phoneB, phoneA, mouse], "BluetoothLE#OtherAdapter-a1:b2:c3:d4:e5:f6", new())));

        // Rotated/unrecognized RPA falls back strictly to eligible paired devices (never unpinned hardware)
        var fallback = DeviceFingerprintMatcher.SelectReverseBeaconTargets([phoneA, mouse, phoneB], "BluetoothLE#BluetoothLE04:7f:0e:00:03:44-5a:5a:5a:5a:5a:5a", new());
        Assert.Equal([phoneA, phoneB], fallback);
    }

    [Fact]
    public void ForwardTimeoutBacksOffSixtySecondsWithoutBlockingReverseBeaconOrManual()
    {
        var policy = new RevivalCoordinatorPolicy();
        var t0 = DateTimeOffset.UtcNow;

        Assert.True(policy.TryBegin(Address, t0, RevivalTriggerKind.ForwardAdvertisement));
        policy.Complete(Address, t0, success: false, trigger: RevivalTriggerKind.ForwardAdvertisement, timedOut: true);

        // Forward advertisements immediately back off to 60s
        Assert.False(policy.TryBegin(Address, t0.AddSeconds(59), RevivalTriggerKind.ForwardAdvertisement));

        // Reverse-BLE trigger is NOT blocked by forward timeout backoff
        Assert.True(policy.TryBegin(Address, t0.AddSeconds(1), RevivalTriggerKind.ReverseBeacon));
        policy.Complete(Address, t0.AddSeconds(1), success: false, trigger: RevivalTriggerKind.ReverseBeacon);

        // Short 2s reverse cooldown does not wipe out the 60s forward backoff
        Assert.False(policy.TryBegin(Address, t0.AddSeconds(2), RevivalTriggerKind.ReverseBeacon));
        Assert.True(policy.TryBegin(Address, t0.AddSeconds(3), RevivalTriggerKind.ReverseBeacon));
        policy.Complete(Address, t0.AddSeconds(3), success: true, trigger: RevivalTriggerKind.ReverseBeacon);

        // Success applies 8s settle to both forward and reverse and resets forward failures
        Assert.False(policy.TryBegin(Address, t0.AddSeconds(10), RevivalTriggerKind.ForwardAdvertisement));
        Assert.False(policy.TryBegin(Address, t0.AddSeconds(10), RevivalTriggerKind.ReverseBeacon));
        Assert.True(policy.TryBegin(Address, t0.AddSeconds(11), RevivalTriggerKind.ForwardAdvertisement));
        policy.Cancel(Address);
        Assert.True(policy.TryBegin(Address, t0.AddSeconds(11), RevivalTriggerKind.Manual));
    }

    [Fact]
    public async Task OrchestratorStartsAndStopsBeaconAndPreemptsStuckForwardWorkerOnReverseTrigger()
    {
        const string aepId = "BluetoothLE#BluetoothLE04:7f:0e:00:03:44-a1:b2:c3:d4:e5:f6";
        var needsRevival = new PairedDevice(Address, aepId, "BT Devices",
            [Service(Apple, true, 0), Service(DeviceFingerprintMatcher.HidService)]);
        var online = new PairedDevice(Address, aepId, "BT Devices",
            [Service(Apple, true, 0), Service(DeviceFingerprintMatcher.HidService, true, 0), Hid(true, 0)]);

        var inspector = new FakeInspector(needsRevival);
        var watcher = new FakeWatcher();
        var beacon = new FakeBeacon();
        var worker = new FakeWorkerRunner();
        var logs = new List<string>();

        using var orchestrator = new CompanionOrchestrator(
            new CompanionConfig { AutoReconnectEnabled = true },
            inspector,
            watcher,
            beacon,
            worker,
            logs.Add,
            saveConfig: _ => { },
            options: new CompanionOrchestratorOptions
            {
                ForwardDelayWhenBeaconActive = TimeSpan.Zero,
                ForwardWatcherSettleDelay = TimeSpan.Zero,
                ReverseWatcherSettleDelay = TimeSpan.Zero,
                PostRevivalPollInterval = TimeSpan.FromMilliseconds(20),
                PostRevivalPollTimeout = TimeSpan.FromMilliseconds(200)
            });

        await orchestrator.StartAsync();
        Assert.True(watcher.IsRunning);
        Assert.Equal(1, watcher.StartCallCount);
        Assert.True(beacon.IsAdvertising);

        // Start a forward revival that blocks (simulating BARROT hanging for 18s)
        var forwardStarted = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        var forwardCancelled = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        var reverseCompleted = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        int callCount = 0;

        worker.Handler = async (deviceId, ct) =>
        {
            int n = Interlocked.Increment(ref callCount);
            if (n == 1)
            {
                forwardStarted.TrySetResult();
                try
                {
                    await Task.Delay(Timeout.InfiniteTimeSpan, ct);
                    return new RevivalWorkerResult(RevivalWorkerOutcome.TimedOut);
                }
                catch (OperationCanceledException)
                {
                    forwardCancelled.TrySetResult();
                    return new RevivalWorkerResult(RevivalWorkerOutcome.Cancelled);
                }
            }

            // Reverse-BLE worker succeeds and Windows brings HID online
            Assert.False(beacon.IsAdvertising);
            inspector.Current = [online];
            reverseCompleted.TrySetResult();
            return new RevivalWorkerResult(RevivalWorkerOutcome.Succeeded, 0);
        };

        watcher.RaiseAdvertisement(Address);
        await forwardStarted.Task.WaitAsync(TimeSpan.FromSeconds(5));
        Assert.True(beacon.IsAdvertising); // Beacon stays advertising while forward waits!

        // Reverse-BLE trigger arrives while forward is stuck -> must preempt forward immediately!
        beacon.RaiseTrigger(aepId);
        await forwardCancelled.Task.WaitAsync(TimeSpan.FromSeconds(5));
        await reverseCompleted.Task.WaitAsync(TimeSpan.FromSeconds(5));

        // Wait briefly for PostRevivalPnPCheck to observe Online and release
        for (int i = 0; i < 50 && (orchestrator.GetSnapshot().IsReviving || orchestrator.GetSnapshot().OnlineDeviceCount == 0); i++)
            await Task.Delay(20);

        var snapshot = orchestrator.GetSnapshot();
        Assert.Equal(1, snapshot.OnlineDeviceCount);
        Assert.False(beacon.IsAdvertising); // Silent while connected!
        Assert.True(watcher.IsRunning);
        // Initial start + single resume after ReverseBeacon finishes (no redundant restart during preemption handoff)
        Assert.Equal(2, watcher.StartCallCount);

        // When phone later disconnects, RefreshAsync resumes the Reverse-BLE beacon
        inspector.Current = [needsRevival];
        await orchestrator.RefreshAsync(waitForGate: true);
        Assert.True(beacon.IsAdvertising);

        // Turning off AutoReconnect immediately silences the beacon and stops watcher
        await orchestrator.SetAutoReconnectAsync(false);
        Assert.False(beacon.IsAdvertising);
        Assert.False(watcher.IsRunning);
    }

    [Fact]
    public void BeaconAdvertisingStateToleratesStartupAbortedBeforeStartedAndClearsOnError()
    {
        var state = new BeaconAdvertisingState();
        state.MarkStartRequested();
        Assert.True(state.IsActive);

        // Realtek / ASUS USB-BT500 startup sequence: transient Aborted(Success) -> Started(Success)
        Assert.False(state.OnStatusChanged(BeaconStatusObservation.Aborted, hasError: false));
        Assert.True(state.IsActive);
        Assert.False(state.IsObservedStarted);

        Assert.False(state.OnStatusChanged(BeaconStatusObservation.Started, hasError: false));
        Assert.True(state.IsActive);
        Assert.True(state.IsObservedStarted);

        // Real Bluetooth radio error clears active intent so next refresh can restart advertising
        Assert.True(state.OnStatusChanged(BeaconStatusObservation.Aborted, hasError: true));
        Assert.False(state.IsActive);
        Assert.False(state.IsObservedStarted);

        // Stop still requests underlying StopAdvertising even if only MarkStartRequested was recorded
        state.MarkStartRequested();
        state.OnStatusChanged(BeaconStatusObservation.Aborted, hasError: false);
        Assert.True(state.MarkStopRequested());
        Assert.False(state.IsActive);
        Assert.False(state.MarkStopRequested());
    }

    [Fact]
    public void PresentCode10HidParentWithPhantomCollectionsIsUnhealthyAndExposedForSingleNodeRestart()
    {
        var failedParent = Service(DeviceFingerprintMatcher.HidService, present: true, problem: 10);
        var device = Device("phone", Service(Apple, true, 0), failedParent, Hid(present: false, problem: 45));

        Assert.Equal(DeviceStatus.Unhealthy, DeviceFingerprintMatcher.GetStatus(device));
        Assert.False(DeviceFingerprintMatcher.CanRevive(device, new()));
        Assert.False(DeviceFingerprintMatcher.ShouldAdvertiseReverseBeacon([device], new CompanionConfig { AutoReconnectEnabled = true }));
        var unhealthyNodes = DeviceFingerprintMatcher.GetUnhealthyHidServices(device);
        Assert.Equal(failedParent.InstanceId, Assert.Single(unhealthyNodes).InstanceId);
    }

    [Fact]
    public async Task ForwardAdvertisementDefersWhileBeaconActiveAndYieldsToReverseTrigger()
    {
        const string aepId = "BluetoothLE#BluetoothLE04:7f:0e:00:03:44-a1:b2:c3:d4:e5:f6";
        var needsRevival = new PairedDevice(Address, aepId, "BT Devices",
            [Service(Apple, true, 0), Service(DeviceFingerprintMatcher.HidService)]);
        var online = new PairedDevice(Address, aepId, "BT Devices",
            [Service(Apple, true, 0), Service(DeviceFingerprintMatcher.HidService, true, 0), Hid(true, 0)]);

        var inspector = new FakeInspector(needsRevival);
        var watcher = new FakeWatcher();
        var beacon = new FakeBeacon();
        var worker = new FakeWorkerRunner();
        var logs = new List<string>();
        int workerCalls = 0;

        worker.Handler = (_, _) =>
        {
            Interlocked.Increment(ref workerCalls);
            inspector.Current = [online];
            return Task.FromResult(new RevivalWorkerResult(RevivalWorkerOutcome.Succeeded, 0));
        };

        using var orchestrator = new CompanionOrchestrator(
            new CompanionConfig { AutoReconnectEnabled = true },
            inspector,
            watcher,
            beacon,
            worker,
            logs.Add,
            saveConfig: _ => { },
            options: new CompanionOrchestratorOptions
            {
                ForwardDelayWhenBeaconActive = TimeSpan.FromMilliseconds(250),
                ForwardWatcherSettleDelay = TimeSpan.Zero,
                ReverseWatcherSettleDelay = TimeSpan.Zero,
                PostRevivalPollInterval = TimeSpan.FromMilliseconds(20),
                PostRevivalPollTimeout = TimeSpan.FromMilliseconds(200)
            });

        await orchestrator.StartAsync();
        Assert.True(beacon.IsAdvertising);

        // HID advertisement arrives first, followed quickly by Reverse-BLE trigger during the deferral window
        watcher.RaiseAdvertisement(Address);
        await Task.Delay(40);
        Assert.Equal(0, Volatile.Read(ref workerCalls)); // Forward deferred while beacon active

        beacon.RaiseTrigger(aepId);
        for (int i = 0; i < 50 && (orchestrator.GetSnapshot().IsReviving || orchestrator.GetSnapshot().OnlineDeviceCount == 0); i++)
            await Task.Delay(20);
        await Task.Delay(300); // Ensure deferred forward task exits cleanly after delay

        Assert.Equal(1, Volatile.Read(ref workerCalls)); // Only ReverseBeacon worker ran; zero wasted forward spawn
        Assert.Equal(1, orchestrator.GetSnapshot().OnlineDeviceCount);
        Assert.DoesNotContain(logs, line => line.Contains("trigger=ForwardAdvertisement", StringComparison.Ordinal));
    }

    [Fact]
    public void LoadSafeBacksUpCorruptedConfigAndFallsBackToDefaults()
    {
        string dir = Path.Combine(Path.GetTempPath(), $"companion-cfg-{Guid.NewGuid():N}");
        string path = Path.Combine(dir, "config.json");
        try
        {
            Directory.CreateDirectory(dir);
            File.WriteAllText(path, "{ invalid json");
            var logs = new List<string>();

            var result = CompanionConfig.LoadSafe(path, logs.Add);

            Assert.True(result.RecoveredFromCorruption);
            Assert.NotNull(result.BackupPath);
            Assert.True(File.Exists(result.BackupPath));
            Assert.NotNull(result.WarningMessage);
            Assert.True(result.Config.AutoReconnectEnabled);
            Assert.False(result.Config.OnboardingCompleted);
            Assert.NotEmpty(logs);

            // Recovered file is now valid JSON and persists OnboardingCompleted cleanly
            result.Config.OnboardingCompleted = true;
            result.Config.Save(path);
            var reloaded = CompanionConfig.LoadSafe(path, logs.Add);
            Assert.False(reloaded.RecoveredFromCorruption);
            Assert.True(reloaded.Config.OnboardingCompleted);
        }
        finally
        {
            if (Directory.Exists(dir)) Directory.Delete(dir, recursive: true);
        }
    }

    [Fact]
    public async Task ConsecutiveTimeoutsRaiseRepairAttentionOnceAndResetWhenOnline()
    {
        const string aepId = "BluetoothLE#BluetoothLE04:7f:0e:00:03:44-a1:b2:c3:d4:e5:f6";
        var needsRevival = new PairedDevice(Address, aepId, "BT Devices",
            [Service(Apple, true, 0), Service(DeviceFingerprintMatcher.HidService)]);
        var online = new PairedDevice(Address, aepId, "BT Devices",
            [Service(Apple, true, 0), Service(DeviceFingerprintMatcher.HidService, true, 0), Hid(true, 0)]);

        var inspector = new FakeInspector(needsRevival);
        var watcher = new FakeWatcher();
        var beacon = new FakeBeacon();
        var worker = new FakeWorkerRunner
        {
            Handler = (_, _) => Task.FromResult(new RevivalWorkerResult(RevivalWorkerOutcome.TimedOut, 2, "WinRT stage timed out"))
        };
        var alerts = new List<(PairedDevice Device, DeviceRevivalHealth Health)>();

        using var orchestrator = new CompanionOrchestrator(
            new CompanionConfig { AutoReconnectEnabled = true },
            inspector,
            watcher,
            beacon,
            worker,
            _ => { },
            saveConfig: _ => { },
            options: new CompanionOrchestratorOptions
            {
                ForwardDelayWhenBeaconActive = TimeSpan.Zero,
                ForwardWatcherSettleDelay = TimeSpan.Zero,
                ReverseWatcherSettleDelay = TimeSpan.Zero,
                PostRevivalPollInterval = TimeSpan.FromMilliseconds(10),
                PostRevivalPollTimeout = TimeSpan.FromMilliseconds(50),
                ConsecutiveTimeoutsForRepairAttention = 2
            });
        orchestrator.DeviceRepairAttentionNeeded += (d, h) => alerts.Add((d, h));

        await orchestrator.StartAsync();

        // 1st timeout: tracked, not yet alerting
        var r1 = await orchestrator.TriggerManualReconnectAsync();
        Assert.Equal(ManualReconnectOutcome.Triggered, r1.Outcome);
        Assert.Empty(alerts);
        var h1 = CompanionPresentationBuilder.GetDeviceHealth(orchestrator.GetSnapshot(), Address);
        Assert.NotNull(h1);
        Assert.Equal(1, h1!.ConsecutiveTimeouts);
        Assert.False(h1.NeedsRepairAttention);

        // 2nd consecutive timeout: raises attention alert exactly once
        var r2 = await orchestrator.TriggerManualReconnectAsync();
        Assert.Equal(ManualReconnectOutcome.Triggered, r2.Outcome);
        Assert.Single(alerts);
        Assert.True(alerts[0].Health.NeedsRepairAttention);
        Assert.Equal(2, alerts[0].Health.ConsecutiveTimeouts);

        // 3rd consecutive timeout: increments count without firing duplicate notification
        await orchestrator.TriggerManualReconnectAsync();
        Assert.Single(alerts);
        Assert.Equal(3, CompanionPresentationBuilder.GetDeviceHealth(orchestrator.GetSnapshot(), Address)!.ConsecutiveTimeouts);

        // Once device returns Online, failure tracking resets completely
        inspector.Current = [online];
        await orchestrator.RefreshAsync(waitForGate: true);
        Assert.Null(CompanionPresentationBuilder.GetDeviceHealth(orchestrator.GetSnapshot(), Address));
    }

    [Fact]
    public async Task ManualReconnectReturnsStructuredOutcomesAcrossStates()
    {
        const string aepId = "BluetoothLE#BluetoothLE04:7f:0e:00:03:44-a1:b2:c3:d4:e5:f6";
        var online = new PairedDevice(Address, aepId, "BT Devices",
            [Service(Apple, true, 0), Service(DeviceFingerprintMatcher.HidService, true, 0), Hid(true, 0)]);
        var unhealthy = new PairedDevice(Address, aepId, "BT Devices",
            [Service(Apple, true, 0), Service(DeviceFingerprintMatcher.HidService, true, 10), Hid(false, 45)]);

        var inspector = new FakeInspector();
        var adapterInspector = new FakeAdapterInspector(
            new BluetoothAdapterStatus(BluetoothRadioAvailability.RadioOff, "ASUS USB-BT500", "AABBCCDDEEFF", true, true));

        using var orchestrator = new CompanionOrchestrator(
            new CompanionConfig { AutoReconnectEnabled = true },
            inspector,
            new FakeWatcher(),
            new FakeBeacon(),
            new FakeWorkerRunner(),
            _ => { },
            saveConfig: _ => { },
            adapterInspector: adapterInspector);

        await orchestrator.StartAsync();
        Assert.Equal(ManualReconnectOutcome.BluetoothUnavailable, (await orchestrator.TriggerManualReconnectAsync()).Outcome);

        adapterInspector.Current = new BluetoothAdapterStatus(BluetoothRadioAvailability.Available, "ASUS USB-BT500", "AABBCCDDEEFF", true, true);
        Assert.Equal(ManualReconnectOutcome.NoEligibleDevice, (await orchestrator.TriggerManualReconnectAsync()).Outcome);

        inspector.Current = [unhealthy];
        var unhealthyResult = await orchestrator.TriggerManualReconnectAsync();
        Assert.Equal(ManualReconnectOutcome.UnhealthyNeedsNodeRestart, unhealthyResult.Outcome);
        Assert.Equal("BT Devices", unhealthyResult.DeviceDisplayName);

        inspector.Current = [online];
        var onlineResult = await orchestrator.TriggerManualReconnectAsync();
        Assert.Equal(ManualReconnectOutcome.AlreadyOnline, onlineResult.Outcome);
        Assert.Equal(1, onlineResult.TargetCount);
    }

    [Fact]
    public async Task BluetoothRadioToggleStopsAndAutomaticallyResumesWatcherAndBeacon()
    {
        const string aepId = "BluetoothLE#BluetoothLE04:7f:0e:00:03:44-a1:b2:c3:d4:e5:f6";
        var needsRevival = new PairedDevice(Address, aepId, "BT Devices",
            [Service(Apple, true, 0), Service(DeviceFingerprintMatcher.HidService)]);

        var inspector = new FakeInspector(needsRevival);
        var watcher = new FakeWatcher();
        var beacon = new FakeBeacon();
        var adapterInspector = new FakeAdapterInspector(
            new BluetoothAdapterStatus(BluetoothRadioAvailability.RadioOff, "ASUS USB-BT500", "AABBCCDDEEFF", true, true));

        using var orchestrator = new CompanionOrchestrator(
            new CompanionConfig { AutoReconnectEnabled = true },
            inspector,
            watcher,
            beacon,
            new FakeWorkerRunner(),
            _ => { },
            saveConfig: _ => { },
            adapterInspector: adapterInspector);

        await orchestrator.StartAsync();
        Assert.False(watcher.IsRunning);
        Assert.False(beacon.IsAdvertising);

        // Turn radio ON with Peripheral Role support -> watcher & beacon resume automatically
        adapterInspector.Current = new BluetoothAdapterStatus(BluetoothRadioAvailability.Available, "ASUS USB-BT500", "AABBCCDDEEFF", true, true);
        adapterInspector.RaiseRadioStateChanged();
        for (int i = 0; i < 50 && (!watcher.IsRunning || !beacon.IsAdvertising); i++)
            await Task.Delay(20);
        Assert.True(watcher.IsRunning);
        Assert.True(beacon.IsAdvertising);

        // Adapter without Peripheral Role -> keeps watcher running, stops Reverse-BLE beacon
        adapterInspector.Current = new BluetoothAdapterStatus(BluetoothRadioAvailability.Available, "Legacy BT 4.0", "AABBCCDDEEFF", true, false);
        adapterInspector.RaiseRadioStateChanged();
        for (int i = 0; i < 50 && beacon.IsAdvertising; i++)
            await Task.Delay(20);
        Assert.True(watcher.IsRunning);
        Assert.False(beacon.IsAdvertising);

        // Turn radio OFF again -> stops watcher cleanly
        adapterInspector.Current = new BluetoothAdapterStatus(BluetoothRadioAvailability.RadioOff, "Legacy BT 4.0", "AABBCCDDEEFF", true, false);
        adapterInspector.RaiseRadioStateChanged();
        for (int i = 0; i < 50 && watcher.IsRunning; i++)
            await Task.Delay(20);
        Assert.False(watcher.IsRunning);
        Assert.False(beacon.IsAdvertising);
    }

    [Fact]
    public void PresentationBuilderHandlesZeroDevicesAdapterStatesAndTooltipBounds()
    {
        var config = new CompanionConfig { AutoReconnectEnabled = true };
        var availableWithPeripheral = new BluetoothAdapterStatus(
            BluetoothRadioAvailability.Available, "ASUS USB-BT500", "AABBCCDDEEFF", true, true);
        using var _zhScope = AppLocalization.UseOverride(AppLanguageMode.ZhHans);
        var availableForwardOnly = new BluetoothAdapterStatus(
            BluetoothRadioAvailability.Available, "Generic BT", "AABBCCDDEEFF", true, false);
        var radioOff = new BluetoothAdapterStatus(
            BluetoothRadioAvailability.RadioOff, "ASUS USB-BT500", "AABBCCDDEEFF", true, true);

        var emptyPres = CompanionPresentationBuilder.Build(
            new CompanionSnapshot(true, false, false, 0, [], availableWithPeripheral), config);
        Assert.Equal(CompanionVisualSeverity.Idle, emptyPres.Severity);
        Assert.Contains("未检测到已配对", emptyPres.Headline);
        Assert.True(emptyPres.TrayTooltip.Length <= CompanionPresentationBuilder.MaxTrayTooltipLength);

        var offPres = CompanionPresentationBuilder.Build(
            new CompanionSnapshot(true, false, false, 0, [], radioOff), config);
        Assert.Equal(CompanionVisualSeverity.Error, offPres.Severity);
        Assert.Contains("蓝牙已关闭", offPres.Headline);

        var phone = Device("iPhone", Service(Apple, true, 0), Service(DeviceFingerprintMatcher.HidService));
        var forwardOnlyPres = CompanionPresentationBuilder.Build(
            new CompanionSnapshot(true, false, false, 0, [phone], availableForwardOnly), config);
        Assert.Equal(CompanionVisualSeverity.Listening, forwardOnlyPres.Severity);
        Assert.Contains("仅前向监听", forwardOnlyPres.Headline);

        var attentionHealth = new Dictionary<string, DeviceRevivalHealth>(StringComparer.OrdinalIgnoreCase)
        {
            [Address] = new(2, 2, DateTimeOffset.UtcNow, "WinRT stage timed out", NeedsRepairAttention: true)
        };
        var repairPres = CompanionPresentationBuilder.Build(
            new CompanionSnapshot(true, false, true, 0, [phone], availableWithPeripheral, attentionHealth), config);
        Assert.Equal(CompanionVisualSeverity.Warning, repairPres.Severity);
        Assert.True(repairPres.HasRepairAttentionDevices);
        Assert.Contains("双端", repairPres.Headline);
        Assert.True(repairPres.TrayTooltip.Length <= CompanionPresentationBuilder.MaxTrayTooltipLength);

        // Tooltip truncation safety
        string truncated = CompanionPresentationBuilder.TruncateTooltip(new string('A', 100));
        Assert.Equal(CompanionPresentationBuilder.MaxTrayTooltipLength, truncated.Length);
    }

    [Fact]
    public void AppLocalizationSwitchesOpenHelperBetweenZhHansAndEnglishCleanly()
    {
        Assert.Equal(AppLanguageMode.ZhHans, AppLocalization.ResolveEffectiveLanguage(AppLanguageMode.System, "zh-CN"));
        Assert.Equal(AppLanguageMode.ZhHans, AppLocalization.ResolveEffectiveLanguage(AppLanguageMode.System, "zh-Hans-SG"));
        Assert.Equal(AppLanguageMode.En, AppLocalization.ResolveEffectiveLanguage(AppLanguageMode.System, "en-US"));
        Assert.Equal(AppLanguageMode.En, AppLocalization.ResolveEffectiveLanguage(AppLanguageMode.System, "ja-JP"));
        Assert.Equal(AppLanguageMode.En, AppLocalization.ResolveEffectiveLanguage(AppLanguageMode.En, "zh-CN"));
        Assert.Equal(AppLanguageMode.ZhHans, AppLocalization.ResolveEffectiveLanguage(AppLanguageMode.ZhHans, "en-US"));

        var config = new CompanionConfig();
        Assert.Equal("system", config.Language);

        var radioOff = new BluetoothAdapterStatus(
            BluetoothRadioAvailability.RadioOff, "ASUS USB-BT500", "AABBCCDDEEFF", true, true);
        var snapshot = new CompanionSnapshot(true, false, false, 0, [], radioOff);

        using (AppLocalization.UseOverride(AppLanguageMode.En))
        {
            var enPres = CompanionPresentationBuilder.Build(snapshot, config);
            Assert.Equal("Windows Bluetooth Is Off", enPres.Headline);
            Assert.Contains("BT Devices Helper", enPres.TrayTooltip);
            Assert.True(enPres.TrayTooltip.Length <= CompanionPresentationBuilder.MaxTrayTooltipLength);
        }

        using (AppLocalization.UseOverride(AppLanguageMode.ZhHans))
        {
            var zhPres = CompanionPresentationBuilder.Build(snapshot, config);
            Assert.Equal("Windows 蓝牙已关闭", zhPres.Headline);
            Assert.Contains("BT 外设助手", zhPres.TrayTooltip);
        }
    }

    [Fact]
    public void DiagnosticReportBuilderIncludesAdapterDevicesHealthAndTailLogs()
    {
        string logPath = Path.Combine(Path.GetTempPath(), $"companion-log-{Guid.NewGuid():N}.log");
        try
        {
            var logger = new RollingFileLogger(logPath);
            logger.Write("line-1");
            logger.Write("line-2");
            logger.Write("line-3");
            var tail = logger.ReadTailLines(2);
            Assert.Equal(2, tail.Count);
            Assert.Contains("line-2", tail[0]);
            Assert.Contains("line-3", tail[1]);

            var phone = Device("iPhone", Service(Apple, true, 0), Service(DeviceFingerprintMatcher.HidService, true, 10));
            var snapshot = new CompanionSnapshot(
                AutoReconnectEnabled: true,
                IsReviving: false,
                IsBeaconAdvertising: false,
                OnlineDeviceCount: 0,
                Devices: [phone],
                AdapterStatus: new BluetoothAdapterStatus(BluetoothRadioAvailability.Available, "ASUS USB-BT500", "AABBCCDDEEFF", true, true));

            string report = DiagnosticReportBuilder.Build(snapshot, new CompanionConfig(), "1.0.0", "Windows 11", tail);
            Assert.Contains("BT 外设助手", report);
            Assert.Contains("ASUS USB-BT500", report);
            Assert.Contains("PeripheralRole=True", report);
            Assert.Contains("problem=10", report);
            Assert.Contains("line-3", report);
        }
        finally
        {
            if (File.Exists(logPath)) File.Delete(logPath);
        }
    }

    [Fact]
    public async Task ReverseBeaconRevivalStillLaunchesWorkerWhenWatcherPauseTimesOut()
    {
        const string aepId = "BluetoothLE#BluetoothLE04:7f:0e:00:03:44-a1:b2:c3:d4:e5:f6";
        var needsRevival = new PairedDevice(Address, aepId, "BT Devices",
            [Service(Apple, true, 0), Service(DeviceFingerprintMatcher.HidService)]);
        var online = new PairedDevice(Address, aepId, "BT Devices",
            [Service(Apple, true, 0), Service(DeviceFingerprintMatcher.HidService, true, 0), Hid(true, 0)]);

        var inspector = new FakeInspector(needsRevival);
        var watcher = new FakeWatcher
        {
            PauseHandler = (_, _) => throw new TimeoutException("BLE watcher did not stop: Stopping")
        };
        var beacon = new FakeBeacon();
        var workerStarted = new TaskCompletionSource<string>(TaskCreationOptions.RunContinuationsAsynchronously);
        var worker = new FakeWorkerRunner
        {
            Handler = (deviceId, _) =>
            {
                workerStarted.TrySetResult(deviceId);
                inspector.Current = [online];
                return Task.FromResult(new RevivalWorkerResult(RevivalWorkerOutcome.Succeeded, 0));
            }
        };

        using var orchestrator = new CompanionOrchestrator(
            new CompanionConfig { AutoReconnectEnabled = true },
            inspector,
            watcher,
            beacon,
            worker,
            _ => { },
            saveConfig: _ => { },
            options: new CompanionOrchestratorOptions
            {
                ForwardDelayWhenBeaconActive = TimeSpan.Zero,
                ForwardWatcherSettleDelay = TimeSpan.Zero,
                ReverseWatcherSettleDelay = TimeSpan.Zero,
                PostRevivalPollInterval = TimeSpan.FromMilliseconds(10),
                PostRevivalPollTimeout = TimeSpan.FromMilliseconds(100)
            });

        await orchestrator.StartAsync();
        beacon.RaiseTrigger(aepId);

        string revivedId = await workerStarted.Task.WaitAsync(TimeSpan.FromSeconds(2));
        Assert.Equal(aepId, revivedId);

        for (int i = 0; i < 50 && orchestrator.GetSnapshot().OnlineDeviceCount != 1; i++)
            await Task.Delay(20);
        Assert.Equal(1, orchestrator.GetSnapshot().OnlineDeviceCount);
    }

    private sealed class FakeInspector(params PairedDevice[] initial) : IPnpDeviceInspector
    {
        public IReadOnlyList<PairedDevice> Current { get; set; } = initial;
        public Task<IReadOnlyList<PairedDevice>> InspectAsync(CancellationToken cancellationToken = default) =>
            Task.FromResult(Current);
    }

    private sealed class FakeAdapterInspector(BluetoothAdapterStatus initial) : IBluetoothAdapterInspector
    {
        public event Action? RadioStateChanged;
        public BluetoothAdapterStatus Current { get; set; } = initial;
        public Task<BluetoothAdapterStatus> InspectAsync(CancellationToken cancellationToken = default) =>
            Task.FromResult(Current);
        public void RaiseRadioStateChanged() => RadioStateChanged?.Invoke();
        public void Dispose() { }
    }

    private sealed class FakeWatcher : IBleWatcherController
    {
        public event Action<string>? HidAdvertisement;
        public event Action<string>? StoppedWithError;
        public bool IsRunning { get; private set; }
        public int StartCallCount { get; private set; }
        public string StatusDescription => IsRunning ? "Started" : "Stopped";

        public Func<TimeSpan, CancellationToken, Task>? PauseHandler { get; set; }

        public Task StartAsync(CancellationToken cancellationToken = default)
        {
            StartCallCount++;
            IsRunning = true;
            return Task.CompletedTask;
        }
        public Task PauseAsync(TimeSpan settleDelay, CancellationToken cancellationToken = default)
        {
            if (PauseHandler is not null)
                return PauseHandler(settleDelay, cancellationToken);
            IsRunning = false;
            return Task.CompletedTask;
        }
        public void Stop() => IsRunning = false;
        public void RaiseAdvertisement(string address) => HidAdvertisement?.Invoke(address);
        public void RaiseError(string error) => StoppedWithError?.Invoke(error);
        public void Dispose() => IsRunning = false;
    }

    private sealed class FakeBeacon : IReverseBeaconController
    {
        public event Action<string>? TriggerReceived;
        public bool IsAdvertising { get; private set; }

        public Task<bool> StartAdvertisingAsync(CancellationToken cancellationToken = default) { IsAdvertising = true; return Task.FromResult(true); }
        public Task StopAdvertisingAsync(string reason, CancellationToken cancellationToken = default) { IsAdvertising = false; return Task.CompletedTask; }
        public void RaiseTrigger(string sessionDeviceId) => TriggerReceived?.Invoke(sessionDeviceId);
        public void Dispose() => IsAdvertising = false;
    }

    private sealed class FakeWorkerRunner : IRevivalWorkerRunner
    {
        public Func<string, CancellationToken, Task<RevivalWorkerResult>> Handler { get; set; } =
            (_, _) => Task.FromResult(new RevivalWorkerResult(RevivalWorkerOutcome.Succeeded, 0));

        public Task<RevivalWorkerResult> RunAsync(string deviceId, TimeSpan timeout, CancellationToken cancellationToken = default) =>
            Handler(deviceId, cancellationToken);

        public void Dispose() { }
    }
}
