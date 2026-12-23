import Foundation

/// USB HID 1.11 Report Descriptor definitions for the composite Bluetooth
/// Keyboard + Mouse + Battery peripheral.
public enum HIDReportDescriptor {
    /// Report ID 1 — Relative Mouse (5 bytes input: buttons, dx, dy, wheel, acPan).
    ///
    /// Layout:
    /// - Byte 0: Bits 0..2 = Buttons 1..3 (Left, Right, Middle), Bits 3..7 = constant padding
    /// - Byte 1: Relative X (-127...127)
    /// - Byte 2: Relative Y (-127...127)
    /// - Byte 3: Relative Vertical Wheel (-127...127), standard 1:1 Logical/Physical range
    /// - Byte 4: Relative Horizontal AC Pan (-127...127), Consumer 0x0238, standard 1:1 range
    ///
    /// Note: Never declare `Physical Minimum (-1)` / `Physical Maximum (1)` on Wheel or AC Pan.
    /// Windows `mouhid.sys` reads both usages via `HidP_GetScaledUsageValue`, whose integer scaling
    /// `-1 + ((v + 127) * 2) / 254` maps every negative delta (-127...-1) to -1 while truncating
    /// every positive delta (+1...+126) to 0, breaking upward and rightward scrolling on Windows.
    public static let mouse: [UInt8] = [
        0x05, 0x01,             // Usage Page (Generic Desktop)
        0x09, 0x02,             // Usage (Mouse)
        0xA1, 0x01,             // Collection (Application)
        0x85, HIDReportID.mouse.rawValue, // Report ID (1)
        0x09, 0x01,             //   Usage (Pointer)
        0xA1, 0x00,             //   Collection (Physical)
        0x05, 0x09,             //     Usage Page (Button)
        0x19, 0x01,             //     Usage Minimum (Button 1)
        0x29, 0x03,             //     Usage Maximum (Button 3)
        0x15, 0x00,             //     Logical Minimum (0)
        0x25, 0x01,             //     Logical Maximum (1)
        0x95, 0x03,             //     Report Count (3)
        0x75, 0x01,             //     Report Size (1)
        0x81, 0x02,             //     Input (Data, Variable, Absolute)
        0x95, 0x01,             //     Report Count (1)
        0x75, 0x05,             //     Report Size (5)
        0x81, 0x03,             //     Input (Constant, Variable, Absolute) - padding
        0x05, 0x01,             //     Usage Page (Generic Desktop)
        0x09, 0x30,             //     Usage (X)
        0x09, 0x31,             //     Usage (Y)
        0x15, 0x81,             //     Logical Minimum (-127)
        0x25, 0x7F,             //     Logical Maximum (127)
        0x75, 0x08,             //     Report Size (8)
        0x95, 0x02,             //     Report Count (2)
        0x81, 0x06,             //     Input (Data, Variable, Relative)
        0x09, 0x38,             //     Usage (Wheel)
        0x95, 0x01,             //     Report Count (1)
        0x81, 0x06,             //     Input (Data, Variable, Relative)
        0x05, 0x0C,             //     Usage Page (Consumer)
        0x0A, 0x38, 0x02,       //     Usage (AC Pan)
        0x95, 0x01,             //     Report Count (1)
        0x81, 0x06,             //     Input (Data, Variable, Relative)
        0xC0,                   //   End Collection (Physical)
        0xC0                    // End Collection (Application)
    ]

