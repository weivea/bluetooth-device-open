# Cross-Platform BLE HID Compatibility & Troubleshooting

本文档记录 `Bluetooth Devices (iOS BLE HID)` 在各目标主机系统（**Windows 11**、**Android 平板 / ColorOS 14**、**iPadOS**、**macOS**）以及 **iOS CoreBluetooth 外设层** 上实测验证过的底层协议行为、已知限制、故障排查手段与不可破坏的代码不变式。

---

## 一、快速对照总览

| 目标主机 | 推荐 Profile | 推荐 HostDeviceType | 已知核心痛点 | 当前状态 / 规避方式 |
| --- | --- | --- | --- | --- |
| **macOS** | `universalComposite` / `desktopProComposite` | `macOS` | 同 Apple 账号 Mac 在系统蓝牙隐藏本设备；Caps Lock 防误触需要长按 | 用 App 内「扫描连接」直连；Caps Lock 按住 ≥220ms |
| **iPadOS** | `universalComposite`（默认） | `iPadOS` | Report ID 8 绝对指针或复合 Gamepad 会让 `IOHIDEventDriver` 整机拒收；Mouse 排在 Keyboard 前会令 `backboardd` 忽略全局系统快捷键；连续组合键间隔小于 30ms 连接间隔会丢键 | 默认 Profile 仅含键盘+相对鼠标+媒体且 Keyboard 在前；快捷键采用 `40ms / 40ms / 35ms` 节拍；支持 `⌘+Tab` 触控板选应用模式 |
| **Windows 11** | 键鼠用 `universalComposite` / `desktopProComposite`；手柄用 `gamepadOnly` | `Windows` | ① 强缓存 GATT 句柄；断连时若移除 `0x1812` 会触发 `BthLEEnum` 将节点标为 `CM_PROB_PHANTOM`；② 系统自带第一个 `0x180A` 无 PnP ID，手柄总被枚举为 `VID=0000:PID=0000`；③ 单边删设备触发 `BTHUSB Event ID 16` + 11s GATT 超时；④ iOS 15 分钟 RPA 轮换导致部分网卡被动重连失灵 | ① 暂停/断连绝不调用 `removeAllServices()`；② 手柄专用 `gamepadOnly`（SDL3 标准布局防 DirectInput 轴冲突）；③ 必须**双端**删除配对再重配；④ 通过 `WindowsCompanion`（开发中）反向 BLE 唤醒信标唤醒 `HidBthLE` |
| **Android 设备**（实测 Android 16+ 及 OPPO Pad / ColorOS 14） | `universalComposite` | `Android 平板` | ① **版本分层**：**Android 16 及以上可正常自动重连**；**Android 16 以下**强杀 App / 重装后 `bta_hh_le` 读磁盘缓存且不订阅 `0x2A05` Service Changed，导致无法自动重连（显示「已连接」而 iPhone 停在「等待键鼠服务」）；② 键盘 Report+Boot 双发曾触发 3,487 次 `Alt DOWN` 死循环致光标消失；③ ColorOS 14 改写 `0x01A2` 为全部应用且 `Alt+Tab` 松键即关闭多任务 | ① Android 16+ 开箱自动重连；Android 16 以下日常勿强杀 App，强杀/重装后需**双端删配对重配**（后续评估是否面向 <16 提供轻量保活助手）；② 已通过 `HIDBootProtocolRouting` 彻底修复双发死循环；③ 多任务改发 Android 14 标准 **`Meta+Tab`（`Win+Tab`）** 停留概览且不锁光标 |
| **Android TV** | `universalComposite` | `Android 电视` | 需要方向键 / 确认 / 返回 / 主页遥控器语义 | 选择 `Android 电视`（不自动覆写用户既有设置） |

---

## 二、Windows 11（`BthLEEnum.sys` / `hidbthle.sys` / `mshidumdf` / `mouhid.sys`）

### 2.1 `CM_PROB_PHANTOM` 幽灵设备与断连重连失败

