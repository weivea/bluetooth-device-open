# BT 外设（开源纯蓝牙 BLE HID 版）

[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-blue.svg)](./LICENSE)

**BT 外设**（Bundle ID: `io.github.weivea.bluetooth-devices-open`）是一款基于标准低功耗蓝牙 **BLE HID over GATT Profile（HOGP）** 的 iOS 17+ 开源无线外设应用。无需在目标主机安装客户端，即可将 iPhone / iPad 直接变成跨平台蓝牙键盘、鼠标/触控板、体感空鼠、媒体/演讲翻页器与游戏手柄，适用于 macOS、iPadOS、Windows、Linux、Android 平板及 Android 电视。

> 本仓库还包含面向 Windows 10/11 的开源轻量蓝牙重连守护程序 [`WindowsCompanion/`](./WindowsCompanion/README.md)（`.NET 8`），用于解决 Windows 原生 `BthLEEnum` / `HidBthLE` 幽灵设备导致重启 App 后无法自动回连的问题。

---

## 核心特性

### 1. 全组件化 5×12 控制面板与双层沉浸式 UI
- **键鼠一体**：全屏多点触控板（单指移动、轻点左键、双指右键/双向滚动、macOS 同款三指拖放、双击拖拽、左键拖拽锁定、双指捏合缩放、三/四指切换桌面与多任务），随时唤起**全功能实体 QWERTY 蓝牙键盘**（含数字、标点、Shift 副符号、带绿灯的可按住 `Caps Lock`、`F1–F12`、`Home/End/PgUp/PgDn/Del/Ins/PrtSc`、四向方向键及系统无框直输）。
- **飞行键鼠（Air Mouse）**：基于 100 Hz `CMDeviceMotion` 6 轴传感器融合，支持：
  - **指哪打哪 · 绝对指向**（BLE HID Report ID 8 `0..32767` + Report ID 1 混合按键/拖拽）：重力对齐虚拟屏幕平面射线投影，消除手腕滚转偏斜，支持大幅晃动自动回中校准、One-Euro 防抖滤波与点击防抖锁。
  - **多屏 · 相对位移**（Report ID 1）：重力去滚转世界坐标系角速度映射，适合多显示器跨屏使用。
  - 指示板支持单指轻点左键、双指轻点右键及可自定义的 4 向单指轻扫，配套大拇指左/中键滚轮/右键。
- **媒体与演讲翻页器**：影音播放/暂停/切歌/静音/音量/亮度/主页/返回，以及大尺寸盲操 PPT / Keynote 翻页、开始放映与黑屏控制。
- **游戏手柄（Xbox / Switch / Joy-Con L & R / PSP）**：原生多点触控硬件布局（Xbox / 双 Joy-Con / PSP 为横屏全屏操作，**Joy-Con L / R 支持横竖双态自由切换**，1:1 还原实体竖握与 90° 横握滑轨/SL/SR/侧边肩键与键位旋转，并内置 Switch 模拟器横握 90° 补偿、轴反转及右柄 `LS/RS` 通道切换；支持摇杆按压 L3/R3、6 轴陀螺仪瞄准/重力方向盘以及 `CoreHaptics` 主机 BLE HID Output Report 双马达震动反馈）。
- **自由排版与二级面板目录（`rev 4`）**：内置 **`键鼠一体`（竖/横，去掉多余物理按键并扩大触控区、内置一键展开的「快捷工具」子面板）**、**`飞行键鼠`（竖/横，内置 Taptic 旋钮）**、**`影音演示`（PPT 翻页 + 3×3 Taptic 旋钮）**、**`创意旋钮`（超大 Taptic 旋钮 + 剪辑/缩放/标签高频快捷）**、**`iPad 随行台`**、**`Android 平板`**、**`Android TV`** 与 5 套游戏手柄；所有面板组件（触控板、子面板入口、空鼠指示板、**`CoreHaptics` 机械棘轮 Taptic 旋钮**、鼠标键、快捷键、物理按键、媒体键）均可在 5×12 网格上自由增删、拖放与 `A×B` 尺寸缩放（支持真实按键按下/抬起保持）；面板库支持 **置顶常用面板、二级分组、跨操作系统共享自定义面板** 以及可选的专属系统标签（Mac/Windows/iPad/Android 专用）。
- **三支柱控制中心与顶栏快捷掌控**：统一收口为 **`设备 | 面板 | 设置`** 三支柱结构（iPhone 分段切换、iPad 原生双栏 `NavigationSplitView`），顶栏提供主机快捷切换弹窗（`HostLinkControlSheet`，固定底部不裁切「管理设备 / 释放卡键 / 暂停」快捷条）、2 步极简新设备配对引导以及 1 屏「常用手感速调」设置首页；全站界面（触控板、空鼠雷达、游戏手柄外观、实体键盘与全部弹窗）均完整适配 **iOS / iPadOS 系统浅色与深色模式**。
- **可拖动悬浮控制层**：轻点展开毛玻璃快捷面板，自由切换控制面、主机焦点与灵敏度，拖动可吸附至屏幕四边。