    /// Report ID 2 (Input, 8 bytes) & Report ID 3 (Output, 1 byte) — Standard 6KRO Keyboard + LEDs.
    ///
    /// Input layout (8 bytes):
    /// - Byte 0: Modifier bitmask (Left/Right Ctrl, Shift, Alt, GUI)
    /// - Byte 1: Reserved (0x00)
    /// - Bytes 2..7: Up to 6 simultaneous Usage Page 0x07 keycodes (0x00..0xDD)
    ///
    /// Output layout (1 byte):
    /// - Bits 0..4: Num Lock, Caps Lock, Scroll Lock, Compose, Kana LEDs
    /// - Bits 5..7: Constant padding
    public static let keyboard: [UInt8] = [
        0x05, 0x01,             // Usage Page (Generic Desktop)
        0x09, 0x06,             // Usage (Keyboard)
        0xA1, 0x01,             // Collection (Application)
        0x85, HIDReportID.keyboard.rawValue, // Report ID (2)
        0x05, 0x07,             //   Usage Page (Keyboard/Keypad)
        0x19, 0xE0,             //   Usage Minimum (Keyboard LeftControl)
        0x29, 0xE7,             //   Usage Maximum (Keyboard RightGUI)
        0x15, 0x00,             //   Logical Minimum (0)
        0x25, 0x01,             //   Logical Maximum (1)
        0x75, 0x01,             //   Report Size (1)
        0x95, 0x08,             //   Report Count (8)
        0x81, 0x02,             //   Input (Data, Variable, Absolute) - modifiers
        0x95, 0x01,             //   Report Count (1)
        0x75, 0x08,             //   Report Size (8)
        0x81, 0x01,             //   Input (Constant, Array, Absolute) - reserved byte
        0x95, 0x06,             //   Report Count (6)
        0x75, 0x08,             //   Report Size (8)
        0x15, 0x00,             //   Logical Minimum (0)
        0x25, 0xDD,             //   Logical Maximum (221)
        0x05, 0x07,             //   Usage Page (Keyboard/Keypad)
        0x19, 0x00,             //   Usage Minimum (0)
        0x29, 0xDD,             //   Usage Maximum (221)
        0x81, 0x00,             //   Input (Data, Array, Absolute) - 6 key slots
        0x85, HIDReportID.keyboardLEDs.rawValue, // Report ID (3)
        0x05, 0x08,             //   Usage Page (LEDs)
        0x19, 0x01,             //   Usage Minimum (Num Lock)
        0x29, 0x05,             //   Usage Maximum (Kana)
        0x95, 0x05,             //   Report Count (5)
        0x75, 0x01,             //   Report Size (1)
        0x15, 0x00,             //   Logical Minimum (0)
        0x25, 0x01,             //   Logical Maximum (1)
        0x91, 0x02,             //   Output (Data, Variable, Absolute) - 5 LED bits
        0x95, 0x01,             //   Report Count (1)
        0x75, 0x03,             //   Report Size (3)
        0x91, 0x03,             //   Output (Constant, Variable, Absolute) - padding
        0xC0                    // End Collection (Application)
    ]

    /// Report ID 4 — Battery Strength (1 byte unsigned 0...100), linked via External Report Reference.
    public static let battery: [UInt8] = [
        0x05, 0x0C,             // Usage Page (Consumer)
        0x09, 0x01,             // Usage (Consumer Control)
        0xA1, 0x01,             // Collection (Application)
        0x85, HIDReportID.battery.rawValue, // Report ID (4)
        0x05, 0x06,             //   Usage Page (Generic Device Controls)
        0x09, 0x20,             //   Usage (Battery Strength)
        0x15, 0x00,             //   Logical Minimum (0)
        0x25, 0x64,             //   Logical Maximum (100)
        0x75, 0x08,             //   Report Size (8)
        0x95, 0x01,             //   Report Count (1)
        0x81, 0x02,             //   Input (Data, Variable, Absolute)
        0xC0                    // End Collection (Application)
    ]

    /// Report ID 5 — Consumer Control (2-byte 16-bit Consumer Usage 0x0000...0x03FF).
    public static let consumerControl: [UInt8] = [
        0x05, 0x0C,             // Usage Page (Consumer)
        0x09, 0x01,             // Usage (Consumer Control)
        0xA1, 0x01,             // Collection (Application)
        0x85, HIDReportID.consumerControl.rawValue, // Report ID (5)
        0x15, 0x00,             //   Logical Minimum (0)
        0x26, 0xFF, 0x03,       //   Logical Maximum (0x03FF)
        0x19, 0x00,             //   Usage Minimum (0x0000)
        0x2A, 0xFF, 0x03,       //   Usage Maximum (0x03FF)
        0x75, 0x10,             //   Report Size (16)
        0x95, 0x01,             //   Report Count (1)
        0x81, 0x00,             //   Input (Data, Array, Absolute)
        0xC0                    // End Collection (Application)
    ]

