import AppKit
import SwiftUI

// MARK: - Backdrop

/// Blurs whatever is behind the window so the desktop shows through the glass.
struct DesktopBlur: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.blendingMode = .behindWindow
        view.material = material
        view.state = .active
        view.isEmphasized = false
        view.appearance = NSAppearance(named: .darkAqua)
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        if nsView.material != material { nsView.material = material }
    }
}

struct AmbientBackground: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.easyTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// True for the main window: blurs the desktop and honors the see-through setting.
    var translucent: Bool = false

    @State private var drift = false

    var body: some View {
        ZStack {
            if translucent {
                DesktopBlur()
            }
            LinearGradient(colors: theme.base, startPoint: .topLeading, endPoint: .bottomTrailing)
                .opacity(translucent ? settings.windowOpacity : 1)

            GeometryReader { geo in
                ZStack(alignment: .topLeading) {
                    orb(theme.orbs[0], size: 700, x: -190, y: -240)
                    orb(theme.orbs[1], size: 640, x: geo.size.width - 310, y: -180)
                    orb(theme.orbs[2], size: 720, x: geo.size.width * 0.28, y: geo.size.height - 230)
                    orb(theme.orbs[3], size: 600, x: -140, y: geo.size.height - 240)
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
                .opacity(translucent ? (0.45 + 0.35 * (1 - settings.windowOpacity)) : 0.8)
                .offset(x: drift ? 16 : -16, y: drift ? -10 : 12)
                .animation(reduceMotion ? nil : .easeInOut(duration: 16).repeatForever(autoreverses: true), value: drift)
                .allowsHitTesting(false)
            }

            LinearGradient(
                colors: [Color.white.opacity(translucent ? 0.09 : 0.06), .clear, Color.white.opacity(0.03)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .allowsHitTesting(false)
        }
        .ignoresSafeArea()
        .onAppear { drift = true }
    }

    private func orb(_ color: Color, size: CGFloat, x: CGFloat, y: CGFloat) -> some View {
        Circle()
            .fill(RadialGradient(
                colors: [color.opacity(0.58), color.opacity(0.12), .clear],
                center: .center,
                startRadius: 0,
                endRadius: size * 0.5
            ))
            .frame(width: size, height: size)
            .offset(x: x, y: y)
    }
}

// MARK: - Glass card

struct GlassCard: ViewModifier {
    var cornerRadius: CGFloat = 26

    func body(content: Content) -> some View {
        content
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(.ultraThinMaterial)
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(LinearGradient(
                            colors: [Color.white.opacity(0.13), Color.white.opacity(0.045), Color.white.opacity(0.025)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ))
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(LinearGradient(
                            colors: [Color.white.opacity(0.12), .clear],
                            startPoint: .top,
                            endPoint: .center
                        ))
                        .blendMode(.plusLighter)
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(LinearGradient(
                        colors: [Color.white.opacity(0.42), Color.white.opacity(0.08), Color.white.opacity(0.16)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.32), radius: 22, x: 0, y: 12)
            .shadow(color: .black.opacity(0.14), radius: 3, x: 0, y: 1)
    }
}

extension View {
    func glassCard(cornerRadius: CGFloat = 26) -> some View {
        modifier(GlassCard(cornerRadius: cornerRadius))
    }
}

// MARK: - Reactive buttons

struct ReactiveButtonBody: View {
    let configuration: ButtonStyle.Configuration
    let primary: Bool

    @Environment(\.easyTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    @State private var hover = false

    var body: some View {
        let pressed = configuration.isPressed
        let glow = hover && isEnabled
        return configuration.label
            .font(.system(size: primary ? 13.5 : 12.5, weight: .semibold, design: .rounded))
            .foregroundStyle(primary ? Color.white : Color.white.opacity(0.94))
            .padding(.horizontal, primary ? 17 : 13)
            .padding(.vertical, primary ? 9 : 7.5)
            .background { background(pressed: pressed, glow: glow) }
            .overlay { border(pressed: pressed, glow: glow) }
            .shadow(
                color: shadowColor(pressed: pressed, glow: glow),
                radius: glow ? 20 : 12,
                x: 0,
                y: glow ? 8 : 5
            )
            .scaleEffect(pressed ? 0.94 : (glow ? 1.035 : 1))
            .brightness(glow && !pressed ? 0.03 : 0)
            .contentShape(Capsule())
            .onHover { hover = $0 }
            .animation(.spring(response: 0.24, dampingFraction: 0.55), value: pressed)
            .animation(.spring(response: 0.3, dampingFraction: 0.68), value: hover)
    }

    @ViewBuilder
    private func background(pressed: Bool, glow: Bool) -> some View {
        if primary {
            Capsule()
                .fill(LinearGradient(
                    colors: glow ? [theme.accent, theme.accent2] : [theme.accent.opacity(0.92), theme.accent2.opacity(0.92)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
                .overlay(
                    Capsule().fill(RadialGradient(
                        colors: [Color.white.opacity(glow ? 0.34 : 0.2), .clear],
                        center: .topLeading,
                        startRadius: 0,
                        endRadius: 80
                    ))
                )
                .overlay(Capsule().fill(Color.white.opacity(pressed ? 0.16 : 0)))
        } else {
            Capsule()
                .fill(Color.white.opacity(pressed ? 0.2 : glow ? 0.15 : 0.085))
                .overlay(Capsule().fill(theme.accent.opacity(glow ? 0.13 : 0)))
        }
    }

    @ViewBuilder
    private func border(pressed: Bool, glow: Bool) -> some View {
        if primary {
            Capsule()
                .strokeBorder(LinearGradient(
                    colors: [Color.white.opacity(0.6), Color.white.opacity(0.08)],
                    startPoint: .top,
                    endPoint: .bottom
                ), lineWidth: 1)
        } else {
            Capsule()
                .strokeBorder(Color.white.opacity(glow ? 0.34 : 0.16), lineWidth: 1)
        }
    }

    private func shadowColor(pressed: Bool, glow: Bool) -> Color {
        if primary {
            if pressed { return theme.glow.opacity(0.25) }
            return theme.glow.opacity(glow ? 0.58 : 0.4)
        }
        return glow ? theme.glow.opacity(0.26) : .clear
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        ReactiveButtonBody(configuration: configuration, primary: true)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        ReactiveButtonBody(configuration: configuration, primary: false)
    }
}

/// Springy press for icon buttons and menu items.
struct PressBounceStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .rotationEffect(.degrees(configuration.isPressed ? -2.5 : 0))
            .animation(.spring(response: 0.22, dampingFraction: 0.48), value: configuration.isPressed)
    }
}

struct IconButton: View {
    let systemName: String
    let help: String
    var tint: Color = .white
    var size: CGFloat = 28
    let action: () -> Void

    @Environment(\.easyTheme) private var theme
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: size * 0.43, weight: .semibold))
                .foregroundStyle(tint.opacity(hover ? 1 : 0.8))
                .frame(width: size, height: size)
                .background(Circle().fill(hover ? theme.accent.opacity(0.22) : Color.white.opacity(0.08)))
                .overlay(Circle().strokeBorder(Color.white.opacity(hover ? 0.36 : 0.12), lineWidth: 1))
                .shadow(color: hover ? theme.glow.opacity(0.45) : .clear, radius: 10, x: 0, y: 3)
                .scaleEffect(hover ? 1.09 : 1)
                .contentShape(Circle())
        }
        .buttonStyle(PressBounceStyle())
        .help(help)
        .accessibilityLabel(help)
        .onHover { hover = $0 }
        .animation(.spring(response: 0.28, dampingFraction: 0.62), value: hover)
    }
}

// MARK: - Toggle switch

struct ToggleSwitch: View {
    @Binding var isOn: Bool
    var tint: Color = Color(hex: 0x30D158)
    var label: String = "Toggle"

    @Environment(\.easyTheme) private var theme
    @State private var hover = false

    var body: some View {
        Button {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.62)) { isOn.toggle() }
        } label: {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule()
                    .fill(isOn
                          ? AnyShapeStyle(LinearGradient(colors: [tint, tint.opacity(0.72)], startPoint: .topLeading, endPoint: .bottomTrailing))
                          : AnyShapeStyle(Color.white.opacity(hover ? 0.2 : 0.14)))
                    .overlay(Capsule().strokeBorder(Color.white.opacity(isOn ? 0.35 : hover ? 0.26 : 0.18), lineWidth: 1))
                    .shadow(color: isOn ? tint.opacity(hover ? 0.6 : 0.45) : (hover ? theme.glow.opacity(0.2) : .clear), radius: hover ? 10 : 8, x: 0, y: 2)
                Circle()
                    .fill(.white)
                    .shadow(color: .black.opacity(0.28), radius: 3, x: 0, y: 1)
                    .frame(width: 22, height: 22)
                    .padding(3)
                    .scaleEffect(hover ? 1.08 : 1)
            }
            .frame(width: 48, height: 28)
            .scaleEffect(hover ? 1.03 : 1)
            .animation(.spring(response: 0.32, dampingFraction: 0.62), value: isOn)
            .animation(.spring(response: 0.26, dampingFraction: 0.6), value: hover)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(isOn ? "On" : "Off")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { isOn.toggle() }
    }
}

