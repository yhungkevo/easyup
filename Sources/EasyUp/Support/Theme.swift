import SwiftUI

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
        case .aurora:
            return ThemePalette(
                base: [Color(hex: 0x070B16), Color(hex: 0x0B1220), Color(hex: 0x080D18)],
                orbs: [Color(hex: 0x2F7BFF), Color(hex: 0xA855F7), Color(hex: 0x18D8C2), Color(hex: 0xFF5FA2)],
                accent: Color(hex: 0x5AA8FF),
                accent2: Color(hex: 0x7C5CFF),
                glow: Color(hex: 0x4D7BFF),
                warm: Color(hex: 0xFFC857)
            )
        case .ember:
            return ThemePalette(
                base: [Color(hex: 0x140A06), Color(hex: 0x1C0F09), Color(hex: 0x120A0A)],
                orbs: [Color(hex: 0xFF7A3D), Color(hex: 0xFFB347), Color(hex: 0xFF4D8D), Color(hex: 0xFFD36A)],
                accent: Color(hex: 0xFF9A5A),
                accent2: Color(hex: 0xFF5C7A),
                glow: Color(hex: 0xFF7A3D),
                warm: Color(hex: 0xFFD36A)
            )
        case .graphite:
            return ThemePalette(
                base: [Color(hex: 0x0A0C10), Color(hex: 0x11141A), Color(hex: 0x0B0D12)],
                orbs: [Color(hex: 0x8FA3BF), Color(hex: 0x6D7C99), Color(hex: 0xBFD0E6), Color(hex: 0x586577)],
                accent: Color(hex: 0xB8CCE8),
                accent2: Color(hex: 0x8A9BB8),
                glow: Color(hex: 0x9FB6D6),
                warm: Color(hex: 0xE6D3A8)
            )
        }
    }
}

private struct EasyThemeKey: EnvironmentKey {
    static let defaultValue: ThemePalette = BackdropPalette.palette(for: .aurora)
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