    /// Builds the exact Xbox Series X (Model 1914) BLE HID Gamepad collection with configurable
    /// Input and Output Report IDs (0x01/0x03 for native Xbox Series X mode, 0x06/0x07 for composite).
    public static func makeXbox1914Gamepad(inputReportID: UInt8, outputReportID: UInt8) -> [UInt8] {
        [
            0x05, 0x01,                     // Usage Page (Generic Desktop)
            0x09, 0x05,                     // Usage (Game Pad)
            0xA1, 0x01,                     // Collection (Application)
            0x85, inputReportID,            //   Report ID (input)
            // Left Stick: X, Y (2 x 16-bit unsigned 0...65535, center 0x8000)
            0x09, 0x01,                     //   Usage (Pointer)
            0xA1, 0x00,                     //   Collection (Physical)
            0x09, 0x30,                     //     Usage (X)
            0x09, 0x31,                     //     Usage (Y)
            0x15, 0x00,                     //     Logical Minimum (0)
            0x27, 0xFF, 0xFF, 0x00, 0x00,   //     Logical Maximum (65535)
            0x95, 0x02,                     //     Report Count (2)
            0x75, 0x10,                     //     Report Size (16)
            0x81, 0x02,                     //     Input (Data, Var, Abs)
            0xC0,                           //   End Collection (Physical)
            // Right Stick: Z, Rz (2 x 16-bit unsigned 0...65535, center 0x8000)
            0x09, 0x01,                     //   Usage (Pointer)
            0xA1, 0x00,                     //   Collection (Physical)
            0x09, 0x32,                     //     Usage (Z)
            0x09, 0x35,                     //     Usage (Rz)
            0x15, 0x00,                     //     Logical Minimum (0)
            0x27, 0xFF, 0xFF, 0x00, 0x00,   //     Logical Maximum (65535)
            0x95, 0x02,                     //     Report Count (2)
            0x75, 0x10,                     //     Report Size (16)
            0x81, 0x02,                     //     Input (Data, Var, Abs)
            0xC0,                           //   End Collection (Physical)
            // Left Trigger (Brake): 10-bit 0...1023 + 6-bit padding
            0x05, 0x02,                     //   Usage Page (Simulation Controls)
            0x09, 0xC5,                     //   Usage (Brake)
            0x15, 0x00,                     //   Logical Minimum (0)
            0x26, 0xFF, 0x03,               //   Logical Maximum (1023)
            0x95, 0x01,                     //   Report Count (1)
            0x75, 0x0A,                     //   Report Size (10)
            0x81, 0x02,                     //   Input (Data, Var, Abs)
            0x15, 0x00,                     //   Logical Minimum (0)
            0x25, 0x00,                     //   Logical Maximum (0)
            0x75, 0x06,                     //   Report Size (6)
            0x95, 0x01,                     //   Report Count (1)
            0x81, 0x03,                     //   Input (Const, Var, Abs)
            // Right Trigger (Accelerator): 10-bit 0...1023 + 6-bit padding
            0x05, 0x02,                     //   Usage Page (Simulation Controls)
            0x09, 0xC4,                     //   Usage (Accelerator)
            0x15, 0x00,                     //   Logical Minimum (0)
            0x26, 0xFF, 0x03,               //   Logical Maximum (1023)
            0x95, 0x01,                     //   Report Count (1)
            0x75, 0x0A,                     //   Report Size (10)
            0x81, 0x02,                     //   Input (Data, Var, Abs)
            0x15, 0x00,                     //   Logical Minimum (0)
            0x25, 0x00,                     //   Logical Maximum (0)
            0x75, 0x06,                     //   Report Size (6)
            0x95, 0x01,                     //   Report Count (1)
            0x81, 0x03,                     //   Input (Const, Var, Abs)
            // D-Pad Hat Switch: 4-bit (1...8, 0 = centered Null State) + 4-bit padding
            0x05, 0x01,                     //   Usage Page (Generic Desktop)
            0x09, 0x39,                     //   Usage (Hat Switch)
            0x15, 0x01,                     //   Logical Minimum (1)
            0x25, 0x08,                     //   Logical Maximum (8)
            0x35, 0x00,                     //   Physical Minimum (0)
            0x46, 0x3B, 0x01,               //   Physical Maximum (315)
            0x66, 0x14, 0x00,               //   Unit (Eng Rot: Degrees)
            0x75, 0x04,                     //   Report Size (4)
            0x95, 0x01,                     //   Report Count (1)
            0x81, 0x42,                     //   Input (Data, Var, Abs, Null State)
            0x75, 0x04,                     //   Report Size (4)
            0x95, 0x01,                     //   Report Count (1)
            0x15, 0x00,                     //   Logical Minimum (0)
            0x25, 0x00,                     //   Logical Maximum (0)
            0x35, 0x00,                     //   Physical Minimum (0)
            0x45, 0x00,                     //   Physical Maximum (0)
            0x65, 0x00,                     //   Unit (None)
            0x81, 0x03,                     //   Input (Const, Var, Abs)
            // Buttons 1..15 (15 bits + 1 bit padding = 2 bytes, Xbox 1914 bitmask)
            0x05, 0x09,                     //   Usage Page (Button)
            0x19, 0x01,                     //   Usage Minimum (Button 1)
            0x29, 0x0F,                     //   Usage Maximum (Button 15)
            0x15, 0x00,                     //   Logical Minimum (0)
            0x25, 0x01,                     //   Logical Maximum (1)
            0x75, 0x01,                     //   Report Size (1)
            0x95, 0x0F,                     //   Report Count (15)
            0x81, 0x02,                     //   Input (Data, Var, Abs)
            0x15, 0x00,                     //   Logical Minimum (0)
            0x25, 0x00,                     //   Logical Maximum (0)
            0x75, 0x01,                     //   Report Size (1)
            0x95, 0x01,                     //   Report Count (1)
            0x81, 0x03,                     //   Input (Const, Var, Abs)
            // Share / Capture button (Consumer Record 0x00B2, 1 bit + 7 bits padding)
            0x05, 0x0C,                     //   Usage Page (Consumer)
            0x0A, 0xB2, 0x00,               //   Usage (Record / Share)
            0x15, 0x00,                     //   Logical Minimum (0)
            0x25, 0x01,                     //   Logical Maximum (1)
            0x95, 0x01,                     //   Report Count (1)
            0x75, 0x01,                     //   Report Size (1)
            0x81, 0x02,                     //   Input (Data, Var, Abs)
            0x15, 0x00,                     //   Logical Minimum (0)
            0x25, 0x00,                     //   Logical Maximum (0)
            0x75, 0x07,                     //   Report Size (7)
            0x95, 0x01,                     //   Report Count (1)
            0x81, 0x03,                     //   Input (Const, Var, Abs)
            // Output Report — 8-byte Xbox PID Set Effect Rumble
            0x05, 0x0F,                     //   Usage Page (Physical Interface Device)
            0x09, 0x21,                     //   Usage (Set Effect Report)
            0x85, outputReportID,           //   Report ID (output)
            0xA1, 0x02,                     //   Collection (Logical)
            0x09, 0x97,                     //     Usage (DC Enable Actuators)
            0x15, 0x00,                     //     Logical Minimum (0)
            0x25, 0x01,                     //     Logical Maximum (1)
            0x75, 0x04,                     //     Report Size (4)
            0x95, 0x01,                     //     Report Count (1)
            0x91, 0x02,                     //     Output (Data, Var, Abs)
            0x15, 0x00,                     //     Logical Minimum (0)
            0x25, 0x00,                     //     Logical Maximum (0)
            0x75, 0x04,                     //     Report Size (4)
            0x95, 0x01,                     //     Report Count (1)
            0x91, 0x03,                     //     Output (Const, Var, Abs)
            0x09, 0x70,                     //     Usage (Magnitude)
            0x15, 0x00,                     //     Logical Minimum (0)
            0x25, 0x64,                     //     Logical Maximum (100)
            0x75, 0x08,                     //     Report Size (8)
            0x95, 0x04,                     //     Report Count (4) - LT, RT, weak, strong
            0x91, 0x02,                     //     Output (Data, Var, Abs)
            0x09, 0x50,                     //     Usage (Duration)
            0x66, 0x01, 0x10,               //     Unit (SI Linear: Seconds)
            0x55, 0x0E,                     //     Unit Exponent (-2 = 10ms)
            0x15, 0x00,                     //     Logical Minimum (0)
            0x26, 0xFF, 0x00,               //     Logical Maximum (255)
            0x75, 0x08,                     //     Report Size (8)
            0x95, 0x01,                     //     Report Count (1)
            0x91, 0x02,                     //     Output (Data, Var, Abs)
            0x09, 0xA7,                     //     Usage (Start Delay)
            0x15, 0x00,                     //     Logical Minimum (0)
            0x26, 0xFF, 0x00,               //     Logical Maximum (255)
            0x75, 0x08,                     //     Report Size (8)
            0x95, 0x01,                     //     Report Count (1)
            0x91, 0x02,                     //     Output (Data, Var, Abs)
            0x65, 0x00,                     //     Unit (None)
            0x55, 0x00,                     //     Unit Exponent (0)
            0x09, 0x7C,                     //     Usage (Loop Count)
            0x15, 0x00,                     //     Logical Minimum (0)
            0x26, 0xFF, 0x00,               //     Logical Maximum (255)
            0x75, 0x08,                     //     Report Size (8)
            0x95, 0x01,                     //     Report Count (1)
            0x91, 0x02,                     //     Output (Data, Var, Abs)
            0xC0,                           //   End Collection (Logical)
            0xC0                            // End Collection (Application)
        ]
    }