- **现象**：在 iOS App 点击断开/停止广播，或重新编译安装 App 后，Windows 系统蓝牙显示「已配对」但无法自动回连，或连接后键鼠完全无响应；设备管理器里 `BTHLEDevice\{00001812-...}` 节点变为 `CM_PROB_PHANTOM`（设备不存在）。
- **底层根因**：
  1. **严禁在连接期间移除 `0x1812`**：如果 iOS 调用 `peripheralManager.removeAllServices()`，CoreBluetooth 会向已连主机发送不含 `0x1812` 的 `GATT Service Changed`，导致 Windows `BthLEEnum.sys` 将 `BTHLEDevice\{00001812}` 判定为硬件拔出（Surprise Removal / `CM_PROB_PHANTOM`），永久破坏 Windows 后续被动自动重连。
  2. **注册表强缓存句柄**：实体蓝牙鼠标的 GATT 句柄（ATT Handles）固化在固件中永不变；而 iPhone 上每次强杀重启、Xcode 覆盖安装或切换其他 BLE HID App，iOS 都会重新分配句柄，Windows `hidbthle.sys` 仍按注册表旧句柄静默请求。
  3. **iOS 15 分钟 RPA 地址轮换**：部分 Windows 蓝牙适配器（如实测的 `BARROT Bluetooth 6.0 Adapter`）缺少硬件 Resolving List 或驱动解析异常，iPhone 轮换 Resolvable Private Address（RPA）后，Windows 无法主动发起 BLE 重连。
- **已落地的代码防护**：
  - `BLEHIDPeripheralManager.disconnectAllHostsAndStop()` 只停止广播并暂停活动主机，**绝不移除 `0x1812` GATT 服务**。
  - 辅助 Service Changed 触发服务固定使用确定性 UUID `7E57C0DE-1812-4A4B-9C5D-B7D3E1000001`（见 `HIDUUID.serviceChangedTriggerService`），防止随机 UUID 在 Windows PnP 设备树里不断累积幽灵自定义节点。
  - `BLEStaleGATTCachePolicy` 与 `BLEStartupServiceChangedPolicy` 对**已正常订阅的 Windows 主机**严格静默，绝不在连接中途误发 Service Changed 干扰 `mshidumdf`。
  - **Reverse-BLE Companion 唤醒协议（`WindowsCompanion/`，WIP）**：位于仓库 `WindowsCompanion/`（`.NET 8` 核心库 + WinForms 托盘 + xUnit 单测）。通过 `cfgmgr32.dll` 识别停留在 `CM_PROB_PHANTOM` 的已配对 iPhone `0x1812` 节点，采用**前向监听 `0x1812` + 反向 `GattServiceProvider` 唤醒信标（`7E57C0DE-1812-4A4B-9C5D-B7D3E1000099`）** 双通道并在隔离隐藏子进程（`--revive-id`）内执行 `GetGattServicesAsync(BluetoothCacheMode.Uncached)`。

### 2.1.1 `WindowsCompanion` 适配现状与已知差异

