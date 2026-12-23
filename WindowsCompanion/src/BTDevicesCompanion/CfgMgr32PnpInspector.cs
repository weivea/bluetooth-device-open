using System.Runtime.InteropServices;
using System.Text.RegularExpressions;
using BTDevicesCompanion.Core;
using Windows.Devices.Bluetooth;
using Windows.Devices.Enumeration;

namespace BTDevicesCompanion;

internal sealed partial class CfgMgr32PnpInspector : IPnpDeviceInspector
{
    private const uint FilterPresent = 0x100;
    private const uint LocatePhantom = 1;
    private const uint NoSuchDevNode = 0x0d;
    private const uint BufferSmall = 0x1a;
    private const uint NoSuchValue = 0x25;
    private const string AddressProperty = "System.Devices.Aep.DeviceAddress";

    [DllImport("cfgmgr32.dll", CharSet = CharSet.Unicode, EntryPoint = "CM_Get_Device_ID_List_SizeW")]
    private static extern uint GetListSize(out uint length, string? filter, uint flags);
    [DllImport("cfgmgr32.dll", CharSet = CharSet.Unicode, EntryPoint = "CM_Get_Device_ID_ListW")]
    private static extern uint GetList(string? filter, [Out] char[] buffer, uint length, uint flags);
    [DllImport("cfgmgr32.dll", CharSet = CharSet.Unicode, EntryPoint = "CM_Locate_DevNodeW")]
    private static extern uint Locate(out uint devInst, string id, uint flags);
    [DllImport("cfgmgr32.dll", EntryPoint = "CM_Get_DevNode_Status")]
    private static extern uint GetStatus(out uint status, out uint problem, uint devInst, uint flags);
    [StructLayout(LayoutKind.Sequential)]
    private struct DevPropKey
    {
        public Guid FormatId;
        public uint PropertyId;
    }
    [DllImport("cfgmgr32.dll", CharSet = CharSet.Unicode, EntryPoint = "CM_Get_DevNode_PropertyW")]
    private static extern uint GetProperty(uint devInst, ref DevPropKey key, out uint propertyType,
        out uint value, ref uint size, uint flags);

    [GeneratedRegex(@"^(?:BTHLEDEVICE|HID)\\\{[0-9A-F-]+\}_([0-9A-F]{12})(?:[&\\]|$)", RegexOptions.IgnoreCase)]
    private static partial Regex ChildAddressRegex();

    [GeneratedRegex(@"^BTHLE\\DEV_([0-9A-F]{12})\\", RegexOptions.IgnoreCase)]
    private static partial Regex ParentAddressRegex();

    private static string[] GetIds(uint flags)
    {
        while (true)
        {
            Check(GetListSize(out uint size, null, flags), "CM_Get_Device_ID_List_Size");
            var buffer = new char[size];
            uint result = GetList(null, buffer, size, flags);
            if (result == BufferSmall) continue;
            Check(result, "CM_Get_Device_ID_List");
            return new string(buffer).Split('\0', StringSplitOptions.RemoveEmptyEntries);
        }
    }

    private static void Check(uint result, string operation)
    {
        if (result != 0) throw new InvalidOperationException($"{operation} failed: CONFIGRET 0x{result:X}");
    }

    public async Task<IReadOnlyList<PairedDevice>> InspectAsync(CancellationToken cancellationToken = default)
    {
        cancellationToken.ThrowIfCancellationRequested();
        var paired = await DeviceInformation.FindAllAsync(
            BluetoothLEDevice.GetDeviceSelectorFromPairingState(true), new[] { AddressProperty })
            .AsTask(cancellationToken)
            .ConfigureAwait(false);

        return await Task.Run(() =>
        {
            cancellationToken.ThrowIfCancellationRequested();
            var ids = GetIds(0);
            var present = new HashSet<string>(GetIds(FilterPresent), StringComparer.OrdinalIgnoreCase);
            var parentAddresses = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            var children = new Dictionary<string, List<DeviceNode>>(StringComparer.OrdinalIgnoreCase);

            foreach (string id in ids)
            {
                var parentMatch = ParentAddressRegex().Match(id);
                if (parentMatch.Success)
                {
                    parentAddresses.Add(parentMatch.Groups[1].Value.ToUpperInvariant());
                    continue;
                }

                var match = ChildAddressRegex().Match(id);
                if (!match.Success) continue;

                uint locateResult = Locate(out uint devInst, id, LocatePhantom);
                if (locateResult == NoSuchDevNode) continue;
                Check(locateResult, "CM_Locate_DevNode");

                bool isPresent = present.Contains(id);
                uint result = GetStatus(out _, out uint nativeProblem, devInst, 0);
                uint? problem = nativeProblem;
                if (result == NoSuchDevNode && !isPresent)
                {
                    var key = new DevPropKey { FormatId = Guid.Parse("4340a6c5-93fa-4706-972c-7b648008a5a7"), PropertyId = 3 };
                    uint size = sizeof(uint);
                    uint propertyResult = GetProperty(devInst, ref key, out _, out nativeProblem, ref size, 0);
                    if (propertyResult is NoSuchValue or NoSuchDevNode) problem = null;
                    else
                    {
                        Check(propertyResult, "CM_Get_DevNode_Property");
                        problem = nativeProblem;
                    }
                }
                else if (result == NoSuchDevNode)
                {
                    continue;
                }
                else
                {
                    Check(result, "CM_Get_DevNode_Status");
                }

                string address = match.Groups[1].Value.ToUpperInvariant();
                if (!children.TryGetValue(address, out var nodes))
                    children[address] = nodes = [];
                nodes.Add(new DeviceNode(id, isPresent, problem));
            }

            var results = new List<PairedDevice>();
            foreach (var device in paired)
            {
                if (!device.Properties.TryGetValue(AddressProperty, out object? value) || value is not string raw)
                    continue;
                string address = DeviceFingerprintMatcher.NormalizeAddress(raw);
                if (address.Length != 12 || !parentAddresses.Contains(address))
                    continue;
                results.Add(new PairedDevice(address, device.Id, device.Name,
                    children.GetValueOrDefault(address) ?? []));
            }
            return (IReadOnlyList<PairedDevice>)results;
        }, cancellationToken).ConfigureAwait(false);
    }
}