    /// Builds a collision-free Standard HID Gamepad collection aligned 1:1 with SDL3 / Windows WGI / DirectInput.
    ///
    /// Each of the 6 axes (`X, Y, Z, Rz, Rx, Ry`) is emitted in its own 1-count INPUT item so Windows
    /// `hidparse.sys` preserves exact declaration order (`axis[0..5] = LX, LY, RX, RY, LT, RT`) instead
    /// of reversing usages within a multi-usage item, and avoids DirectInput Brake/Accelerator axis collisions.
    public static func makeSDLStandardGamepad(inputReportID: UInt8, outputReportID: UInt8) -> [UInt8] {
        [
            0x05, 0x01,                     // Usage Page (Generic Desktop)
            0x09, 0x05,                     // Usage (Game Pad)
            0xA1, 0x01,                     // Collection (Application)
            0x85, inputReportID,            //   Report ID (input)
            0xA1, 0x00,                     //   Collection (Physical)
            // 6 separate 16-bit Generic Desktop axes (0...65535): X, Y, Z, Rz, Rx, Ry
            0x05, 0x01,                     //     Usage Page (Generic Desktop)
            0x15, 0x00,                     //     Logical Minimum (0)
            0x27, 0xFF, 0xFF, 0x00, 0x00,   //     Logical Maximum (65535)
            0x75, 0x10,                     //     Report Size (16)
            0x95, 0x01,                     //     Report Count (1)
            0x09, 0x30, 0x81, 0x02,         //     Axis 0: Usage (X)  - Left Stick X
            0x09, 0x31, 0x81, 0x02,         //     Axis 1: Usage (Y)  - Left Stick Y
            0x09, 0x32, 0x81, 0x02,         //     Axis 2: Usage (Z)  - Right Stick X
            0x09, 0x35, 0x81, 0x02,         //     Axis 3: Usage (Rz) - Right Stick Y
            0x09, 0x33, 0x81, 0x02,         //     Axis 4: Usage (Rx) - Left Trigger (LT / ZL)
            0x09, 0x34, 0x81, 0x02,         //     Axis 5: Usage (Ry) - Right Trigger (RT / ZR)
            // D-Pad Hat Switch (4-bit: 1...8, 0 = centered Null State) + 4-bit padding
            0x09, 0x39,                     //     Usage (Hat Switch)
            0x15, 0x01,                     //     Logical Minimum (1)
            0x25, 0x08,                     //     Logical Maximum (8)
            0x35, 0x00,                     //     Physical Minimum (0)
            0x46, 0x3B, 0x01,               //     Physical Maximum (315)
            0x66, 0x14, 0x00,               //     Unit (Eng Rot: Degrees)
            0x75, 0x04,                     //     Report Size (4)
            0x95, 0x01,                     //     Report Count (1)
            0x81, 0x42,                     //     Input (Data, Var, Abs, Null State)
            0x15, 0x00,                     //     Logical Minimum (0)
            0x25, 0x00,                     //     Logical Maximum (0)
            0x35, 0x00,                     //     Physical Minimum (0)
            0x45, 0x00,                     //     Physical Maximum (0)
            0x65, 0x00,                     //     Unit (None)
            0x75, 0x04,                     //     Report Size (4)
            0x95, 0x01,                     //     Report Count (1)
            0x81, 0x03,                     //     Input (Const, Var, Abs) - padding
            // 16 contiguous buttons (Button 1..16 -> indices 0..15 matching SDL_GamepadButton)
            0x05, 0x09,                     //     Usage Page (Button)
            0x19, 0x01,                     //     Usage Minimum (Button 1)
            0x29, 0x10,                     //     Usage Maximum (Button 16)
            0x15, 0x00,                     //     Logical Minimum (0)
            0x25, 0x01,                     //     Logical Maximum (1)
            0x75, 0x01,                     //     Report Size (1)
            0x95, 0x10,                     //     Report Count (16)
            0x81, 0x02,                     //     Input (Data, Var, Abs)
            0xC0,                           //   End Collection (Physical)
            // Output Report — 8-byte PID Set Effect Rumble
            0x05, 0x0F,                     //   Usage Page (Physical Interface Device)
            0x09, 0x21,                     //   Usage (Set Effect Report)
            0x85, outputReportID,           //   Report ID (output)
            0xA1, 0x02,                     //   Collection (Logical)
            0x09, 0x97,                     //     Usage (DC Enable Actuators)
            0x15, 0x00, 0x25, 0x01,
            0x75, 0x04, 0x95, 0x01, 0x91, 0x02,
            0x15, 0x00, 0x25, 0x00,
            0x75, 0x04, 0x95, 0x01, 0x91, 0x03,
            0x09, 0x70,                     //     Usage (Magnitude)
            0x15, 0x00, 0x25, 0x64,
            0x75, 0x08, 0x95, 0x04, 0x91, 0x02,
            0x09, 0x50,                     //     Usage (Duration)
            0x66, 0x01, 0x10, 0x55, 0x0E,
            0x15, 0x00, 0x26, 0xFF, 0x00,
            0x75, 0x08, 0x95, 0x01, 0x91, 0x02,
            0x09, 0xA7,                     //     Usage (Start Delay)
            0x75, 0x08, 0x95, 0x01, 0x91, 0x02,
            0x65, 0x00, 0x55, 0x00,
            0x09, 0x7C,                     //     Usage (Loop Count)
            0x75, 0x08, 0x95, 0x01, 0x91, 0x02,
            0xC0,                           //   End Collection (Logical)
            0xC0                            // End Collection (Application)
        ]
    }