- **已修复并验证（ASUS USB-BT500 / Realtek `1.9.1038.3001`）**：
  1. **反向信标状态机修复（`BeaconAdvertisingState`）**：兼容 Realtek/WinRT 启动时先发 `Aborted(Success)` 再发 `Started(Success)` 的过渡回调，避免 5 秒刷新误判未广播而重复 `StartAdvertising` 抛 `InvalidOperationException`；仅在携带真实 `BluetoothError` 的 `Aborted`/`Stopped` 时清除广播意图。
  2. **前向扫描退让与交接修复**：反向信标活跃时前向监听默认退让 `1.5s`（`ForwardDelayWhenBeaconActive`），优先让 Reverse-BLE 直接命中，消除无意义的前向子进程抢跑与强杀；同步修复抢占交接期间监听 1ms 反复启停的问题。
  3. **`BleAdvertisementMonitor.StartAsync` 启动竞态修复**：通过 `startGeneration` / `stoppedGeneration` 代次区分「旧的 `Stopped` 过渡态」与「本次启动触发的 `OnStopped` 失败」，消除 `BLE watcher failed to start: Stopped` 误报。
  4. **iOS 多主机事件风暴修复**：`HIDDeviceController` 与 `BLEConnectionMonitor.canonicalWatchedPeerIDs` 按集合顺序归一化监听主机列表，避免 Mac / iPad / Apple Watch 订阅刷新 `lastConnectedAt` 重排 `knownHosts` 时反复调用 `registerForConnectionEvents`、触发数十条重复 `peerConnected` 与中途 Service Changed 打断 Windows GATT 枚举。
  5. **`Code 10 (CM_PROB_FAILED_START)` 预防、识别与单节点重启**：
     - **预防（`46642ae`）**：在 iOS 侧对 `BLEPeerWakeRecoveryPolicy`、`BLEStartupServiceChangedPolicy` 及 `scheduleServiceChangedCheck` 增加 Windows 保护门控，禁止在 Windows 主机初始化或活跃会话期间主动补发未请求的 GATT Service Changed，防止触发 `hidbthle.sys` / `mshidumdf` 的 `Code 10 (0xC00000E5)`；
     - **Watcher 僵死恢复（`46642ae`）**：序列化 `BleAdvertisementMonitor` 启动/暂停生命周期，避免在 `Stopping` 态重复 `Stop()`，并在 WinRT `BluetoothLEAdvertisementWatcher` 卡死超 `1500ms` 时自动重建实例；`CompanionOrchestrator` 对 `ReverseBeacon` 与 `Manual` 唤醒即使暂停被动监听失败也继续进入 `--revive-id`；
     - **识别与兜底重启**：当 `0x1812` 父节点存在且带错误码（即使 6 个子设备均缺席）时，`DeviceFingerprintMatcher.GetStatus` 准确判为 `Unhealthy`；托盘右键菜单提供显式用户触发的「重启异常 HID 驱动节点（需管理员）」入口，仅针对该精确实例 ID 执行 `pnputil.exe /restart-device`。
  6. **实机回归结果**：2026-12-21 在 Windows 11 测试机（`26300.10191` + ASUS USB-BT500）上连续 4 轮（覆盖安装冷启、重启、8 秒冷重连、2 秒快速强杀）均在 **6.4–8.4 秒**内全自动恢复 `Online` 与全部 6 个 HID 子设备，`InvalidOperationException` / `BLE watcher failed to start` / 无效前向子进程 / `Code 10` / `peerConnected` 风暴均为 **0**，且已连 Mac 保持正常。
- **遗留硬件限制（BARROT 6.0 `USB\VID_33FA&PID_0012`）**：
  1. **RPA 轮换后前向唤醒超时**：iOS 轮换 15 分钟 RPA 后，子进程内 `GetGattServicesAsync(Uncached)` 保持 `Disconnected` 直至超时。
  2. **Reverse-BLE 反向信标空口不可见（待定论）**：WinRT 报告 `IsPeripheralRoleSupported = True` 且进入 `Started`，但近距离抓包看到来自 BARROT 适配器的 `7E57C0DE-...0099` 广播包为 **0**，而在同套代码下的 ASUS USB-BT500 上 60–145ms 即可被 iPhone 扫描命中，说明该现象大概率为 BARROT 外设广播驱动/固件限制。

### 2.1.2 ASUS USB-BT500：强退后的反向唤醒实测

2026-12-21 在提交 `d72684e` 上联调：Windows 11 Enterprise `26300.10191`，ASUS USB-BT500 / Realtek 驱动 `1.9.1038.3001`，iOS `27.3`。以下时间均为 UTC+8；全程未解除配对、重置适配器或修改驱动。

- **强退与 HID 移除的时间关联**：iOS 在 `09:34:24.992` 记录从多任务界面强退，`09:34:25.030` 关闭 App 外设 XPC 会话；Windows 在 `09:34:25.376` 记录目标 `0x1812` 节点及子设备被意外移除。App 在 `09:34:37.493` 重新发起 `0x1812` 广播。后续只读快照中，iPhone LE 根节点仍在，但 HID 父节点及六个集合均缺席，问题码属性不可用，**不能直接断言数值为 45**；根节点存在也不代表当前 BLE ACL 已连接。
- **单次前向发现失败**：隔离执行目标设备的 `--revive-id`，`GetGattServicesAsync(Uncached)` 约 `7.75s` 后返回 `Unreachable`、服务数为 0、连接状态为 `Disconnected`，HID 节点未恢复。此结果不能区分射频、地址解析或认证等原因，不能据此认定适配器损坏或密钥错误。
- **仅反向信标实验恢复 HID**：临时辅助进程复用 `ReverseBleBeaconServer`，不启动托盘、前向监听或 GATT 重连。Windows 在 `10:57:30.086` 报告信标 `Started`；iPhone 在 `.148` 匹配广播、`10:57:31.360` 连接就绪，Windows 在 `10:57:31.778` 响应触发读取 `0x01`。iPhone 日志随后确认同一已知 Windows 主机在 `10:57:43–44` 恢复 HID 报告订阅并写回键盘 LED。`10:58:52–10:59:00` 的 Windows 快照确认 HID 父节点及全部六个集合均为 present / OK / problem 0。
- **功能确认与实验限制**：用户随后确认 Windows 上鼠标移动、键盘输入均正常。iPhone 在 `10:57:22` 和 `10:57:40` 两次回到前台，期间会重启伴侣扫描并可能触发 Service Changed；因此不能把 HID 恢复单独归因于信标，也未验证无需第二次前台激活的自动恢复或多轮强退稳定性。首次信标实验发生在手机锁屏且未确认扫描重叠时，其零读取结果无判定性。
- **信标状态跟踪（历史记录，已由 `BeaconAdvertisingState` 修复）**：两次实验均先出现 `Aborted / Success`，随后出现 `Started / Success`。后续已引入 `BeaconAdvertisingState` 状态机彻底修复（见 2.1.1）。

