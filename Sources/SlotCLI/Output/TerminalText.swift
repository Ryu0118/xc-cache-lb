import Foundation

/// Keeps text safe to show: escape and control characters, bidirectional overrides and tag characters could rewrite
/// what a terminal displays.
enum TerminalText {
    /// `text` with every unsafe character replaced by U+FFFD.
    static func safe(_ text: String) -> String {
        String(String.UnicodeScalarView(text.unicodeScalars.map { isUnsafe($0) ? "\u{FFFD}" : $0 }))
    }

    private static func isUnsafe(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x00 ... 0x08, 0x0B ... 0x1F, 0x7F ... 0x9F, 0x202A ... 0x202E, 0x2066 ... 0x2069, 0xE0000 ... 0xE007F: true
        default: false
        }
    }
}
