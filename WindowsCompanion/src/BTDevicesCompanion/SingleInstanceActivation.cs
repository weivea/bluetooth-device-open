namespace BTDevicesCompanion;

internal sealed class SingleInstanceActivation : IDisposable
{
    public const string MutexName = @"Local\BTDevicesCompanion_SingleInstance";
    private const string ActivationEventName = @"Local\BTDevicesCompanion_Activate";

    private readonly EventWaitHandle activationEvent;
    private RegisteredWaitHandle? registration;
    private int disposed;

    public SingleInstanceActivation()
    {
        activationEvent = new EventWaitHandle(false, EventResetMode.AutoReset, ActivationEventName);
    }

    public static bool TrySignalExistingInstance()
    {
        try
        {
            using var existing = EventWaitHandle.OpenExisting(ActivationEventName);
            return existing.Set();
        }
        catch
        {
            return false;
        }
    }

    public void StartListening(Action onActivate)
    {
        if (Volatile.Read(ref disposed) != 0) return;
        registration = ThreadPool.RegisterWaitForSingleObject(
            activationEvent,
            (_, timedOut) =>
            {
                if (!timedOut && Volatile.Read(ref disposed) == 0)
                    onActivate();
            },
            state: null,
            millisecondsTimeOutInterval: Timeout.Infinite,
            executeOnlyOnce: false);
    }

    public void Dispose()
    {
        if (Interlocked.Exchange(ref disposed, 1) != 0) return;
        try { registration?.Unregister(null); }
        catch { }
        activationEvent.Dispose();
    }
}