    /// Report ID 8 — Pure Absolute Pointer (5 bytes input: dummy Button 8 pad byte, abs X 0...32767, abs Y 0...32767).
    ///
    /// Why Button 8 (usage 0x08) instead of Buttons 1..3:
    /// - macOS `IOHIDEventDriver::handleRelativeReport` merges every `kHIDPage_Button` element across
    ///   all Report IDs into `_relative.elements` and overwrites bits via `setButtonState`. Declaring
    ///   Buttons 1..3 on Report ID 8 caused macOS to overwrite Report ID 1's Left/Right/Middle clicks
    ///   back to 0, breaking buttons across Trackpad & Combo modes.
    /// - Windows `mouhid.sys` requires `NumberOfButtons > 0` on a `Usage (Mouse)` top-level collection.
    /// - Declaring a single non-overlapping dummy Button 8 (bit 7, always 0) satisfies Windows while
    ///   keeping Buttons 1..3 (bits 0..2) and Wheel exclusively on Report ID 1 (Relative Mouse).
    /// - Each axis is declared in its own 1-count INPUT item to prevent Windows hidparse usage reversal.
    public static let absoluteMouse: [UInt8] = [
        0x05, 0x01,             // Usage Page (Generic Desktop)
        0x09, 0x02,             // Usage (Mouse)
        0xA1, 0x01,             // Collection (Application)
        0x85, HIDReportID.absoluteMouse.rawValue, // Report ID (8)
        0x09, 0x01,             //   Usage (Pointer)
        0xA1, 0x00,             //   Collection (Physical)
        // Non-overlapping dummy Button 8 (1 bit, always 0) + 7 bits padding (1 byte)
        0x05, 0x09,             //     Usage Page (Button)
        0x19, 0x08,             //     Usage Minimum (Button 8)
        0x29, 0x08,             //     Usage Maximum (Button 8)
        0x15, 0x00,             //     Logical Minimum (0)
        0x25, 0x01,             //     Logical Maximum (1)
        0x95, 0x01,             //     Report Count (1)
        0x75, 0x01,             //     Report Size (1)
        0x81, 0x02,             //     Input (Data, Variable, Absolute)
        0x95, 0x01,             //     Report Count (1)
        0x75, 0x07,             //     Report Size (7)
        0x81, 0x03,             //     Input (Constant, Variable, Absolute) - padding
        // Absolute X & Y: separate 16-bit unsigned 0...32767 items (4 bytes)
        0x05, 0x01,             //     Usage Page (Generic Desktop)
        0x15, 0x00,             //     Logical Minimum (0)
        0x26, 0xFF, 0x7F,       //     Logical Maximum (32767)
        0x35, 0x00,             //     Physical Minimum (0)
        0x46, 0xFF, 0x7F,       //     Physical Maximum (32767)
        0x75, 0x10,             //     Report Size (16)
        0x95, 0x01,             //     Report Count (1)
        0x09, 0x30,             //     Usage (X)
        0x81, 0x02,             //     Input (Data, Variable, Absolute)
        0x09, 0x31,             //     Usage (Y)
        0x81, 0x02,             //     Input (Data, Variable, Absolute)
        0xC0,                   //   End Collection (Physical)
        0xC0                    // End Collection (Application)
    ]

