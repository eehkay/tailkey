import Carbon.HIToolbox
import CoreGraphics

/// Mac virtual key codes to the `KeyboardEvent.code` names web pages use.
enum KeyCodes {
    static let dom: [Int: String] = {
        var map: [Int: String] = [
            kVK_Space: "Space", kVK_Tab: "Tab", kVK_Return: "Enter", kVK_Escape: "Escape", kVK_Delete: "Backspace",
            kVK_ForwardDelete: "Delete", kVK_Home: "Home", kVK_End: "End", kVK_PageUp: "PageUp", kVK_PageDown: "PageDown",
            kVK_LeftArrow: "ArrowLeft", kVK_RightArrow: "ArrowRight", kVK_UpArrow: "ArrowUp", kVK_DownArrow: "ArrowDown",
            kVK_ANSI_Minus: "Minus", kVK_ANSI_Equal: "Equal", kVK_ANSI_LeftBracket: "BracketLeft",
            kVK_ANSI_RightBracket: "BracketRight", kVK_ANSI_Backslash: "Backslash", kVK_ANSI_Semicolon: "Semicolon",
            kVK_ANSI_Quote: "Quote", kVK_ANSI_Grave: "Backquote", kVK_ANSI_Comma: "Comma", kVK_ANSI_Period: "Period",
            kVK_ANSI_Slash: "Slash", kVK_ISO_Section: "IntlBackslash", kVK_Help: "Insert",
            kVK_ANSI_KeypadEnter: "NumpadEnter", kVK_ANSI_KeypadPlus: "NumpadAdd", kVK_ANSI_KeypadMinus: "NumpadSubtract",
            kVK_ANSI_KeypadMultiply: "NumpadMultiply", kVK_ANSI_KeypadDivide: "NumpadDivide",
            kVK_ANSI_KeypadDecimal: "NumpadDecimal", kVK_ANSI_KeypadEquals: "NumpadEqual", kVK_ANSI_KeypadClear: "NumLock",
        ]
        let letters: [(Character, Int)] = [
            ("A", kVK_ANSI_A), ("B", kVK_ANSI_B), ("C", kVK_ANSI_C), ("D", kVK_ANSI_D), ("E", kVK_ANSI_E), ("F", kVK_ANSI_F),
            ("G", kVK_ANSI_G), ("H", kVK_ANSI_H), ("I", kVK_ANSI_I), ("J", kVK_ANSI_J), ("K", kVK_ANSI_K), ("L", kVK_ANSI_L),
            ("M", kVK_ANSI_M), ("N", kVK_ANSI_N), ("O", kVK_ANSI_O), ("P", kVK_ANSI_P), ("Q", kVK_ANSI_Q), ("R", kVK_ANSI_R),
            ("S", kVK_ANSI_S), ("T", kVK_ANSI_T), ("U", kVK_ANSI_U), ("V", kVK_ANSI_V), ("W", kVK_ANSI_W), ("X", kVK_ANSI_X),
            ("Y", kVK_ANSI_Y), ("Z", kVK_ANSI_Z),
        ]
        for (letter, key) in letters { map[key] = "Key\(letter)" }
        let digits = [kVK_ANSI_0, kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9]
        for (n, key) in digits.enumerated() { map[key] = "Digit\(n)" }
        let pad = [kVK_ANSI_Keypad0, kVK_ANSI_Keypad1, kVK_ANSI_Keypad2, kVK_ANSI_Keypad3, kVK_ANSI_Keypad4,
                   kVK_ANSI_Keypad5, kVK_ANSI_Keypad6, kVK_ANSI_Keypad7, kVK_ANSI_Keypad8, kVK_ANSI_Keypad9]
        for (n, key) in pad.enumerated() { map[key] = "Numpad\(n)" }
        for (n, key) in functionKeys.enumerated() { map[key] = "F\(n + 1)" }
        return map
    }()

    /// How a shortcut is written on a Mac, such as "⇧⌘1". Option-only combinations type characters, so they get none.
    static func label(_ key: CGKeyCode, _ flags: CGEventFlags) -> String? {
        guard let name = dom[Int(key)],
              flags.contains(.maskCommand) || flags.contains(.maskControl) || functionKeys.contains(Int(key)) else { return nil }
        let symbols = ["ArrowLeft": "←", "ArrowRight": "→", "ArrowUp": "↑", "ArrowDown": "↓", "Escape": "Esc",
                       "Enter": "↩", "Backspace": "⌫", "Delete": "⌦", "Minus": "-", "Equal": "=", "BracketLeft": "[",
                       "BracketRight": "]", "Backslash": "\\", "Semicolon": ";", "Quote": "'", "Backquote": "`",
                       "Comma": ",", "Period": ".", "Slash": "/"]
        var plain = symbols[name] ?? name
        for prefix in ["Key", "Digit"] where plain.hasPrefix(prefix) { plain.removeFirst(prefix.count) }
        return (flags.contains(.maskControl) ? "⌃" : "") + (flags.contains(.maskAlternate) ? "⌥" : "")
            + (flags.contains(.maskShift) ? "⇧" : "") + (flags.contains(.maskCommand) ? "⌘" : "") + plain
    }

    static let functionKeys = [kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
                               kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20]
}
