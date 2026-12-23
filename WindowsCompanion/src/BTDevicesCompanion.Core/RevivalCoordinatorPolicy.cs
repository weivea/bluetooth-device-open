namespace BTDevicesCompanion.Core;

public enum RevivalTriggerKind
{
    ForwardAdvertisement,
    ReverseBeacon,
    Manual
}

public sealed class RevivalCoordinatorPolicy
{
    private const double SuccessSettleSeconds = 8;
    private const double MaxForwardBackoffSeconds = 60;
    private const double ReverseFailureCooldownSeconds = 2;

    private sealed record Entry(
        DateTimeOffset NextForwardAllowed,
        DateTimeOffset NextReverseAllowed,
        int ForwardFailures,
        bool InFlight);

    private readonly Dictionary<string, Entry> entries = new(StringComparer.OrdinalIgnoreCase);
    private readonly object gate = new();

    public bool TryBegin(
        string address,
        DateTimeOffset now,
        RevivalTriggerKind trigger = RevivalTriggerKind.ForwardAdvertisement)
    {
        lock (gate)
        {
            address = DeviceFingerprintMatcher.NormalizeAddress(address);
            if (entries.TryGetValue(address, out var entry))
            {
                if (entry.InFlight)
                    return false;
                if (trigger == RevivalTriggerKind.ForwardAdvertisement && now < entry.NextForwardAllowed)
                    return false;
                if (trigger == RevivalTriggerKind.ReverseBeacon && now < entry.NextReverseAllowed)
                    return false;
            }
            entries[address] = new Entry(
                entry?.NextForwardAllowed ?? DateTimeOffset.MinValue,
                entry?.NextReverseAllowed ?? DateTimeOffset.MinValue,
                entry?.ForwardFailures ?? 0,
                true);
            return true;
        }
    }

    public void Complete(
        string address,
        DateTimeOffset now,
        bool success,
        RevivalTriggerKind trigger = RevivalTriggerKind.ForwardAdvertisement,
        bool timedOut = false)
    {
        lock (gate)
        {
            address = DeviceFingerprintMatcher.NormalizeAddress(address);
            var existing = entries.GetValueOrDefault(address);
            if (success)
            {
                var next = now.AddSeconds(SuccessSettleSeconds);
                entries[address] = new Entry(next, next, 0, false);
                return;
            }

            if (trigger == RevivalTriggerKind.ForwardAdvertisement)
            {
                int failures = timedOut ? 7 : Math.Min((existing?.ForwardFailures ?? 0) + 1, 7);
                double delay = timedOut
                    ? MaxForwardBackoffSeconds
                    : Math.Min(MaxForwardBackoffSeconds, Math.Pow(2, failures - 1));
                entries[address] = new Entry(
                    now.AddSeconds(delay),
                    existing?.NextReverseAllowed ?? DateTimeOffset.MinValue,
                    failures,
                    false);
                return;
            }

            var nextReverse = trigger == RevivalTriggerKind.ReverseBeacon
                ? now.AddSeconds(ReverseFailureCooldownSeconds)
                : existing?.NextReverseAllowed ?? DateTimeOffset.MinValue;
            entries[address] = new Entry(
                existing?.NextForwardAllowed ?? DateTimeOffset.MinValue,
                nextReverse,
                existing?.ForwardFailures ?? 0,
                false);
        }
    }

    public void Cancel(string address)
    {
        lock (gate)
        {
            address = DeviceFingerprintMatcher.NormalizeAddress(address);
            if (entries.TryGetValue(address, out var existing) && existing.InFlight)
            {
                entries[address] = existing with { InFlight = false };
            }
        }
    }
}
