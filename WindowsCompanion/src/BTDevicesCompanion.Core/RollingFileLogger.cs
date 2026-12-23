namespace BTDevicesCompanion.Core;

public sealed class RollingFileLogger
{
    private readonly object gate = new();
    private readonly string path;
    private readonly long maxBytes;

    public RollingFileLogger(string? path = null, long maxBytes = 1_000_000)
    {
        this.path = path ?? Path.Combine(CompanionConfig.DefaultDirectory, "companion.log");
        this.maxBytes = maxBytes;
    }

    public void Write(string message)
    {
        lock (gate)
        {
            string key = Convert.ToHexString(System.Security.Cryptography.SHA256.HashData(
                System.Text.Encoding.UTF8.GetBytes(Path.GetFullPath(path).ToUpperInvariant())));
            using var mutex = new Mutex(false, "BTDevicesCompanion_Log_" + key);
            try { mutex.WaitOne(); }
            catch (AbandonedMutexException) { }
            try
            {
                Directory.CreateDirectory(Path.GetDirectoryName(Path.GetFullPath(path))!);
                if (File.Exists(path) && new FileInfo(path).Length >= maxBytes)
                    File.Move(path, path + ".1", true);
                File.AppendAllText(path, $"{DateTimeOffset.Now:O} {message}{Environment.NewLine}");
            }
            finally { mutex.ReleaseMutex(); }
        }
    }
}
