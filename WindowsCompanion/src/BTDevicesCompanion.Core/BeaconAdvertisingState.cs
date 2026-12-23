namespace BTDevicesCompanion.Core;

public enum BeaconStatusObservation
{
    Created,
    Stopped,
    Started,
    Aborted
}

/// Tracks Reverse-BLE GattServiceProvider advertising intent separately from
/// WinRT's transient startup Aborted(Success)->Started(Success) callbacks and
/// Windows 11 Build 22000's stale AdvertisementStatus after StopAdvertising.
public sealed class BeaconAdvertisingState
{
    private readonly object gate = new();
    private bool wantAdvertising;
    private bool observedStarted;

    /// True while advertising has been requested and has not been stopped or aborted with an error.
    public bool IsActive
    {
        get { lock (gate) return wantAdvertising; }
    }

    public bool IsObservedStarted
    {
        get { lock (gate) return observedStarted; }
    }

    public void MarkStartRequested()
    {
        lock (gate)
            wantAdvertising = true;
    }

    public void MarkStartFailed()
    {
        lock (gate)
        {
            wantAdvertising = false;
            observedStarted = false;
        }
    }

    /// Returns true when StopAdvertising should be issued to the underlying provider.
    public bool MarkStopRequested()
    {
        lock (gate)
        {
            bool shouldStop = wantAdvertising || observedStarted;
            wantAdvertising = false;
            observedStarted = false;
            return shouldStop;
        }
    }

    public void Reset()
    {
        lock (gate)
        {
            wantAdvertising = false;
            observedStarted = false;
        }
    }

    /// Records a WinRT AdvertisementStatusChanged callback. Returns true when IsActive changed.
    public bool OnStatusChanged(BeaconStatusObservation status, bool hasError)
    {
        lock (gate)
        {
            bool previousActive = wantAdvertising;
            switch (status)
            {
                case BeaconStatusObservation.Started:
                    observedStarted = wantAdvertising;
                    break;
                case BeaconStatusObservation.Aborted:
                    observedStarted = false;
                    // On Realtek/ASUS USB-BT500, WinRT fires a transient Aborted(Success) right before
                    // Started(Success) on StartAdvertising(). Only clear active intent on a real error.
                    if (hasError)
                        wantAdvertising = false;
                    break;
                case BeaconStatusObservation.Stopped:
                    observedStarted = false;
                    if (hasError)
                        wantAdvertising = false;
                    break;
            }
            return previousActive != wantAdvertising;
        }
    }
}
