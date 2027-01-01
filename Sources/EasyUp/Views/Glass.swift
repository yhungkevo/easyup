import AppKit
import SwiftUI

// MARK: - Backdrop

/// Blurs whatever is behind the window so the desktop shows through the glass.
struct DesktopBlur: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .underWindowBackground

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

/// Static backdrop. One dark scrim over the desktop blur and two soft gold lights.
/// No moving layers, so tab changes stay fast.
struct AmbientBackground: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.easyTheme) private var theme

    /// True for the main window: blurs the desktop and honors the see-through setting.
    var translucent: Bool = false

    var body: some View {
        ZStack {
            if translucent {
                DesktopBlur()
            }
            LinearGradient(colors: theme.base, startPoint: .top, endPoint: .bottom)
                .opacity(translucent ? settings.windowOpacity : 1)

            RadialGradient(
                colors: [theme.orbs[0].opacity(translucent ? 0.30 : 0.22), .clear],
                center: .topTrailing,
                startRadius: 0,
                endRadius: 560
            )
            .opacity(translucent ? (0.45 + 0.55 * (1 - settings.windowOpacity)) : 0.8)

            RadialGradient(
                colors: [theme.orbs[1].opacity(translucent ? 0.12 : 0.08), .clear],
                center: .bottomLeading,
                startRadius: 0,
                endRadius: 520
            )
            .opacity(translucent ? (0.4 + 0.6 * (1 - settings.windowOpacity)) : 0.8)

            LinearGradient(
                colors: [Color.white.opacity(0.035), .clear],
                startPoint: .top,
                endPoint: .center
            )
        }
        .ignoresSafeArea()
    }
}

// MARK: - Glass card

/// Apple-style translucent surface. A flat tinted fill keeps text clear and
/// avoids a second blur pass per card.
struct GlassCard: ViewModifier {
    var cornerRadius: CGFloat = 14

    func body(content: Content) -> some View {
        content
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(Luxury.surface.opacity(0.76))
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(LinearGradient(
                            colors: [Color.white.opacity(0.06), Color.white.opacity(0.015)],
                            startPoint: .top,
                            endPoint: .bottom
                        ))
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Luxury.hairline, lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.22), radius: 12, x: 0, y: 4)
    }
}

extension View {
    func glassCard(cornerRadius: CGFloat = 14) -> some View {
        modifier(GlassCard(cornerRadius: cornerRadius))
    }
}

// MARK: - Buttons

struct ReactiveButtonBody: View {
    let configuration: ButtonStyle.Configuration
    let primary: Bool

    @Environment(\.easyTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    @State private var hover = false

    var body: some View {
        let pressed = configuration.isPressed
        let active = hover && isEnabled
        return configuration.label
            .font(.system(size: primary ? 13 : 12.5, weight: primary ? .semibold : .medium))
            .foregroundStyle(primary ? Luxury.ink : Color.white.opacity(0.92))
            .padding(.horizontal, primary ? 14 : 11)
            .padding(.vertical, primary ? 7 : 6)
            .background { background(pressed: pressed, hover: active) }
            .overlay { border(hover: active) }
            .shadow(
                color: primary ? theme.glow.opacity(pressed ? 0.12 : active ? 0.34 : 0.22) : .clear,
                radius: active ? 8 : 5,
                x: 0,
                y: 2
            )
            .scaleEffect(pressed ? 0.98 : 1)
            .brightness(active && !pressed ? 0.04 : 0)
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .onHover { hover = $0 }
            .animation(.easeOut(duration: 0.09), value: pressed)
            .animation(.easeOut(duration: 0.12), value: hover)
    }

    @ViewBuilder
    private func background(pressed: Bool, hover: Bool) -> some View {
        if primary {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(LinearGradient(
                    colors: hover
                        ? [theme.accent2, theme.accent]
                        : [theme.accent, theme.accent2.opacity(0.88)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.white.opacity(pressed ? 0.14 : 0))
                )
        } else {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.white.opacity(pressed ? 0.14 : hover ? 0.10 : 0.06))
        }
    }

    @ViewBuilder
    private func border(hover: Bool) -> some View {
        if primary {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.white.opacity(0.28), lineWidth: 0.8)
        } else {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.white.opacity(hover ? 0.20 : 0.11), lineWidth: 0.8)
        }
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

/// Quick press feedback for icon buttons, rows and menu items.
struct PressBounceStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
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
                .font(.system(size: size * 0.42, weight: .medium))
                .foregroundStyle(tint.opacity(hover ? 1 : 0.76))
                .frame(width: size, height: size)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color.white.opacity(hover ? 0.12 : 0.05))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(Color.white.opacity(hover ? 0.18 : 0.08), lineWidth: 0.8)
                )
                .scaleEffect(hover ? 1.03 : 1)
                .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(PressBounceStyle())
        .help(help)
        .accessibilityLabel(help)
        .onHover { hover = $0 }
        .animation(.easeOut(duration: 0.11), value: hover)
    }
}

