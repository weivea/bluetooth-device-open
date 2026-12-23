using System.Diagnostics;
using System.Reflection;
using Microsoft.Win32;

namespace BTDevicesCompanion;

internal enum StartupRegistryState
{
    Disabled,
    EnabledCurrentPath,
    EnabledDifferentPath
}

internal static class AppPathsAndStartup
{
    private const string RunKey = @"Software\Microsoft\Windows\CurrentVersion\Run";
    private const string RunName = "BTDevicesCompanion";

    public const string RepositoryUrl = "https://github.com/weivea/bluetooth-device-open";
    public const string ReleasesUrl = "https://github.com/weivea/bluetooth-device-open/releases";

    public static string ResolveExecutablePath()
    {
        string? processPath = Environment.ProcessPath;
        if (!string.IsNullOrWhiteSpace(processPath) &&
            !string.Equals(Path.GetFileNameWithoutExtension(processPath), "dotnet", StringComparison.OrdinalIgnoreCase))
        {
            return processPath;
        }
        return Application.ExecutablePath;
    }

    public static ProcessStartInfo CreateSelfWorkerStartInfo(string deviceId)
    {
        string? processPath = Environment.ProcessPath;
        if (!string.IsNullOrWhiteSpace(processPath) &&
            string.Equals(Path.GetFileNameWithoutExtension(processPath), "dotnet", StringComparison.OrdinalIgnoreCase))
        {
            string entryDll = Environment.GetCommandLineArgs().FirstOrDefault()
                ?? Path.Combine(AppContext.BaseDirectory, "BTDevicesCompanion.dll");
            var dotnetInfo = new ProcessStartInfo(processPath)
            {
                UseShellExecute = false,
                CreateNoWindow = true
            };
            dotnetInfo.ArgumentList.Add(entryDll);
            dotnetInfo.ArgumentList.Add("--revive-id");
            dotnetInfo.ArgumentList.Add(deviceId);
            return dotnetInfo;
        }

        var exeInfo = new ProcessStartInfo(ResolveExecutablePath())
        {
            UseShellExecute = false,
            CreateNoWindow = true
        };
        exeInfo.ArgumentList.Add("--revive-id");
        exeInfo.ArgumentList.Add(deviceId);
        return exeInfo;
    }

    public static StartupRegistryState GetStartupState(out string? registeredValue)
    {
        registeredValue = null;
        try
        {
            using var key = Registry.CurrentUser.OpenSubKey(RunKey);
            if (key?.GetValue(RunName) is not string value || string.IsNullOrWhiteSpace(value))
                return StartupRegistryState.Disabled;
            registeredValue = value;
            string expected = $"\"{ResolveExecutablePath()}\"";
            return string.Equals(value.Trim(), expected, StringComparison.OrdinalIgnoreCase)
                ? StartupRegistryState.EnabledCurrentPath
                : StartupRegistryState.EnabledDifferentPath;
        }
        catch
        {
            return StartupRegistryState.Disabled;
        }
    }

    public static void SetStartupEnabled(bool enabled)
    {
        using var key = Registry.CurrentUser.CreateSubKey(RunKey);
        if (enabled)
            key.SetValue(RunName, $"\"{ResolveExecutablePath()}\"");
        else
            key.DeleteValue(RunName, throwOnMissingValue: false);
    }

    public static string GetAppVersion()
    {
        var assembly = Assembly.GetExecutingAssembly();
        string? info = assembly.GetCustomAttribute<AssemblyInformationalVersionAttribute>()?.InformationalVersion;
        if (!string.IsNullOrWhiteSpace(info))
        {
            int plus = info.IndexOf('+');
            return plus > 0 ? info[..plus] : info;
        }
        return assembly.GetName().Version?.ToString(3) ?? "1.0.0";
    }

    public static void OpenWindowsBluetoothSettings()
    {
        Process.Start(new ProcessStartInfo("ms-settings:bluetooth") { UseShellExecute = true });
    }

    public static void OpenLogFile(string logPath)
    {
        string fullPath = Path.GetFullPath(logPath);
        Directory.CreateDirectory(Path.GetDirectoryName(fullPath)!);
        if (!File.Exists(fullPath))
            File.WriteAllText(fullPath, string.Empty);

        try
        {
            Process.Start(new ProcessStartInfo(fullPath) { UseShellExecute = true });
        }
        catch
        {
            Process.Start(new ProcessStartInfo("notepad.exe", $"\"{fullPath}\"") { UseShellExecute = true });
        }
    }

    public static void OpenFolder(string directoryPath)
    {
        Directory.CreateDirectory(directoryPath);
        Process.Start(new ProcessStartInfo(directoryPath) { UseShellExecute = true });
    }

    public static void OpenUrl(string url)
    {
        Process.Start(new ProcessStartInfo(url) { UseShellExecute = true });
    }
}
