using BTDevicesCompanion.Core;
using Windows.Devices.Bluetooth;
using Windows.Devices.Enumeration;
using Windows.Devices.Radios;

namespace BTDevicesCompanion;

internal sealed class WinRtBluetoothAdapterInspector : IBluetoothAdapterInspector
{
    private readonly RollingFileLogger logger;
    private readonly object radioGate = new();
    private Radio? trackedRadio;
    private bool disposed;

    public event Action? RadioStateChanged;

    public WinRtBluetoothAdapterInspector(RollingFileLogger logger) => this.logger = logger;

    public async Task<BluetoothAdapterStatus> InspectAsync(CancellationToken cancellationToken = default)
    {
        cancellationToken.ThrowIfCancellationRequested();
        var adapter = await BluetoothAdapter.GetDefaultAsync().AsTask(cancellationToken).ConfigureAwait(false);
        if (adapter is null)
        {
            UpdateTrackedRadio(null);
            return new BluetoothAdapterStatus(
                BluetoothRadioAvailability.NoAdapter,
                AdapterName: null,
                BluetoothAddress: null,
                IsLowEnergySupported: false,
                IsPeripheralRoleSupported: false,
                Detail: "BluetoothAdapter.GetDefaultAsync() returned null");
        }

        string address = adapter.BluetoothAddress.ToString("X12");
        string? friendlyName = null;
        try
        {
            var info = await DeviceInformation.CreateFromIdAsync(adapter.DeviceId)
                .AsTask(cancellationToken)
                .ConfigureAwait(false);
            if (!string.IsNullOrWhiteSpace(info?.Name))
                friendlyName = info.Name;
        }
        catch (Exception ex)
        {
            logger.Write($"Bluetooth adapter friendly name lookup skipped: {ex.Message}");
        }

        Radio? radio = null;
        try
        {
            radio = await adapter.GetRadioAsync().AsTask(cancellationToken).ConfigureAwait(false);
        }
        catch (Exception ex)
        {
            logger.Write($"Bluetooth radio state query failed: {ex.Message}");
        }

        UpdateTrackedRadio(radio);

        if (string.IsNullOrWhiteSpace(friendlyName) && !string.IsNullOrWhiteSpace(radio?.Name))
            friendlyName = radio.Name;

        if (!adapter.IsLowEnergySupported)
        {
            return new BluetoothAdapterStatus(
                BluetoothRadioAvailability.UnsupportedLowEnergy,
                friendlyName,
                address,
                IsLowEnergySupported: false,
                IsPeripheralRoleSupported: false,
                Detail: "Adapter reports IsLowEnergySupported=false");
        }

        if (radio is not null && radio.State is RadioState.Off or RadioState.Disabled)
        {
            return new BluetoothAdapterStatus(
                BluetoothRadioAvailability.RadioOff,
                friendlyName,
                address,
                IsLowEnergySupported: true,
                IsPeripheralRoleSupported: adapter.IsPeripheralRoleSupported,
                Detail: $"RadioState={radio.State}");
        }

        return new BluetoothAdapterStatus(
            BluetoothRadioAvailability.Available,
            friendlyName,
            address,
            IsLowEnergySupported: true,
            IsPeripheralRoleSupported: adapter.IsPeripheralRoleSupported,
            Detail: radio is not null ? $"RadioState={radio.State}" : null);
    }

    private void UpdateTrackedRadio(Radio? next)
    {
        lock (radioGate)
        {
            if (disposed) return;
            if (ReferenceEquals(trackedRadio, next)) return;
            if (trackedRadio is not null)
                trackedRadio.StateChanged -= OnNativeRadioStateChanged;
            trackedRadio = next;
            if (trackedRadio is not null)
                trackedRadio.StateChanged += OnNativeRadioStateChanged;
        }
    }

    private void OnNativeRadioStateChanged(Radio sender, object args)
    {
        if (disposed) return;
        logger.Write($"Bluetooth radio state changed: name={sender.Name} state={sender.State}");
        RadioStateChanged?.Invoke();
    }

    public void Dispose()
    {
        lock (radioGate)
        {
            if (disposed) return;
            disposed = true;
            if (trackedRadio is not null)
            {
                trackedRadio.StateChanged -= OnNativeRadioStateChanged;
                trackedRadio = null;
            }
        }
    }
}