// MARK: - Toggle switch

struct ToggleSwitch: View {
    @Binding var isOn: Bool
    var tint: Color = Color(hex: 0xD8B66C)
    var label: String = "Toggle"

    @State private var hover = false

    var body: some View {
        Button {
            withAnimation(.easeOut(duration: 0.16)) { isOn.toggle() }
        } label: {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule()
                    .fill(isOn
                          ? AnyShapeStyle(LinearGradient(colors: [tint, tint.opacity(0.80)], startPoint: .top, endPoint: .bottom))
                          : AnyShapeStyle(Color.white.opacity(hover ? 0.18 : 0.12)))
                    .overlay(Capsule().strokeBorder(Color.white.opacity(isOn ? 0.22 : 0.10), lineWidth: 0.8))
                Circle()
                    .fill(.white)
                    .shadow(color: .black.opacity(0.24), radius: 2, x: 0, y: 1)
                    .frame(width: 21, height: 21)
                    .padding(2.5)
            }
            .frame(width: 46, height: 26)
            .animation(.easeOut(duration: 0.16), value: isOn)
            .contentShape(Capsule())
        }
        .buttonStyle(PressBounceStyle())
        .onHover { hover = $0 }
        .animation(.easeOut(duration: 0.11), value: hover)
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
        HStack(spacing: 1) {
            ForEach(options) { option in
                let selected = selection == option.value
                Button {
                    withAnimation(.easeOut(duration: 0.12)) { selection = option.value }
                } label: {
                    Text(option.label)
                        .font(.system(size: 12, weight: selected ? .semibold : .medium))
                        .foregroundStyle(selected ? Color.white.opacity(0.95) : Color.white.opacity(0.52))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background {
                            if selected {
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(Color.white.opacity(0.13))
                                    .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .strokeBorder(theme.accent.opacity(0.35), lineWidth: 0.8))
                                    .matchedGeometryEffect(id: "segment", in: namespace)
                            }
                        }
                        .contentShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                }
                .buttonStyle(PressBounceStyle())
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.black.opacity(0.24)))
        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color.white.opacity(0.10), lineWidth: 0.8))
    }
}

// MARK: - Brand

/// Black and gold monogram.
struct BrandMark: View {
    var size: CGFloat = 28

    @Environment(\.easyTheme) private var theme

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                .fill(LinearGradient(
                    colors: [Color(hex: 0x1B1B1E), Color(hex: 0x08080A)],
                    startPoint: .top,
                    endPoint: .bottom
                ))
            RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                .fill(LinearGradient(
                    colors: [Color.white.opacity(0.10), .clear],
                    startPoint: .top,
                    endPoint: .center
                ))
            RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                .strokeBorder(LinearGradient(
                    colors: [theme.accent2, theme.accent.opacity(0.55), theme.glow.opacity(0.3)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ), lineWidth: max(1, size * 0.035))
            Text("e!")
                .font(.system(size: size * 0.44, weight: .bold, design: .serif))
                .foregroundStyle(LinearGradient(
                    colors: [Color(hex: 0xF6E7BF), Color(hex: 0xC9A45C)],
                    startPoint: .top,
                    endPoint: .bottom
                ))
                .offset(y: -size * 0.01)
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.35), radius: 4, x: 0, y: 2)
    }
}

/// Sleek template glyph for the macOS menu bar: a small gold-free serif "e!".
enum MenuBarGlyph {
    static func image() -> NSImage {
        let image = NSImage(size: NSSize(width: 19, height: 18), flipped: false) { rect in
            let base = NSFont.systemFont(ofSize: 15, weight: .semibold).fontDescriptor
            let descriptor = base.withDesign(.serif) ?? base
            let font = NSFont(descriptor: descriptor, size: 15) ?? NSFont.systemFont(ofSize: 15, weight: .semibold)
            let text = NSAttributedString(string: "e!", attributes: [
                .font: font,
                .foregroundColor: NSColor.black
            ])
            let bounds = text.size()
            text.draw(at: NSPoint(
                x: (rect.width - bounds.width) / 2,
                y: (rect.height - bounds.height) / 2 + 0.5
            ))
            return true
        }
        image.isTemplate = true
        return image
    }
}

struct NoticeToast: View {
    let text: String

    @Environment(\.easyTheme) private var theme

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(theme.accent)
            Text(text)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.94))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(hex: 0x101012, opacity: 0.94))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.8)
        )
        .shadow(color: .black.opacity(0.35), radius: 14, x: 0, y: 6)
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