结论：USB-BT500 上已实测一次保留配对的反向唤醒及 HID 节点恢复，但尚未形成稳定的自动重连修复。复测时必须确保 Windows 信标与 iPhone 的 25 秒扫描窗口实际重叠；不要仅凭 WinRT `Started`、设备“显示已连接”或普通事件日志无记录判定链路状态。

### 2.1.3 USB-BT500 后续复现：BLE 已连接，但 HID Code 10

同日再次强退并重开 App 后，iPhone 停在「已连蓝牙 · 等待键鼠服务」。`11:19:07–15` 的 iPhone 日志确认目标 Windows 主机收到并确认 Service Changed，但未恢复 HID 订阅；同一 App 的 Mac 主机订阅正常。**确认 indication 不等于完成 GATT 重发现或 HID 启动，也不能据此认定 Service Changed 导致故障。**

- **Windows 现场**：LE 根节点正常；`0x1812` 父节点存在但启动失败，问题码 `10 / CM_PROB_FAILED_START`，`ProblemStatus = 0xC00000E5`，服务 `mshidumdf`，驱动 `hidbthle.inf 10.0.26100.9549`；六个 HID 子设备均未恢复。已查询的 PnP 日志与目标 SetupAPI 记录未确定本次启动失败的原因。
- **单节点恢复实测**：经用户授权并通过正常 UAC 提权，只对精确匹配的 iPhone `0x1812` 父节点执行一次 `pnputil.exe /restart-device "<目标 HID 父节点的精确实例 ID>"`。`11:24:15` 返回成功，父节点问题码与状态清零；`11:25:11` 快照确认父节点和全部六个 HID 子设备均 present / OK / problem 0。iPhone 在 `11:24:14.645–15.092` 重新收到目标 Windows 的 HID 报告订阅，用户随后确认 Windows 鼠标、键盘均正常。未解除 Windows 配对、重启 LE 根节点或适配器。
- **范围与限制**：这是需要管理员确认的单设备恢复措施，不是自动重连修复，也不应默认对所有问题设备或整个蓝牙适配器执行。当前伴侣的非缓存 GATT 枚举与重启 PnP 节点是不同操作，不能假定前者可清除 Code 10。此次未修改伴侣程序；多轮强退恢复与故障预防仍待验证。

### 2.2 单边删配对引发 `BTHUSB Event ID 16` 与 11 秒 GATT 超时

- **现象**：只在 Windows 设置里「删除设备」后重新配对，Windows 蓝牙配对看似成功，但 iOS App 永远收不到订阅且列表看不到该 PC。
- **实测根因**：Windows 事件日志在连接后 +1.0s 触发 `BTHUSB Event ID 16`（本地蓝牙收发器与远端设备相互验证失败），随后 `BthLEEnum` 在 GATT 服务发现阶段卡死 10–11 秒超时，仅扫出 `0x1800 (GAP)` 与 `0x1801 (GATT)`，根本没有发现 `0x1812 (HID)`。原因是 iPhone 系统「设置 → 蓝牙」仍残留旧 LTK 配对密钥。
- **正确恢复步骤**：
  1. 在 **Windows 设置 → 蓝牙和其他设备** 中删除设备；
  2. 同时在 **iPhone 设置 → 蓝牙** 中找到对应 PC，点击右侧 `i` → **忽略此设备**；
  3. 在 App 内开启「对外广播」，再从 Windows 端重新发起配对。

