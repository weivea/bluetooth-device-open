# 隐私政策 / Privacy Policy

**适用应用**：BT 外设（`io.github.weivea.bluetooth-devices-open`）

**最后更新日期**：2026 年 12 月

## 中文说明

**BT 外设** 是一款纯本地、基于标准低功耗蓝牙（BLE HID）的开源无线外设应用。我们高度重视您的隐私：

1. **零数据收集与零网络上传**：本应用不包含任何第三方分析 SDK、广告 SDK 或追踪组件，不会将您的按键、指针操作、设备名称或使用记录上传至任何服务器。
2. **仅使用必要的蓝牙权限**：本应用仅请求系统蓝牙权限（`NSBluetoothAlwaysUsageDescription`），用于在您主动打开应用时作为标准 BLE HID 外设向您配对的目标设备（Mac / iPad / Windows / Android 等）发送键盘、鼠标、媒体及游戏手柄控制信号。本应用仅在前台运行，不声明后台运行模式。
3. **本地偏好存储**：您的自定义面板布局、蓝牙显示名称、主机备注名、主机操作系统类型及操控灵敏度等设置均仅保存在设备本地的 `UserDefaults` 中，卸载应用即全部清除。
4. **剪贴板读取**：仅在您主动点击键盘工具栏中的「剪贴板」按钮时读取一次当前系统剪贴板中的英文/ASCII 文本并通过蓝牙发送到目标主机，不会在后台静默监听剪贴板。
5. **联系方式**：如对本隐私政策有任何疑问，请通过 GitHub 仓库 Issue 反馈：<https://github.com/weivea/bluetooth-device-open/issues>。

---

## English

**BT 外设** (`io.github.weivea.bluetooth-devices-open`) is an open-source, local-only Bluetooth Low Energy (BLE HID) peripheral application.

1. **No Data Collection**: The app does not include analytics, advertising, or tracking SDKs, and never transmits keystrokes, pointer movements, device identifiers, or usage telemetry to any server.
2. **Bluetooth Permission Only**: The app requests only Bluetooth permission (`NSBluetoothAlwaysUsageDescription`) to operate as a standard BLE HID keyboard, mouse/trackpad, media remote, and gamepad while running in the foreground.
3. **Local Storage**: All user preferences (custom panel layouts, Bluetooth advertising name, host aliases, host OS selection, and sensitivity settings) are stored strictly on-device in `UserDefaults`.
4. **On-Demand Clipboard Access**: System clipboard text is accessed only when you explicitly tap the Clipboard button in the keyboard toolbar to type ASCII characters over BLE HID.
5. **Contact**: For privacy questions or support, please open an issue at <https://github.com/weivea/bluetooth-device-open/issues>.
