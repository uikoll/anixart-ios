// language: Swift 5.9, file: Theme.swift, target: iOS 16+
import SwiftUI
import UIKit

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: alpha
        )
    }
}

/// Color tokens lifted from the Android resources (res/values/colors.xml, colors_night).
struct Palette {
    let scheme: ColorScheme
    let deepBlack: Bool

    init(_ scheme: ColorScheme, deepBlack: Bool = false) {
        self.scheme = scheme
        self.deepBlack = deepBlack && scheme == .dark
    }

    var isDark: Bool { scheme == .dark }

    var bg: Color {
        if isDark { return deepBlack ? Color(hex: 0x000000) : Color(hex: 0x121212) }
        return Color(hex: 0xFFFFFF)
    }
    var windowBg: Color { bg }
    var surface: Color {
        if isDark { return deepBlack ? Color(hex: 0x000000) : Color(hex: 0x121212) }
        return Color(hex: 0xFFFFFF)
    }
    var secondaryBg: Color {
        if isDark { return deepBlack ? Color(hex: 0x1C1C1C) : Color(hex: 0x252525) }
        return Color(hex: 0xFEFFFF)
    }
    var tertiaryBg: Color {
        if isDark { return deepBlack ? Color(hex: 0x121212) : Color(hex: 0x1A1A1A) }
        return Color(hex: 0xF5F5F5)
    }
    var accent: Color { isDark ? Color(hex: 0xE0E0E0) : Color(hex: 0xF04E5C) }
    var onAccent: Color { Color(hex: 0x111111) }
    var brandPink: Color { Color(hex: 0xF04E5C) }
    var accentSoft: Color { isDark ? Color(hex: 0xE0E0E0, alpha: 0.10) : Color(hex: 0xF04E5C, alpha: 0.10) }
    var accentSoft20: Color { isDark ? Color(hex: 0xE0E0E0, alpha: 0.20) : Color(hex: 0xF04E5C, alpha: 0.20) }
    var textPrimary: Color { isDark ? Color(hex: 0xE0E0E0) : Color(hex: 0x212121) }
    var textSecondary: Color { isDark ? Color(hex: 0x9E9E9E) : Color(hex: 0x757575) }
    var textTertiary: Color { isDark ? Color(hex: 0x757575) : Color(hex: 0x9E9E9E) }
    var textQuaternary: Color { isDark ? Color(hex: 0x424242) : Color(hex: 0xBDBDBD) }
    var separator: Color { isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.10) }
    var navBg: Color { isDark ? Color(hex: 0x252525) : Color(hex: 0xFFFFFF) }
    var navActivePill: Color { isDark ? Color(hex: 0x494458) : Color(hex: 0xFFDAD7) }
    var navActive: Color { isDark ? Color(hex: 0xE8DEF7) : Color(hex: 0xF04E6C) }
    var navInactive: Color { isDark ? Color(hex: 0x9E9E9E) : Color(hex: 0x757575) }
    var danger: Color { isDark ? Color(hex: 0xF2B8B5) : Color(hex: 0xFF605B) }
    var dangerBg: Color { isDark ? Color(hex: 0x3A1B1B) : Color(hex: 0xFFE9E9) }
    var link: Color { isDark ? Color(hex: 0x428BF0) : Color(hex: 0xF04E6C) }
    var skeleton: Color { isDark ? Color(hex: 0x2C2C2C) : Color(hex: 0xE1E1E1) }
    var skeletonHi: Color { isDark ? Color(hex: 0x3A3A3A) : Color(hex: 0xF0F0F0) }
    var imagePlaceholder: Color { isDark ? Color(hex: 0x252525) : Color(hex: 0xF5F5F5) }
    var lav: Color { Color(hex: 0xE8DEF8) }
    var pillBg: Color { isDark ? Color(hex: 0x38373A) : Color(hex: 0xFFDAD7) }

    var screenGradient: LinearGradient {
        LinearGradient(colors: [bg, bg], startPoint: .top, endPoint: .bottom)
    }
}

extension Palette {
    func statusColor(_ status: Int) -> Color {
        switch status {
        case 1: return isDark ? Color(hex: 0x2D6E35) : Color(hex: 0x2E7D32) // watching
        case 2: return isDark ? Color(hex: 0x7E3E88) : Color(hex: 0x8E3B9A) // planned
        case 3: return isDark ? Color(hex: 0x3E4D9E) : Color(hex: 0x4255C0) // completed
        case 4: return isDark ? Color(hex: 0xE0A93A) : Color(hex: 0xFFC93C) // hold on
        case 5: return isDark ? Color(hex: 0xA83434) : Color(hex: 0xC62828) // dropped
        default: return Color(hex: 0x8E3B9A)
        }
    }

    func statusTextColor(_ status: Int) -> Color {
        (status == 4 && !isDark) ? Color(hex: 0x3A2A00) : .white
    }
}

private struct PaletteKey: EnvironmentKey {
    static let defaultValue = Palette(.dark)
}

extension EnvironmentValues {
    var palette: Palette {
        get { self[PaletteKey.self] }
        set { self[PaletteKey.self] = newValue }
    }
}

extension View {
    func palette(_ p: Palette) -> some View {
        environment(\.palette, p)
    }
}

// MARK: - Button styles

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.palette) private var p
    var height: CGFloat = 52
    var corner: CGFloat = 20
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .medium))
            .foregroundColor(p.onAccent)
            .padding(.horizontal, 22)
            .frame(minHeight: height)
            .background(p.accent, in: RoundedRectangle(cornerRadius: corner, style: .continuous))
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

struct SoftButtonStyle: ButtonStyle {
    @Environment(\.palette) private var p
    var height: CGFloat = 48
    var corner: CGFloat = 20
    var destructive = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .medium))
            .foregroundColor(destructive ? p.danger : p.textPrimary)
            .padding(.horizontal, 18)
            .frame(minHeight: height)
            .background(destructive ? p.dangerBg : p.secondaryBg, in: RoundedRectangle(cornerRadius: corner, style: .continuous))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.7 : 1)
    }
}

struct AnixTextFieldStyle: TextFieldStyle {
    @Environment(\.palette) private var p
    func _body(configuration: TextField<Self._Label>) -> some View {
        configuration
            .font(.system(size: 16))
            .foregroundColor(p.textPrimary)
            .padding(.horizontal, 16)
            .frame(height: 52)
            .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