### 2.3 游戏手柄与双 `0x180A` DIS 限制（为何 Windows 推荐 `gamepadOnly`）

- **实测根因**：
  1. iOS 系统本身会在低句柄（如 `0x000A`）抢先暴露一份 Apple 自带的 `0x180A` Device Information Service（**不含 `0x2A50` PnP ID**）；App 自己注册的 `0x180A`（含 `0x045E:0x0B13`）只能排在第二个。
  2. Windows `BthLEEnum` **只读取第一个 `0x180A`**，因此 Windows 上任何 iOS BLE 外设都会被标记为 `VID=0x0000, PID=0x0000` 的通用 `HID-compliant game controller`，无法命中微软原生 `xinputhid.inf`（而 macOS / Linux 会读取第二个 `0x180A`，因此 `xboxSeriesXNative` 仅推荐给 macOS / Linux）。
  3. Windows `hidparse.sys` 在解析多轴合并 `INPUT` 项时可能反转 Usage 顺序，导致 DirectInput / SDL3 / 模拟器（如 `lichii` / Ryujinx）摇杆与扳机轴位错乱。
- **已落地的代码防护**：
  - `HIDReportDescriptor.mouse` 的 `Wheel (0x01/0x38)` 与 `AC Pan (0x0C/0x0238)` 保持标准 1:1 Logical `[-127, 127]` / Physical `[0, 0]`，**严禁声明 `Physical [-1, 1]`**（否则 Windows `mouhid.sys` 调用 `HidP_GetScaledUsageValue` 执行 `-1 + ((v + 127) * 2) / 254` 会把 `-1..-127` 全部映射为 `-1`，而把 `+1..+126` 全部截断为 `0`，导致 Windows 仅向下滚动有效、向上与向右滚动彻底失效）。
  - `gamepadOnly` Profile（SDL3 标准布局）将 `X / Y / Z / Rz / Rx / Ry` 六个模拟轴各自拆成独立的 `Report Count = 1` `INPUT` 项，匹配 SDL3 / DirectInput / WGI 的 `0..15` 按键与 `0..5` 轴序。
  - `AbsoluteMouseReport`（Report ID 8，在 `desktopProComposite` 中启用）额外声明一个不与 Report ID 1 重叠的占位按键 Button 8（`0x08`），以满足 Windows `mouhid.sys` 的 `NumberOfButtons > 0` 硬性要求，同时避免覆盖 macOS `IOHIDEventDriver` 上 Report ID 1 的左右中键状态。

---

## 三、Android 设备（实测 Android 16+ 与 Android 14 / ColorOS 14）

> 以下结论全部来自真机实测与无 root `adb shell dumpsys bluetooth_manager` 提取的 `BTSNOOP_LOG_SUMMARY`（btsnooz v2 抓包解码）及 `logcat` 交叉验证。

### 3.1 自动重连版本分层实测与 Android <16 强杀/重装无法重连根因

- **实测版本分层结论（2026-12）**：
  - **Android 16 及以上版本**：**可以自动重连**（断线或重新打开 iOS App 后可自行恢复键鼠控制，无需手工取消配对）。
  - **Android 16 以下版本**（如实测 OPPO Pad `OPD2101` · ColorOS 14 / Android 14）：**无法自动重连**——首次双端配对完全正常，但一旦在 iPhone 上滑强杀 App 或覆盖重装，重启 App 后 Android 系统蓝牙显示「已连接」，iOS App 却停在「已连蓝牙 · 等待键鼠服务」，即使在 Android 系统蓝牙点断开再重连，依然收不到任何 HID 订阅。