// MARK: - Segmented control

struct SegmentOption<Value: Hashable>: Identifiable {
    let value: Value
    let label: String
    var id: Value { value }
}

struct GlassSegmented<Value: Hashable>: View {
    let options: [SegmentOption<Value>]
    @Binding var selection: Value
    @Namespace private var namespace

    @Environment(\.easyTheme) private var theme

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options) { option in
                let selected = selection == option.value
                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.72)) { selection = option.value }
                } label: {
                    Text(option.label)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(selected ? .white : Color.white.opacity(0.55))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background {
                            if selected {
                                Capsule()
                                    .fill(LinearGradient(
                                        colors: [theme.accent.opacity(0.5), theme.accent2.opacity(0.32)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    ))
                                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.32), lineWidth: 0.8))
                                    .shadow(color: theme.glow.opacity(0.35), radius: 8, x: 0, y: 3)
                                    .matchedGeometryEffect(id: "segment", in: namespace)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(PressBounceStyle())
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Capsule().fill(Color.white.opacity(0.06)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.11), lineWidth: 1))
    }
}

// MARK: - Brand

struct BrandMark: View {
    var size: CGFloat = 30

    @Environment(\.easyTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var breathe = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.32, style: .continuous)
                .fill(LinearGradient(
                    colors: [theme.accent, theme.accent2, theme.orbs[3]],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
            RoundedRectangle(cornerRadius: size * 0.32, style: .continuous)
                .strokeBorder(LinearGradient(
                    colors: [Color.white.opacity(0.65), Color.white.opacity(0.05)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ), lineWidth: 1)
            RoundedRectangle(cornerRadius: size * 0.32, style: .continuous)
                .fill(LinearGradient(colors: [Color.white.opacity(0.28), .clear], startPoint: .top, endPoint: .center))
            Image(systemName: "arrow.down")
                .font(.system(size: size * 0.46, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.25), radius: 2, x: 0, y: 1)
        }
        .frame(width: size, height: size)
        .shadow(color: theme.glow.opacity(breathe ? 0.65 : 0.4), radius: breathe ? 16 : 10, x: 0, y: 5)
        .scaleEffect(breathe ? 1.03 : 1)
        .animation(reduceMotion ? nil : .easeInOut(duration: 2.4).repeatForever(autoreverses: true), value: breathe)
        .onAppear { breathe = true }
    }
}

struct NoticeToast: View {
    let text: String

    @Environment(\.easyTheme) private var theme

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkle")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(theme.accent)
            Text(text)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(.white.opacity(0.96))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Capsule().fill(.ultraThinMaterial))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.24), lineWidth: 1))
        .shadow(color: .black.opacity(0.38), radius: 20, x: 0, y: 10)
    }
}

// MARK: - Window setup

struct WindowAccessor: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { WindowConfigView() }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async { (nsView as? WindowConfigView)?.configure() }
    }
}

final class WindowConfigView: NSView {
    private weak var configuredWindow: NSWindow?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        configure()
    }

    func configure() {
        guard let window, window !== configuredWindow else { return }
        configuredWindow = window
        window.title = "easyup!"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.styleMask.insert(.fullSizeContentView)
        window.isMovableByWindowBackground = true
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.appearance = NSAppearance(named: .darkAqua)
    }
}
