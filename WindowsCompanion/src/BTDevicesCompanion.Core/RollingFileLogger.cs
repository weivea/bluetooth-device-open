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

    public string LogPath => path;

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

    public IReadOnlyList<string> ReadTailLines(int maxLines = 40)
    {
        if (maxLines <= 0) return [];
        try
        {
            if (!File.Exists(path)) return [];
            using var stream = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite);
            using var reader = new StreamReader(stream);
            var ring = new Queue<string>(maxLines);
            while (reader.ReadLine() is string line)
            {
                if (ring.Count == maxLines) ring.Dequeue();
                ring.Enqueue(line);
            }
            return ring.ToArray();
        }
        catch
        {
            return [];
        }
    }
}