- **抓包实证根因（Android 14 / ColorOS 14 / Qualcomm `libbluetooth_qti.so`）**：
  1. **磁盘强缓存且重连发 0 个 ATT 包**：Android `bta_hh_le` 启用了磁盘 GATT 缓存（`persist.sys.bluetooth.gatt.cache.support=true`）。重连时（哪怕手动断开再连），`bta_hh_le` 在 ~6ms 内从缓存直接恢复全部 12 个服务与 Report Map（`bta_hh_le_open_cmpl: p_cb->disc_active: 0`）并挂载 UHID，全程发出 **0 个 ATT Read / Write 包**——它默认对端已绑定外设持久保存了 CCCD 订阅状态（BLE Spec Vol 3 Part G §3.3.3.3）。
  2. **iOS 侧 CoreBluetooth 无法持久化 HID CCCD**：iOS 每次冷启动重建 `CBPeripheralManager` 后，之前内存中的 `subscribedCentrals` 清零（且 CoreBluetooth 状态恢复 `CBPeripheralManagerOptionRestoreIdentifierKey` 会触发 `NSAssertionHandler` 崩溃，见第 五 节；即使用户手滑强杀或 Xcode 重装，iOS 系统也会主动丢弃状态恢复）。
  3. **ColorOS 14 从未订阅 `0x2A05` Service Changed**：在一次 100% 干净的双端重配 `btsnoop` 抓包中，实测 OPPO Pad 在 `+66.329s` 明确发现了 iPhone 的 `0x1801` → `0x2A05` → CCCD `0x0009`，但整个配对与使用期间 Android 只发了 **5 个 `ATT WRITE_REQ`**（全部写向 5 个 HID CCCD：`0x50, 0x53, 0x5d, 0x61, 0x69`），**从未向 `0x0009` 写入 `0x0002`（Indicate）**（受高通双模 CTKD `smp_over_br` 配对路径影响）。因此，即便 iOS 侧增删服务甚至重建 `0x1812`，CoreBluetooth 也只能对订阅了 `0x2A05` 的设备发 Indication，向 OPPO Pad 发出的 Service Changed 包数为 **0**。
- **使用建议与规避方案**：
  - **Android 16+**：正常开箱使用，支持自动重连。
  - **Android <16 日常使用**：开源版采用纯前台模式（不声明 `UIBackgroundModes`），切到后台后不会继续发送输入；日常切勿主动上滑强杀 iOS App，切回前台时可尽快恢复连接。
  - **Android <16 强杀 / 重装后**：先尝试点击主机行的「同步」按钮；若仍无响应，请在 **Android 与 iPhone 系统蓝牙设置中同时取消配对/忽略设备**，再重新配对。
- **后续评估项：是否需要开发 Android（<16）轻量保活助手？**
  - Android 公开 SDK 没有官方清理系统 `bta_hh_le` 磁盘缓存的接口，`BluetoothHidHost.connect()` 也需要系统级 `BLUETOOTH_PRIVILEGED` 权限；且 Android 16+ 已原生恢复自动重连。建议**暂不直接投入完整 Android 伴侣开发**，后续若有较高用户需求，先用 1 天时间在 Android 14 真机做极简 Kotlin PoC 验证非 root App 的 `connectGatt()` + 反射 `refresh()` / 反向信标能否实际驱动系统 `bta_hh_le` 重写 5 个 HID CCCD，再决定是否立项。

### 3.2 键盘快捷键触发 3,487 次 `Alt DOWN` 死循环与鼠标光标消失（已修复）

- **历史现象**：点击「切应用」或发送任何带修饰键的快捷键后，Android 平板上的鼠标光标立刻消失并卡死数十秒。
- **抓包根因**：
  - Android `bta_hh_le` 在 **Report Mode（`protocolMode = 0x01`）** 下会**同时订阅** Report 特征（`0x2A4D`）与 Boot 特征（`0x2A22` 键盘 / `0x2A33` 鼠标）。
  - 旧代码 `deliver(.keyboard)` 在发完 `0x2A4D` 后，又把同一份报文镜像发给 `0x2A22`。当 `0x2A4D` 返回 `true` 而 `0x2A22` 因 BLE 通知队列背压返回 `false` 时，`drainNotificationQueue()` 会把整条键盘报文重新插回队头，在下一轮 `peripheralManagerIsReady(toUpdateSubscribers:)` 再次向 `0x2A4D` 发送——实测 `btsnoop` 中连续轰炸了 **3,487 个相同的 `Left Alt DOWN` 报文（持续 43 秒）**，把 `Alt` 键彻底锁死，并触发 Android 系统隐藏鼠标指针。
- **已落地的永久修复**：
  - 引入 `HIDBootProtocolRouting.bootRecipientIDs(reportSubscribers:bootSubscribers:protocolModes:)`：凡是已订阅 Report 特征且处于 Report Mode 的主机，**绝不再向其镜像发送 Boot 特征**；Boot 通道仅服务于真正切换到 Boot Mode（`0x00`）或未订阅 Report 特征的主机。该规则统一应用于 `deliver(.keyboard)`、`deliver(.mouse)` 与 `prepareHostTransition`。