    /// Gamepad collection for Composite mode (Report IDs 6 & 7, SDL3-standard layout).
    public static let gamepad: [UInt8] = makeSDLStandardGamepad(
        inputReportID: HIDReportID.gamepad.rawValue,
        outputReportID: HIDReportID.gamepadRumble.rawValue
    )

    /// Minimal Keyboard + Relative Mouse Report Map (no second Mouse TLC or Gamepad)
    /// for maximum compatibility with strict hosts such as iPadOS and BIOS.
    ///
    /// Note: `keyboard` MUST precede `mouse` so Apple's `AppleUserHIDEventDriver` assigns
    /// `PrimaryUsage = 0x06 (Keyboard)`. If `mouse` comes first (`PrimaryUsage = 0x02`), iPadOS
    /// `backboardd` logs `Ignoring service with secondary keyboard usage`, which disables global
    /// system shortcuts (`⌘+Tab`, `⌘+H`) inside foreground apps and makes `SpringBoard` drop `AC Home`.
    public static let keyboardAndMouseReportMap: Data = Data(keyboard + mouse + battery)

    /// Cross-platform default Report Map combining Keyboard + LEDs, Relative Mouse, Battery, and Consumer Media.
    /// Empirically verified on iPadOS, macOS, Windows, and Linux (excludes Absolute Mouse Report ID 8 and
    /// composite Gamepad, both of which cause iPadOS's `IOHIDEventDriver` to reject the entire device).
    /// `keyboard` precedes `mouse` so iPadOS attaches `BKKeyboardHIDEventProcessor` alongside `BKMousePointer`.
    public static let universalCompositeReportMap: Data = Data(
        keyboard + mouse + battery + consumerControl
    )

