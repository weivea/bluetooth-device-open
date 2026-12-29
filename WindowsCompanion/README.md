# BT 外设助手（BT Devices Companion · Windows 蓝牙保活助手）

**BT 外设助手**是与 iOS 开源版「BT 外设」配套的 Windows 10（2004 及以上）/ Windows 11 轻量系统托盘守护程序（GPL-3.0，`.NET 8`，纯用户态运行，无需安装驱动或后台联网）。

它专门用于解决 Windows 原生 `BthLEEnum` / `HidBthLE` 蓝牙协议栈的典型痛点：当 iPhone 重启「BT 外设」App、电脑休眠唤醒或 iOS 15 分钟随机蓝牙地址（RPA）轮换后，Windows 容易把已配对的 BLE HID 设备置为 `CM_PROB_PHANTOM` 幽灵状态，导致无法自动回连或键鼠无响应。助手通过本地 PnP 状态监测、按需发射反向 BLE 唤醒信标与隔离子进程非缓存 GATT 枚举，自动拉回连接。

---

## 一、普通用户快速上手

### 1. 下载与运行
- 从 [GitHub Releases](https://github.com/weivea/bluetooth-device-open/releases) 下载 `BTDevicesCompanion-win-x64-standalone.zip` 并解压，双击 **`BTDevicesCompanion.exe`** 即可运行（免安装 .NET 运行时）。
- **关于 Windows SmartScreen 提示**：由于开源免费版本未购买商业代码签名证书，首次运行若弹出「Windows 已保护你的电脑」，点击「更多信息」→「仍要运行」即可，也可对照发行页附带的 `SHA256SUMS.txt` 校验文件完整性。
- 首次启动会自动弹出 **状态与引导窗口**；关闭窗口后程序会最小化到右下角系统托盘持续守护（建议把图标从 `^` 折叠区拖动固定到任务栏）。之后左键单击托盘图标或再次双击 `.exe` 均可随时呼出状态窗口。

### 2. 三步完成首次配对
1. 在 iPhone 打开「**BT 外设**」→ 点击顶栏「**连接设备**」，查看「本机蓝牙名」（默认 `BT Devices`）并点击「**允许新设备配对**」（60 秒广播）。
2. 在电脑端「BT 外设助手」状态窗口（或右键托盘菜单）点击「**打开 Windows 蓝牙设置**」→「添加设备」→「蓝牙」，搜索并完成配对。
3. 配对成功后，设备会自动出现在「已配对设备」列表中并开启保活；建议勾选窗口底部的「**开机自动启动**」。

### 3. 托盘状态图标说明
- **绿色角标**：已连接在线，蓝牙键鼠正常工作。
- **蓝色角标**：快速唤醒就绪 / 监听中，等待 iPhone 重连。
- **橙色角标**：正在唤醒蓝牙连接，或连续唤醒超时提醒（建议查看双端重配指引）。
- **红色角标**：Windows 蓝牙已关闭、无可用 BLE 适配器，或检测到 HID 驱动异常（Code 10）。
- **灰色角标**：自动重连已暂停，或暂未检测到已配对的 BT 外设。

### 4. 断开连不上时的排查与「双端删除旧配对」
1. **先尝试直接唤醒（无需删配对）**：
   - 在 iPhone 端点击「**搜索并唤醒 Windows（保活信标）**」，并在电脑端点击「**立即重新连接**」；
   - 若助手提示 **HID 驱动异常（Code 10）**，点击「**重启异常 HID 驱动节点（需管理员）**」，确认 UAC 后仅重启该异常蓝牙 HID 节点。
2. **若连续唤醒超时仍连不上，请务必「双端删除旧配对」再重配**：
   - ① 点击助手中的「**打开 Windows 蓝牙设置**」，找到旧的 `BT Devices` / `iPhone` 设备并点击「删除设备」；
   - ② **同时**在 iPhone 系统「设置 → 蓝牙」找到这台 Windows 电脑，点右侧 `ⓘ` →「**忽略此设备**」（只删单边会导致 Windows 认证失败、永远无法恢复控制）；
   - ③ 回到 iPhone「BT 外设」点击「**允许新设备配对**」（或排错页「**删完旧配对？开启新设备配对广播（60 秒）**」），再在 Windows 蓝牙中重新添加即可。
3. **反馈问题**：点击状态窗口底部的「**复制诊断报告**」，即可一键复制包含系统版本、蓝牙适配器能力、设备 PnP 节点状态与最近日志的摘要，方便提交 GitHub Issue。

---

## 二、开发者构建、测试与发布

需要 **.NET 8 SDK** 及支持 BLE 的 Windows 10/11 蓝牙适配器。

```powershell
# 运行单元测试（BTDevicesCompanion.Core）
dotnet test WindowsCompanion\BTDevicesCompanion.sln

# 编译 Release 版本
dotnet build WindowsCompanion\BTDevicesCompanion.sln -c Release

# 一键打包免运行时单文件（输出至 WindowsCompanion\publish\，含 ZIP 与 SHA256）
powershell -ExecutionPolicy Bypass -File WindowsCompanion\scripts\publish.ps1
```

### 命令行诊断参数

可通过 `dotnet` 运行 `.dll` 或在控制台查看诊断输出：

```powershell
dotnet WindowsCompanion\src\BTDevicesCompanion\bin\Release\net8.0-windows10.0.19041.0\BTDevicesCompanion.dll --status
dotnet WindowsCompanion\src\BTDevicesCompanion\bin\Release\net8.0-windows10.0.19041.0\BTDevicesCompanion.dll --probe-scanning
dotnet WindowsCompanion\src\BTDevicesCompanion\bin\Release\net8.0-windows10.0.19041.0\BTDevicesCompanion.dll --revive-id "<paired AEP id>"
```

- **多语言界面**：默认跟随 Windows 系统语言（中文系统自动显示简体中文，非中文系统默认显示英文），并可在状态窗口底部下拉框或系统托盘右键「语言 (Language)」菜单随时在「跟随系统 / 简体中文 / English」间即时切换，无需重启。
- 配置文件位于 `%LocalAppData%\BTDevicesCompanion\config.json`（含 `AutoReconnectEnabled`、`DisabledDeviceAddresses`、`PinnedDeviceAddresses`、`UseActiveScanning`、`OnboardingCompleted`、`Language`）；若 JSON 损坏，启动时会自动备份为 `config.json.corrupt.*` 并回退默认配置。
- 日志文件位于 `%LocalAppData%\BTDevicesCompanion\companion.log`（约 1 MB 自动轮转，父子进程通过命名 Mutex 互斥写入）。

---

## 三、架构与唤醒机制说明

- **单实例与唤醒**：使用 `Local\BTDevicesCompanion_SingleInstance` 互斥锁保证每用户会话仅运行一个托盘实例；二次启动通过 `Local\BTDevicesCompanion_Activate` 事件句柄唤起已有实例的状态窗口。
- **双通道唤醒与抢占**：
  - **反向 BLE 信标（优先）**：仅在启用自动重连、蓝牙适配器支持 BLE Peripheral Role 且存在待唤醒设备时，通过 `GattServiceProvider` 广播 `7E57C0DE-1812-4A4B-9C5D-B7D3E1000099` / `7E57C0DE-1812-4A4B-9C5D-B7D3E100009A`（`ReadProtectionLevel.Plain`，回复 `0x01`），绕过 iOS RPA 轮换与适配器 Resolving List 限制；设备全部在线后自动静默。
  - **前向 `0x1812` 监听（兜底）**：反向信标活跃时默认退让 `1.5s`，反向触发到达时立即抢占取消卡住的前向子进程；前向超时立即退避 `60s` 且不阻塞反向与手动触发；唤醒成功后进入 `8s` 静默稳定期。
- **隔离子进程执行**：唤醒前暂停扫描并等待 `300ms`（反向 `100ms`）射频稳定，随后拉起隐藏 `--revive-id` 子进程执行 `BluetoothLEDevice.FromIdAsync` + `GetGattServicesAsync(BluetoothCacheMode.Uncached)`，单阶段 `15s` 超时取消、父进程 `18s` 强杀进程树兜底，绝不让 WinRT 阻塞拖死主托盘进程。`BleAdvertisementMonitor` 启停生命周期严格串行化，若 WinRT 在 `Stopping` 态僵死超 `1500ms` 会自动重建 Watcher 实例，且反向信标与手动唤醒即使暂停被动监听失败也继续进入 `--revive-id`。
- **可信指纹匹配与异常监测**：仅自动唤醒携带自定义 Marker 服务、Apple 系统服务（ANCS/AMS/Continuity/Nearby）或用户显式勾选固定的已配对设备；若节点为 `Code 10` 等在位故障（`Unhealthy`）则停止盲目重连并暴露单节点 `pnputil /restart-device` 入口；若连续 `2` 次超时或连续 `3` 次失败则标记 `NeedsRepairAttention` 并提示双端删除旧配对重配。