### 3.3 Android 平板多任务手势与快捷键（为何必须用 `Meta+Tab`）

- **踩坑记录**：
  1. **Consumer `0x01A2`（`AL App Select` / `KEY_APPSELECT`, scanCode 580）无效**：实查 OPPO Pad `/system/usr/keylayout/Generic.kl`，ColorOS 14 将 `0x0c01A2` 覆盖映射成了 `KEYCODE_ALL_APPS`（应用抽屉），而非 `KEYCODE_APP_SWITCH`。
  2. **`Alt+Tab` 会闪退或冻结光标**：对照 AOSP Android 14 `PhoneWindowManager.java`（lines 3158–3173），`Alt+Tab` 调用的是 `showRecentApps(true)`（`triggeredFromAltTab = true`），松开 `Alt` 会立刻退出多任务界面；而如果像 iPadOS `⌘+Tab` 那样按住 `Alt` 不放并锁定触控板光标，ColorOS 14 的多任务界面并不会跟随 `Tab` 键高亮切换卡片，用户必须用鼠标光标去点击目标应用卡片。
- **最终正确方案**：
  - 对照 AOSP Android 14 `PhoneWindowManager.java`，**`Meta+Tab`（即 `Win+Tab`，`.leftGUI` + `.tab`）** 调用的是 `showRecentApps(false)`——**单次触发即可打开多任务概览并保持停留，不按住任何修饰键，也不冻结触控板光标**，用户可直接移动光标点击任意应用卡片。
  - 当前 `.androidTablet` 手势与快捷栏映射：
    - 四指上滑：`AC Home`（返回主页）
    - 四指下滑：`AC Back`（返回）
    - 四指左滑 / 右滑、快捷栏「多任务」、键盘顶部「多任务」：发送 `Meta+Tab`（`.leftGUI + .tab`）
    - 关闭「双指缩放快捷键」（`supportsPinchZoom = false`），使用标准分辨率滚轮（`usesHighResolutionScroll = false`）。

### 3.4 主机名自动识别规则

- `HostDeviceType.infer(fromName:)` 的匹配优先级为：**iPadOS → Windows（含 `ThinkPad`/`IdeaPad`）→ Android TV → Android 平板（`OPPO`、`OnePlus`、`Xiaomi`、`Redmi`、`vivo`、`iQOO`、`Honor`、`Huawei`、`realme`、`MatePad`、`tablet`、`平板` 以及独立词 `pad`/`tab`）→ macOS**。
- 确保 `iPad` 不会被误判为 Android 平板、`ThinkPad`/`IdeaPad` 不会被误判为 Android 平板，且 `OPPO Pad` 等平板能自动选中 `.androidTablet`。

---

## 四、iPadOS 与 macOS（`IOHIDEventDriver` / `backboardd` / Continuity）

1. **复合 Report Map 必须 Keyboard 在 Mouse 之前**：
   - 在 `HIDReportDescriptor` 的复合描述符中，Keyboard（`0x05 0x01, 0x09 0x06`）**必须排在** Mouse（`0x05 0x01, 0x09 0x02`）之前，使 `AppleUserHIDEventDriver` 分配 `PrimaryUsage = 0x06`。若 Mouse 在前，iPadOS `backboardd` 会记录 `Ignoring service with secondary keyboard usage`，导致前台 App 内 `⌘+Tab`、`⌘+H` 与 `AC Home` 全部失效。
2. **`universalComposite` 不包含 Report ID 8 与复合 Gamepad**：
   - 经实测，iPadOS `IOHIDEventDriver` 遇到第二 Mouse TLC（Report ID 8 绝对鼠标）或复合 Gamepad TLC 时会直接拒收整个外设，因此将全功能桌面能力拆分至 `desktopProComposite`，保持默认 `universalComposite` 在 iPadOS 上 100% 稳定。
3. **快捷键时序与 Caps Lock 保护**：
   - iPadOS 默认 BLE 连接间隔约 30ms，`HIDDeviceController` 发送快捷键采用 `40ms` 修饰键前置保持 / `40ms` 主键保持 / `35ms` 释放后等待，防止修饰键与主键被合并进同一连接间隔。
   - macOS 系统对 Caps Lock 有防误触过滤，按下保持时长 ≥220ms 才可靠切换大小写。