### 2. 标准 BLE HID 协议栈（`Packages/BLEHIDOpenCore`）
内置 **5 种 HID Profile**：
- **全平台键鼠与媒体（`universalComposite`，默认）**：键盘 + 相对鼠标 + 电池 + 16-bit Consumer Media，兼顾 iPadOS / macOS / Windows / Linux / Android 兼容性（Keyboard 置于 Mouse 之前，确保 iPadOS `backboardd` 正确接管系统快捷键）。
- **桌面增强（`desktopProComposite`）**：面向 macOS / Windows，完整暴露相对鼠标、16-bit 绝对指针（Report ID 8）与 SDL3 标准游戏手柄。
- **极简纯键鼠（`keyboardMouseOnly`）**：面向严格主机或 BIOS 环境。
- **纯游戏手柄（`gamepadOnly`）**：无冲突 SDL3 标准 HID 布局，推荐用于 Windows / iPadOS。
- **Xbox Series X 原生（`xboxSeriesXNative`）**：模拟 Model 1914（`0x045E:0x0B13`），推荐用于 macOS / Linux。

其他核心能力：
- **多主机独占路由与 OS 自动识别**：可同时保持多台主机蓝牙连接，但输入始终仅路由至当前选中的唯一主机，并按 `macOS` / `iPadOS` / `Windows` / `Android 平板` / `Android 电视` 自动适配快捷键与多指手势。
- **纯前台低权限运行、官方版本检测与中英双语**：仅申请蓝牙权限，不声明后台运行模式，不采集任何个人数据（详见 [隐私政策](./PRIVACY.md)）；内置基于 Apple App Store Lookup API 的无打扰软件更新检测（顶栏圆形角标 + 24 小时节流 + 设置页手动「检查更新」）；iOS App 与 Windows「BT 外设助手」均全面支持 **简体中文 / English 双语**（默认跟随系统语言，并可在设置页或托盘/状态窗口即时切换）。

### 3. Windows 蓝牙保活助手 — 「BT 外设助手」（`WindowsCompanion/`）
Windows 10/11 原生 `BthLEEnum` 在手机 App 强退、休眠或 iOS 15 分钟蓝牙地址轮换后，容易让 HID 设备节点进入 `CM_PROB_PHANTOM` 幽灵状态或 `Code 10` 驱动异常。开源配套的 `.NET 8` 托盘应用 **「BT 外设助手」** 提供首次引导与实时状态面板、蓝牙开关动态感知、反向 BLE 唤醒信标（`7E57C0DE-1812-4A4B-9C5D-B7D3E1000099`）、连续超时主动重配指引（一键直达 Windows 蓝牙设置）及一键复制诊断报告，支持免装运行时的单文件打包。详情见 [`WindowsCompanion/README.md`](./WindowsCompanion/README.md)。

---

## 目录结构

```text
bluetooth-device-open/
├── project.yml                         # XcodeGen 工程配置（iOS Target: BluetoothDevicesOpen）
├── scripts/generate.sh                 # 生成 BluetoothDevicesOpen.xcodeproj
├── Packages/
│   └── BLEHIDOpenCore/                     # 纯 Swift BLE HID 协议栈、手势与体感解算引擎（含单元测试）
├── App/                                # iOS 17+ SwiftUI 应用（BT 外设 · 纯前台模式）
├── WindowsCompanion/                   # Windows 10/11 .NET 8 蓝牙重连守护程序（含 xUnit 测试）
├── docs/
│   ├── platform-compatibility.md       # Windows / Android / iPadOS / macOS / CoreBluetooth 实测兼容手册
│   └── site/                           # 开源版独立中英双语 + 深浅色静态官网（含隐私政策、技术支持与 Windows 助手下载，可直接开 GitHub Pages）
├── PRIVACY.md                          # 隐私政策（供 App Store 上架使用）
└── LICENSE                             # GNU General Public License v3.0
```

---

## 快速开始

### 环境要求
- macOS + Xcode 16+（Swift 6）
- [XcodeGen](https://github.com/yonaskolb/XcodeGen)（`brew install xcodegen`）
- 真机调试需要开启蓝牙的 iPhone 或 iPad（iOS 模拟器不支持 BLE 外设广播）

### 运行核心单元测试
```bash
swift test --package-path Packages/BLEHIDOpenCore
```

### 生成 Xcode 工程并构建
```bash
./scripts/generate.sh
open BluetoothDevicesOpen.xcodeproj
```

或在命令行编译 iOS 模拟器目标：
```bash
xcodebuild -project BluetoothDevicesOpen.xcodeproj -scheme BluetoothDevicesOpen -configuration Debug -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

### 构建、测试并打包 Windows「BT 外设助手」（Windows + .NET 8 SDK）
```powershell
dotnet test WindowsCompanion\BTDevicesCompanion.sln
.\WindowsCompanion\scripts\publish.ps1
```

---

## 与「BT 外设 Pro」的关系

- **BT 外设（本开源项目 · 免费）**：专注 **100% 标准纯蓝牙 BLE HID** 外设体验与 Windows 蓝牙重连守护，无需在目标主机安装伴侣驱动，遵循 GPL-3.0 开源并计划免费上架 App Store。
- **BT 外设 Pro（闭源商业版）**：在纯蓝牙外设之上额外提供局域网 / USB / AWDL 电脑伴侣生态（**实时镜像画板与电脑屏幕悬浮批注/激光笔**、**AI Agent 自定义专属面板与复古/工业质感主题**、**120Hz 原生平滑触控板 + 双指捏合缩放 + 全语种系统输入法与语音听写直输**、**全双工无线耳麦 & 麦克风桥接（支持桌面端总开关授权与按需接管）**、**跨端剪贴板/自动多语种 OCR 识字/Mac 拖拽互传文件**、**后台保活与灵动岛状态显示**及应用感知自动切面板等高级特性）。

---

## 开源协议

本项目基于 [GNU General Public License v3.0](./LICENSE) 开源。
