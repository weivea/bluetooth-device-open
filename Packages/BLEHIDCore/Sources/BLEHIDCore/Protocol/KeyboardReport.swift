import Foundation

/// USB HID keyboard modifier bitmask (Byte 0 of 8-byte boot/report keyboard payload).
public struct KeyboardModifiers: OptionSet, Sendable, Hashable {
    public let rawValue: UInt8

    public init(rawValue: UInt8) {
        self.rawValue = rawValue
    }

    public static let leftControl  = KeyboardModifiers(rawValue: 1 << 0)
    public static let leftShift    = KeyboardModifiers(rawValue: 1 << 1)
    public static let leftAlt      = KeyboardModifiers(rawValue: 1 << 2)
    public static let leftGUI      = KeyboardModifiers(rawValue: 1 << 3)
    public static let rightControl = KeyboardModifiers(rawValue: 1 << 4)
    public static let rightShift   = KeyboardModifiers(rawValue: 1 << 5)
    public static let rightAlt     = KeyboardModifiers(rawValue: 1 << 6)
    public static let rightGUI     = KeyboardModifiers(rawValue: 1 << 7)
}

/// Keyboard indicator LEDs received from the host via Output Report ID 3 / Boot Output Report.
public struct KeyboardLEDState: OptionSet, Sendable, Hashable {
    public let rawValue: UInt8

    public init(rawValue: UInt8) {
        self.rawValue = rawValue & 0x1F
    }

    public static let numLock    = KeyboardLEDState(rawValue: 1 << 0)
    public static let capsLock   = KeyboardLEDState(rawValue: 1 << 1)
    public static let scrollLock = KeyboardLEDState(rawValue: 1 << 2)
    public static let compose    = KeyboardLEDState(rawValue: 1 << 3)
    public static let kana       = KeyboardLEDState(rawValue: 1 << 4)
}

/// USB HID Usage Page 0x07 (Keyboard/Keypad) keycodes.
public enum HIDKeyCode: UInt8, Sendable, Hashable, CaseIterable {
    // Letters (0x04 - 0x1D)
    case a = 0x04, b, c, d, e, f, g, h, i, j, k, l, m
    case n, o, p, q, r, s, t, u, v, w, x, y, z

    // Number row (0x1E - 0x27)
    case digit1 = 0x1E, digit2, digit3, digit4, digit5
    case digit6, digit7, digit8, digit9, digit0

    // Control & whitespace
    case `return`  = 0x28
    case escape    = 0x29
    case backspace = 0x2A
    case tab       = 0x2B
    case space     = 0x2C

    // Punctuation & symbols
    case minus        = 0x2D
    case equal        = 0x2E
    case leftBracket  = 0x2F
    case rightBracket = 0x30
    case backslash    = 0x31
    case semicolon    = 0x33
    case quote        = 0x34
    case grave        = 0x35
    case comma        = 0x36
    case period       = 0x37
    case slash        = 0x38
    case capsLock     = 0x39

    // Function keys (0x3A - 0x45)
    case f1 = 0x3A, f2, f3, f4, f5, f6
    case f7, f8, f9, f10, f11, f12

    // System & navigation cluster (0x46 - 0x52)
    case printScreen   = 0x46
    case scrollLock    = 0x47
    case pause         = 0x48
    case insert        = 0x49
    case home          = 0x4A
    case pageUp        = 0x4B
    case forwardDelete = 0x4C
    case end           = 0x4D
    case pageDown      = 0x4E
    case rightArrow    = 0x4F
    case leftArrow     = 0x50
    case downArrow     = 0x51
    case upArrow       = 0x52
}

/// 8-byte 6-Key Rollover (6KRO) HID keyboard input report matching Report ID 2 and Boot Keyboard.
public struct KeyboardReport: Sendable, Equatable {
    public static let maxSimultaneousKeys = 6
    public static let released = KeyboardReport()

    public var modifiers: KeyboardModifiers
    public var keyCodes: [HIDKeyCode]

    public init(modifiers: KeyboardModifiers = [], keyCodes: [HIDKeyCode] = []) {
        self.modifiers = modifiers
        var unique: [HIDKeyCode] = []
        for code in keyCodes where !unique.contains(code) {
            unique.append(code)
            if unique.count == Self.maxSimultaneousKeys { break }
        }
        self.keyCodes = unique
    }

    public var encoded: Data {
        var payload = [UInt8](repeating: 0, count: 8)
        payload[0] = modifiers.rawValue
        // payload[1] is the OEM reserved byte (always 0x00)
        for (index, code) in keyCodes.prefix(Self.maxSimultaneousKeys).enumerated() {
            payload[2 + index] = code.rawValue
        }
        return Data(payload)
    }
}

/// Maps US QWERTY ASCII characters to USB HID keycodes and shift modifiers.
public enum USKeyboardLayout {
    public static func keyStroke(for character: Character) -> (keyCode: HIDKeyCode, modifiers: KeyboardModifiers)? {
        if let ascii = character.asciiValue {
            if ascii >= 0x61 && ascii <= 0x7A,
               let key = HIDKeyCode(rawValue: HIDKeyCode.a.rawValue + (ascii - 0x61)) {
                return (key, [])
            }
            if ascii >= 0x41 && ascii <= 0x5A,
               let key = HIDKeyCode(rawValue: HIDKeyCode.a.rawValue + (ascii - 0x41)) {
                return (key, .leftShift)
            }
        }
        return symbolMap[character]
    }

    private static let symbolMap: [Character: (HIDKeyCode, KeyboardModifiers)] = [
        "1": (.digit1, []), "!": (.digit1, .leftShift),
        "2": (.digit2, []), "@": (.digit2, .leftShift),
        "3": (.digit3, []), "#": (.digit3, .leftShift),
        "4": (.digit4, []), "$": (.digit4, .leftShift),
        "5": (.digit5, []), "%": (.digit5, .leftShift),
        "6": (.digit6, []), "^": (.digit6, .leftShift),
        "7": (.digit7, []), "&": (.digit7, .leftShift),
        "8": (.digit8, []), "*": (.digit8, .leftShift),
        "9": (.digit9, []), "(": (.digit9, .leftShift),
        "0": (.digit0, []), ")": (.digit0, .leftShift),

        " ": (.space, []),
        "\t": (.tab, []),
        "\n": (.return, []),
        "\r": (.return, []),

        "-": (.minus, []), "_": (.minus, .leftShift),
        "=": (.equal, []), "+": (.equal, .leftShift),
        "[": (.leftBracket, []), "{": (.leftBracket, .leftShift),
        "]": (.rightBracket, []), "}": (.rightBracket, .leftShift),
        "\\": (.backslash, []), "|": (.backslash, .leftShift),
        ";": (.semicolon, []), ":": (.semicolon, .leftShift),
        "'": (.quote, []), "\"": (.quote, .leftShift),
        "`": (.grave, []), "~": (.grave, .leftShift),
        ",": (.comma, []), "<": (.comma, .leftShift),
        ".": (.period, []), ">": (.period, .leftShift),
        "/": (.slash, []), "?": (.slash, .leftShift)
    ]
}