4. **同 Apple 账号 Continuity 身份折叠**：
   - 同一 iCloud 账号的 Mac / iPad 可能在系统蓝牙设置中隐藏 iPhone 外设；保持本 App 前台并解锁目标 Mac/iPad，通过「蓝牙连接 → 扫描连接」（`BLEConnectionMonitor`）由 iPhone 反向扫描并直连。

---

## 五、iOS CoreBluetooth 外设硬性约束

1. **GATT 必须用完整 128-bit UUID，广播必须用 16-bit `1812`**：
   - `CBPeripheralManager` 拒绝以 16-bit 短 UUID 注册 `180A / 180F / 1812` 等标准服务与特征，必须使用规范 128-bit UUID（`0000XXXX-0000-1000-8000-00805F9B34FB`）；而 `CBAdvertisementDataServiceUUIDsKey` 必须使用 16-bit `"1812"` 以避免超出 31 字节广播包限制。
2. **禁止传入 `CBPeripheralManagerOptionRestoreIdentifierKey`**：
   - 实测 iOS 在后台恢复 `CBPeripheralManager` 时会在 `handleRestoringState:` 内部把 128-bit 的 `0x2907` / `0x2908` 描述符标准化为 16-bit，直接触发 `CBMutableDescriptor` 的 `NSAssertionHandler` 导致 `SIGABRT` 崩溃。
3. **禁止在 Protocol Mode / Output Report 特征设置 `.extendedProperties`**：
   - CoreBluetooth 会自动注入额外的 Extended Properties 描述符，破坏部分主机对标准 HOGP GATT 结构的解析。
4. **`registerForConnectionEvents(options:)` 不可传 `nil`**：
   - Apple `CBCentralManager.h` 明确规定传入 `nil` 会**清空**所有已注册的连接事件监听；必须传入 `[.peripheralUUIDs: knownHostIDs]` 并在 `knownHosts` 更新时刷新。
5. **`cycleServiceChanged` 必须异步重建新实例**：
   - 切勿在同一调用栈内对同一个 `CBMutableService` 实例同步执行 `remove` + `add`；必须先 `remove`，延迟约 150ms 后再 `add` 一个全新创建的 `CBMutableService` 实例。
6. **系统蓝牙开关 / `.poweredOff` / `.resetting` 必须清零并重装 GATT 服务**：
   - CoreBluetooth 在蓝牙关闭或重置时不会回调 `didUnsubscribeFrom`，且会丢弃已发布的 `0x180F` / `0x180A` / `0x1812` 服务并使缓存的 `CBPeripheral` 句柄失效。`BLEHIDPeripheralManager.handleBluetoothStateUpdate` 必须在离开 `.poweredOn` 时清空 `connectedHosts`、订阅记录与服务句柄，并在恢复 `.poweredOn` 后按 `Battery → DIS → HID` 顺序重新注册；`BLEConnectionMonitor.handleCentralStateUpdate` 同步清空 `discoveredPeripherals`。

---

## 六、实机抓包与调试工具速查

- **Android 无 root BLE 抓包（本地已配置 `./tools/platform-tools/adb`，已加入 `.gitignore`）**：
  - 查看连接状态与缓存：`./tools/platform-tools/adb shell dumpsys bluetooth_manager`
  - 查看输入设备与键值映射：`./tools/platform-tools/adb shell dumpsys input`、`/system/usr/keylayout/Generic.kl`
  - 提取压缩包级别 `btsnoop`：从 `dumpsys bluetooth_manager` 输出中定位 `--- BEGIN:BTSNOOP_LOG_SUMMARY` 段（Base64 编码的 `btsnooz v2` 格式：1 字节版本号 + 8 字节基准微秒时间戳 + zlib 压缩的 `<HHIB` `[incl_len, orig_len, delta_us, ptype]` HCI 包流），即可在无 root 情况下精确分析每一帧 ATT Read/Write/Notification。
- **iPhone 真机编译部署**：
  - 核心单测：`swift test --package-path Packages/BLEHIDOpenCore`
  - 重新生成 Xcode 工程：`./scripts/generate.sh`
  - 真机编译与安装：`xcodebuild` + `xcrun devicectl device install app` / `launch`
