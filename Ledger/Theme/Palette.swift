import SwiftUI

enum Palette {
    // Primary calm sage canvas (directly inspired by reference)
    static let canvas = Color(hex: 0xC2C6BA)
    static let canvasElevated = Color(hex: 0xCDD1C5)
    static let canvasSubtle = Color(hex: 0xB5B9AC)

    // Ink & neutral hierarchy
    static let ink = Color(hex: 0x171A16)
    static let inkSecondary = Color(hex: 0x4A4F46)
    static let inkMuted = Color(hex: 0x676D62)
    static let hairline = Color(hex: 0x171A16).opacity(0.16)
    static let lightInk = Color(hex: 0xF0F1EB)
    static let lightInkMuted = Color(hex: 0xF0F1EB).opacity(0.68)

    // Signature flat accent bands
    static let butter = Color(hex: 0xE8D462)
    static let terracotta = Color(hex: 0xD2764F)
    static let plum = Color(hex: 0x5D5461)

    // Stacked olive-slate category bands (deep -> soft)
    static let slateDeep = Color(hex: 0x4B5248)
    static let slateMid = Color(hex: 0x5C6358)
    static let slateSoft = Color(hex: 0x6E7569)
    static let slateMist = Color(hex: 0x7E8579)

    static let bandOptions: [(name: String, hex: String, isLightText: Bool)] = [
        ("Deep Slate", "4B5248", true),
        ("Mid Slate", "5C6358", true),
        ("Soft Slate", "6E7569", true),
        ("Moss", "54624C", true),
        ("Muted Teal", "4E6160", true),
        ("Dusk Blue", "4E5966", true),
        ("Muted Plum", "5D5461", true),
        ("Stone Taupe", "6B665D", true),
    ]

    static func color(forHex hexString: String) -> Color {
        let cleaned = hexString.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        guard cleaned.count == 6, let value = UInt64(cleaned, radix: 16) else {
            return slateMid
        }
        return Color(hex: UInt32(value))
    }

    static func prefersLightInk(hex hexString: String) -> Bool {
        let cleaned = hexString.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        guard cleaned.count == 6, let value = UInt64(cleaned, radix: 16) else {
            return true
        }
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        let luminance = 0.2126 * r + 0.7152 * g + 0.0722 * b
        return luminance < 0.56
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: opacity)
    }
}

enum AppFont {
    static func heroMoney(_ size: CGFloat) -> Font {
        .system(size: size, weight: .medium, design: .rounded)
            .monospacedDigit()
    }

    static func display(_ size: CGFloat, weight: Font.Weight = .medium) -> Font {
        .system(size: size, weight: weight, design: .default)
    }

    static func label(_ size: CGFloat = 11, weight: Font.Weight = .medium) -> Font {
        .system(size: size, weight: weight, design: .default)
    }

    static func number(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .rounded)
            .monospacedDigit()
    }
}