    /// Full desktop Report Map combining Keyboard + LEDs, Relative Mouse, Absolute Mouse (Report ID 8),
    /// Battery, Consumer Media, and SDL3-standard Gamepad for macOS / Windows hosts.
    public static let desktopProCompositeReportMap: Data = Data(
        keyboard + mouse + absoluteMouse + battery + consumerControl + gamepad
    )

    /// Dedicated SDL3-standard Gamepad Report Map (Report ID 0x01 Input 15B + Report ID 0x03 Output 8B Rumble).
    public static let sdlStandardGamepadReportMap: Data = Data(
        makeSDLStandardGamepad(inputReportID: 0x01, outputReportID: 0x03)
    )

    /// Native Xbox Series X (Model 1914) BLE Report Map (Report ID 0x01 Input 16B + Report ID 0x03 Output 8B Rumble).
    public static let xboxSeriesX1914ReportMap: Data = Data(
        makeXbox1914Gamepad(inputReportID: 0x01, outputReportID: 0x03)
    )

    /// Ordered Report characteristics for the minimal Keyboard + Mouse profile.
    public static let hidServiceReports: [HIDReportReference] = [
        HIDReportReference(reportID: .mouse, reportType: .input),
        HIDReportReference(reportID: .keyboard, reportType: .input),
        HIDReportReference(reportID: .keyboardLEDs, reportType: .output)
    ]

