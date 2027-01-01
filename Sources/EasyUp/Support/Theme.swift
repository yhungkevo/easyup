import SwiftUI

/// Fixed brand colors: black, gold and warm white.
enum Luxury {
    static let gold = Color(hex: 0xD8B66C)
    static let goldBright = Color(hex: 0xF1DFB2)
    static let goldDeep = Color(hex: 0xA9853F)
    static let ink = Color(hex: 0x0B0B0C)
    static let paper = Color(hex: 0xF6F2E9)
    static let surface = Color(hex: 0x0E0E11)
    static let hairline = Color.white.opacity(0.09)
}

/// Colors for one backdrop mood. Shared by the window, buttons and cards.
struct ThemePalette {
    let base: [Color]
    let orbs: [Color]
    let accent: Color
    let accent2: Color
    let glow: Color
    let warm: Color
}

enum BackdropPalette {
    static func palette(for theme: BackdropTheme) -> ThemePalette {
        switch theme {
        case .onyx:
            return ThemePalette(
                base: [Color(hex: 0x08080A), Color(hex: 0x0D0D10), Color(hex: 0x070708)],
                orbs: [Color(hex: 0xC9A45C), Color(hex: 0xF4E7C8), Color(hex: 0x8C6B2F), Color(hex: 0xFFFFFF)],
                accent: Color(hex: 0xD8B66C),
                accent2: Color(hex: 0xF0DCA8),
                glow: Color(hex: 0xC9A45C),
                warm: Color(hex: 0xE9D4A3)
            )
        case .champagne:
            return ThemePalette(
                base: [Color(hex: 0x100D09), Color(hex: 0x17120C), Color(hex: 0x0B0907)],
                orbs: [Color(hex: 0xE2C07A), Color(hex: 0xBF9650), Color(hex: 0xFFF3D6), Color(hex: 0x9C7A3C)],
                accent: Color(hex: 0xE7C98A),
                accent2: Color(hex: 0xC7A25C),
                glow: Color(hex: 0xD9B66F),
                warm: Color(hex: 0xF2E3BB)
            )
        case .platinum:
            return ThemePalette(
                base: [Color(hex: 0x08090A), Color(hex: 0x101113), Color(hex: 0x090A0C)],
                orbs: [Color(hex: 0xD9DEE5), Color(hex: 0xF5F6F8), Color(hex: 0xA9B1BC), Color(hex: 0xFFFFFF)],
                accent: Color(hex: 0xE6EAEF),
                accent2: Color(hex: 0xB6BEC9),
                glow: Color(hex: 0xC8D0DB),
                warm: Color(hex: 0xEAE2CF)
            )
        }
    }
}

private struct EasyThemeKey: EnvironmentKey {
    static let defaultValue: ThemePalette = BackdropPalette.palette(for: .onyx)
}

extension EnvironmentValues {
    var easyTheme: ThemePalette {
        get { self[EasyThemeKey.self] }
        set { self[EasyThemeKey.self] = newValue }
    }
}

extension View {
    func easyTheme(_ palette: ThemePalette) -> some View {
        environment(\.easyTheme, palette)
    }
}

extension AppSettings {
    var themePalette: ThemePalette {
        BackdropPalette.palette(for: backdropTheme)
    }
}
