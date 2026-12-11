import SwiftUI

/// Pastel kawaii palette (works on the always-black Dynamic Island too).
public enum Theme {
    public static var blush: Color { Color(hex: 0xFF8DB4) }
    public static var pink: Color { Color(hex: 0xFFB8CD) }
    public static var rose: Color { Color(hex: 0xFF6FA0) }
    public static var lilac: Color { Color(hex: 0xC9A8F8) }
    public static var lavender: Color { Color(hex: 0xE9DDFF) }
    public static var sky: Color { Color(hex: 0xA9D8FF) }
    public static var butter: Color { Color(hex: 0xFFE28A) }
    public static var mint: Color { Color(hex: 0xBDF0DA) }
    public static var cream: Color { Color(hex: 0xFFF8F3) }
    public static var plum: Color { Color(hex: 0x5B3F66) }
    public static var night: Color { Color(hex: 0x241B2F) }
    public static var nightSoft: Color { Color(hex: 0x3A2C4A) }

    /// Light lock screen background.
    public static var candy: LinearGradient {
        LinearGradient(colors: [Color(hex: 0xFFE9F2), Color(hex: 0xF1E6FF)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    /// Dark lock screen background.
    public static var candyNight: LinearGradient {
        LinearGradient(colors: [Color(hex: 0x33243F), Color(hex: 0x1F1A2E)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    public static var glow: RadialGradient {
        RadialGradient(colors: [Color.white.opacity(0.95), Color(hex: 0xFFD6E5).opacity(0.0)],
                       center: .center, startRadius: 4, endRadius: 46)
    }
}

extension Color {
    /// `0xRRGGBB`.
    public init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}