    /// Ordered Report characteristics for the cross-platform Universal (Keyboard + Mouse + Media) profile.
    public static let universalHIDServiceReports: [HIDReportReference] = [
        HIDReportReference(reportID: .mouse, reportType: .input),
        HIDReportReference(reportID: .keyboard, reportType: .input),
        HIDReportReference(reportID: .keyboardLEDs, reportType: .output),
        HIDReportReference(reportID: .consumerControl, reportType: .input)
    ]

    /// Ordered Report characteristics for the Desktop Pro profile (adds Absolute Mouse + Gamepad).
    public static let desktopProHIDServiceReports: [HIDReportReference] = [
        HIDReportReference(reportID: .mouse, reportType: .input),
        HIDReportReference(reportID: .absoluteMouse, reportType: .input),
        HIDReportReference(reportID: .keyboard, reportType: .input),
        HIDReportReference(reportID: .keyboardLEDs, reportType: .output),
        HIDReportReference(reportID: .consumerControl, reportType: .input),
        HIDReportReference(reportID: .gamepad, reportType: .input),
        HIDReportReference(reportID: .gamepadRumble, reportType: .output)
    ]

    /// Ordered Report characteristics for native Xbox Series X 1914 Gamepad mode (Report ID 0x01 & 0x03).
    public static let xboxSeriesXServiceReports: [HIDReportReference] = [
        HIDReportReference(rawReportID: 0x01, reportType: .input),
        HIDReportReference(rawReportID: 0x03, reportType: .output)
    ]
}
