using BTDevicesCompanion.Core;
using Windows.Devices.Bluetooth;
using Windows.Devices.Bluetooth.GenericAttributeProfile;
using Windows.Storage.Streams;

namespace BTDevicesCompanion;

internal sealed class ReverseBleBeaconServer : IReverseBeaconController
{
    public static readonly Guid BeaconServiceUuid = Guid.Parse(DeviceFingerprintMatcher.BeaconService);
    public static readonly Guid TriggerCharacteristicUuid = Guid.Parse(DeviceFingerprintMatcher.BeaconTriggerCharacteristic);

    private readonly RollingFileLogger logger;
    private readonly SemaphoreSlim gate = new(1, 1);
    private readonly BeaconAdvertisingState advertisingState = new();
    private GattServiceProvider? provider;
    private GattLocalCharacteristic? triggerCharacteristic;
    private string? lastUnavailableReason;
    private int disposed;

    public event Action<string>? TriggerReceived;

    public ReverseBleBeaconServer(RollingFileLogger logger) => this.logger = logger;

    public bool IsAdvertising => Volatile.Read(ref disposed) == 0 && advertisingState.IsActive;

    public async Task<bool> StartAdvertisingAsync(CancellationToken cancellationToken = default)
    {
        if (Volatile.Read(ref disposed) != 0) return false;
        await gate.WaitAsync(cancellationToken).ConfigureAwait(false);
        try
        {
            if (Volatile.Read(ref disposed) != 0) return false;
            if (advertisingState.IsActive) return true;
            if (!await EnsureInitializedLockedAsync(cancellationToken).ConfigureAwait(false)) return false;

            var advParams = new GattServiceProviderAdvertisingParameters
            {
                IsDiscoverable = true,
                IsConnectable = true
            };
            try
            {
                advertisingState.MarkStartRequested();
                provider!.StartAdvertising(advParams);
                lastUnavailableReason = null;
                logger.Write($"Reverse-BLE beacon advertising started: service={BeaconServiceUuid} char={TriggerCharacteristicUuid} status={provider.AdvertisementStatus}");
                return true;
            }
            catch (Exception ex)
            {
                advertisingState.MarkStartFailed();
                logger.Write($"Reverse-BLE beacon StartAdvertising failed: {ex}");
                ResetProviderLocked();
                return false;
            }
        }
        finally
        {
            gate.Release();
        }
    }

    public async Task StopAdvertisingAsync(string reason, CancellationToken cancellationToken = default)
    {
        if (!advertisingState.IsActive && !advertisingState.IsObservedStarted) return;
        await gate.WaitAsync(cancellationToken).ConfigureAwait(false);
        try
        {
            StopAdvertisingLocked(reason);
        }
        finally
        {
            gate.Release();
        }
    }

    private async Task<bool> EnsureInitializedLockedAsync(CancellationToken cancellationToken)
    {
        if (provider is not null && triggerCharacteristic is not null) return true;

        var adapter = await BluetoothAdapter.GetDefaultAsync().AsTask(cancellationToken).ConfigureAwait(false);
        if (adapter is null)
        {
            LogUnavailableOnce("no default Bluetooth adapter");
            return false;
        }
        if (!adapter.IsPeripheralRoleSupported)
        {
            LogUnavailableOnce($"adapter {adapter.BluetoothAddress:X12} does not support BLE peripheral role");
            return false;
        }

        var providerResult = await GattServiceProvider.CreateAsync(BeaconServiceUuid)
            .AsTask(cancellationToken)
            .ConfigureAwait(false);
        if (providerResult.Error != BluetoothError.Success || providerResult.ServiceProvider is null)
        {
            LogUnavailableOnce($"GattServiceProvider.CreateAsync failed: {providerResult.Error}");
            return false;
        }

        var createdProvider = providerResult.ServiceProvider;
        var charParams = new GattLocalCharacteristicParameters
        {
            CharacteristicProperties = GattCharacteristicProperties.Read,
            ReadProtectionLevel = GattProtectionLevel.Plain
        };
        var charResult = await createdProvider.Service
            .CreateCharacteristicAsync(TriggerCharacteristicUuid, charParams)
            .AsTask(cancellationToken)
            .ConfigureAwait(false);
        if (charResult.Error != BluetoothError.Success || charResult.Characteristic is null)
        {
            LogUnavailableOnce($"CreateCharacteristicAsync failed: {charResult.Error}");
            return false;
        }

        provider = createdProvider;
        triggerCharacteristic = charResult.Characteristic;
        provider.AdvertisementStatusChanged += OnAdvertisementStatusChanged;
        triggerCharacteristic.ReadRequested += OnReadRequested;
        lastUnavailableReason = null;
        logger.Write($"Reverse-BLE beacon initialized: adapter={adapter.BluetoothAddress:X12} service={BeaconServiceUuid} char={TriggerCharacteristicUuid}");
        return true;
    }

