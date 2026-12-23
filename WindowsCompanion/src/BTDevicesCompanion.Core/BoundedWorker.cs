namespace BTDevicesCompanion.Core;

public static class BoundedWorker
{
    public static async Task<T> RunAsync<T>(Func<Task<T>> work, TimeSpan budget, Action<Exception> reportLateFailure)
    {
        Task<T> worker = Task.Run(work);
        _ = ObserveAsync(worker, reportLateFailure);
        return await worker.WaitAsync(budget).ConfigureAwait(false);
    }

    private static async Task ObserveAsync<T>(Task<T> worker, Action<Exception> reportLateFailure)
    {
        try { await worker.ConfigureAwait(false); }
        catch (Exception ex) { reportLateFailure(ex); }
    }
}
