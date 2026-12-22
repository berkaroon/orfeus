import AppKit
import SwiftUI

/// Visual appearance modes mirroring Sentor's Swiss Sage Light and OLED Dark palettes.
public enum OrfeusThemeMode: String, CaseIterable, Identifiable, Sendable {
    case sageLight
    case oledDark

    public var id: String { rawValue }
}

/// Swiss Sage architectural design tokens matching Sentor's visual language.
public struct OrfeusPalette: Sendable {
    public let isDark: Bool

    public init(mode: OrfeusThemeMode) {
        self.isDark = (mode == .oledDark)
    }

    // MARK: - Swiss Sage Neutral Surfaces
    public var canvasCream: Color { isDark ? Color(hex: 0x000000) : Color(hex: 0xF5F7F3) }
    public var cardIvory: Color { isDark ? Color(hex: 0x080B08) : Color(hex: 0xFCFDFB) }
    public var surfaceLinen: Color { isDark ? Color(hex: 0x101711) : Color(hex: 0xE4ECE0) }
    public var surfaceHover: Color { isDark ? Color(hex: 0x182219) : Color(hex: 0xD6E2D1) }
    public var borderWarm: Color { isDark ? Color(hex: 0x243025) : Color(hex: 0xC4D1BE) }
    public var gridStrong: Color { isDark ? Color(hex: 0x425A45) : Color(hex: 0x1C3018) }

    // MARK: - Pine & Sage Ink Hierarchy
    public var textCharcoal: Color { isDark ? Color(hex: 0xF2F6F0) : Color(hex: 0x1C3018) }
    public var textMuted: Color { isDark ? Color(hex: 0x8C9E8A) : Color(hex: 0x52644E) }
    public var textSubtle: Color { isDark ? Color(hex: 0x5E6E5C) : Color(hex: 0x7A8C75) }

    // MARK: - Swiss Sage Accents & Dark Stats Bar
    public var sageAccent: Color { isDark ? Color(hex: 0x3D6E49) : Color(hex: 0x3A6845) }
    public var sageAccentFg: Color { Color(hex: 0xFCF8F4) }
    public var sageBarBg: Color { isDark ? Color(hex: 0x0B120C) : Color(hex: 0x1C3018) }
    public var sageBarFg: Color { Color(hex: 0xF5F8F3) }
    public var sageBarSubtle: Color { isDark ? Color(hex: 0x8AA387) : Color(hex: 0xA8BEA3) }

    // MARK: - Status Tints
    public var alertBg: Color { isDark ? Color(hex: 0x282010) : Color(hex: 0xF5E9CE) }
    public var alertFg: Color { isDark ? Color(hex: 0xE5C888) : Color(hex: 0x7A581B) }
    public var muteBg: Color { isDark ? Color(hex: 0x2A161A) : Color(hex: 0xF4DCE0) }
    public var muteFg: Color { isDark ? Color(hex: 0xE4A3AE) : Color(hex: 0x863B48) }
}

/// Shared typography and theme persistence helpers for Orfeus UI.
@MainActor
public enum OrfeusTypography {
    private static let isHelveticaAvailable: Bool = NSFont(name: "Helvetica", size: 13) != nil

    public static func font(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        if isHelveticaAvailable {
            switch weight {
            case .bold, .heavy, .black, .semibold:
                return .custom("Helvetica-Bold", size: size)
            default:
                return .custom("Helvetica", size: size)
            }
        }
        return .system(size: size, weight: weight, design: .default)
    }

    public static func mono(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
}

extension Color {
    init(hex: UInt, alpha: Double = 1.0) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: alpha
        )
    }
}