    private void LogUnavailableOnce(string reason)
    {
        if (string.Equals(lastUnavailableReason, reason, StringComparison.Ordinal)) return;
        lastUnavailableReason = reason;
        logger.Write($"Reverse-BLE beacon unavailable: {reason}");
    }

    private void StopAdvertisingLocked(string reason)
    {
        if (!advertisingState.MarkStopRequested()) return;
        var current = provider;
        if (current is null) return;
        try
        {
            current.StopAdvertising();
            // Build 22000 keeps reporting Started on AdvertisementStatus after StopAdvertising;
            // BeaconAdvertisingState tracks our desired advertising state instead.
            logger.Write($"Reverse-BLE beacon advertising stopped: reason={reason} winrtStatus={current.AdvertisementStatus}");
        }
        catch (Exception ex)
        {
            logger.Write($"Reverse-BLE beacon StopAdvertising failed (reason={reason}): {ex.Message}");
        }
    }

    private void ResetProviderLocked()
    {
        advertisingState.Reset();
        if (triggerCharacteristic is not null)
        {
            triggerCharacteristic.ReadRequested -= OnReadRequested;
            triggerCharacteristic = null;
        }
        if (provider is not null)
        {
            provider.AdvertisementStatusChanged -= OnAdvertisementStatusChanged;
            try { provider.StopAdvertising(); }
            catch { }
            provider = null;
        }
    }

    private void OnAdvertisementStatusChanged(
        GattServiceProvider sender,
        GattServiceProviderAdvertisementStatusChangedEventArgs args)
    {
        var observation = args.Status switch
        {
            GattServiceProviderAdvertisementStatus.Started => BeaconStatusObservation.Started,
            GattServiceProviderAdvertisementStatus.Stopped => BeaconStatusObservation.Stopped,
            GattServiceProviderAdvertisementStatus.Aborted => BeaconStatusObservation.Aborted,
            _ => BeaconStatusObservation.Created
        };
        advertisingState.OnStatusChanged(observation, args.Error != BluetoothError.Success);
        logger.Write($"Reverse-BLE beacon status changed: status={args.Status} error={args.Error} active={advertisingState.IsActive}");
    }

    private async void OnReadRequested(GattLocalCharacteristic sender, GattReadRequestedEventArgs args)
    {
        string? triggeredSessionDeviceId = null;
        var deferral = args.GetDeferral();
        try
        {
            string sessionDeviceId = string.Empty;
            string sessionMeta;
            try
            {
                var session = args.Session;
                sessionDeviceId = session?.DeviceId?.Id ?? string.Empty;
                sessionMeta = $"isLe={session?.DeviceId?.IsLowEnergyDevice} sessionStatus={session?.SessionStatus}";
            }
            catch (Exception ex)
            {
                sessionMeta = $"sessionInfoError={ex.Message}";
            }

            var request = await args.GetRequestAsync().AsTask().ConfigureAwait(false);
            if (request is null)
            {
                logger.Write($"Reverse-BLE ReadRequested: request=null sessionDeviceId={sessionDeviceId} {sessionMeta}");
                return;
            }

            using var writer = new DataWriter();
            writer.WriteByte(0x01);
            request.RespondWithValue(writer.DetachBuffer());
            logger.Write($"Reverse-BLE ReadRequested: responded=0x01 sessionDeviceId={sessionDeviceId} {sessionMeta}");
            triggeredSessionDeviceId = sessionDeviceId;
        }
        catch (Exception ex)
        {
            logger.Write($"Reverse-BLE ReadRequested failed: {ex}");
        }
        finally
        {
            deferral.Complete();
        }

        if (triggeredSessionDeviceId is not null && Volatile.Read(ref disposed) == 0)
            TriggerReceived?.Invoke(triggeredSessionDeviceId);
    }

    public void Dispose()
    {
        if (Interlocked.Exchange(ref disposed, 1) != 0) return;
        if (gate.Wait(TimeSpan.FromSeconds(1)))
        {
            try
            {
                StopAdvertisingLocked("dispose");
                ResetProviderLocked();
            }
            finally
            {
                gate.Release();
                gate.Dispose();
            }
        }
        else
        {
            var current = provider;
            var currentChar = triggerCharacteristic;
            advertisingState.Reset();
            if (currentChar is not null) currentChar.ReadRequested -= OnReadRequested;
            if (current is not null)
            {
                current.AdvertisementStatusChanged -= OnAdvertisementStatusChanged;
                try { current.StopAdvertising(); }
                catch { }
            }
        }
    }
}
