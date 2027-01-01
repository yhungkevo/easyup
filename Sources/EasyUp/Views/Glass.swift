import AppKit
import SwiftUI

// MARK: - Background

struct AmbientBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(hex: 0x070B16), Color(hex: 0x0B1220), Color(hex: 0x080D18)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            GeometryReader { geo in
                ZStack {
                    Circle()
                        .fill(RadialGradient(colors: [Color(hex: 0x2F7BFF, opacity: 0.58), .clear], center: .center, startRadius: 0, endRadius: 320))
                        .frame(width: 660, height: 660)
                        .offset(x: -180, y: -230)
                    Circle()
                        .fill(RadialGradient(colors: [Color(hex: 0xA855F7, opacity: 0.42), .clear], center: .center, startRadius: 0, endRadius: 320))
                        .frame(width: 600, height: 600)
                        .offset(x: geo.size.width - 280, y: -140)
                    Circle()
                        .fill(RadialGradient(colors: [Color(hex: 0x18D8C2, opacity: 0.34), .clear], center: .center, startRadius: 0, endRadius: 340))
                        .frame(width: 680, height: 680)
                        .offset(x: geo.size.width * 0.30, y: geo.size.height - 190)
                    Circle()
                        .fill(RadialGradient(colors: [Color(hex: 0xFF5FA2, opacity: 0.22), .clear], center: .center, startRadius: 0, endRadius: 280))
                        .frame(width: 560, height: 560)
                        .offset(x: -100, y: geo.size.height - 200)
                }
            }
            LinearGradient(colors: [Color.white.opacity(0.06), .clear], startPoint: .top, endPoint: .center)
        }
        .ignoresSafeArea()
    }
}

// MARK: - Glass card

struct GlassCard: ViewModifier {
    var cornerRadius: CGFloat = 22

    func body(content: Content) -> some View {
        content
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(.ultraThinMaterial)
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(LinearGradient(
                            colors: [Color.white.opacity(0.10), Color.white.opacity(0.035)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ))
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(LinearGradient(
                        colors: [Color.white.opacity(0.30), Color.white.opacity(0.06), Color.white.opacity(0.12)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.26), radius: 16, x: 0, y: 8)
    }
}

extension View {
    func glassCard(cornerRadius: CGFloat = 22) -> some View {
        modifier(GlassCard(cornerRadius: cornerRadius))
    }
}

// MARK: - Buttons

struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13.5, weight: .semibold, design: .rounded))
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .background(
                Capsule().fill(LinearGradient(
                    colors: [Color(hex: 0x4D9BFF), Color(hex: 0x6A5CFF)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
            )
            .overlay(
                Capsule().strokeBorder(LinearGradient(
                    colors: [Color.white.opacity(0.5), Color.white.opacity(0.05)],
                    startPoint: .top,
                    endPoint: .bottom
                ), lineWidth: 1)
            )
            .shadow(color: Color(hex: 0x4D7BFF, opacity: 0.40), radius: 12, x: 0, y: 5)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(.white.opacity(0.92))
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Capsule().fill(Color.white.opacity(configuration.isPressed ? 0.16 : 0.09)))
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct IconButton: View {
    let systemName: String
    let help: String
    var tint: Color = .white
    var size: CGFloat = 28
    let action: () -> Void

    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: size * 0.43, weight: .semibold))
                .foregroundStyle(tint.opacity(hover ? 1 : 0.8))
                .frame(width: size, height: size)
                .background(Circle().fill(Color.white.opacity(hover ? 0.14 : 0.07)))
                .overlay(Circle().strokeBorder(Color.white.opacity(hover ? 0.24 : 0.10), lineWidth: 1))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
        .onHover { hover = $0 }
    }
}

// MARK: - Toggle switch

struct ToggleSwitch: View {
    @Binding var isOn: Bool
    var tint: Color = Color(hex: 0x30D158)
    var label: String = "Toggle"

    var body: some View {
        Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) { isOn.toggle() }
        } label: {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule()
                    .fill(isOn
                          ? AnyShapeStyle(LinearGradient(colors: [tint, tint.opacity(0.72)], startPoint: .topLeading, endPoint: .bottomTrailing))
                          : AnyShapeStyle(Color.white.opacity(0.14)))
                    .overlay(Capsule().strokeBorder(Color.white.opacity(isOn ? 0.32 : 0.18), lineWidth: 1))
                    .shadow(color: isOn ? tint.opacity(0.45) : .clear, radius: 8, x: 0, y: 2)
                Circle()
                    .fill(.white)
                    .shadow(color: .black.opacity(0.25), radius: 3, x: 0, y: 1)
                    .frame(width: 22, height: 22)
                    .padding(3)
            }
            .frame(width: 48, height: 28)
            .animation(.spring(response: 0.3, dampingFraction: 0.75), value: isOn)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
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

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options) { option in
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { selection = option.value }
                } label: {
                    Text(option.label)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(selection == option.value ? .white : Color.white.opacity(0.55))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background {
                            if selection == option.value {
                                Capsule()
                                    .fill(Color.white.opacity(0.18))
                                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.22), lineWidth: 0.8))
                                    .matchedGeometryEffect(id: "segment", in: namespace)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Capsule().fill(Color.white.opacity(0.06)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
    }
}

// MARK: - Small parts

struct BrandMark: View {
    var size: CGFloat = 30

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.30, style: .continuous)
                .fill(LinearGradient(
                    colors: [Color(hex: 0x5AA8FF), Color(hex: 0x7C5CFF), Color(hex: 0xF05CA8)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
            RoundedRectangle(cornerRadius: size * 0.30, style: .continuous)
                .strokeBorder(LinearGradient(
                    colors: [Color.white.opacity(0.6), Color.white.opacity(0.05)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ), lineWidth: 1)
            Image(systemName: "arrow.down")
                .font(.system(size: size * 0.46, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .shadow(color: Color(hex: 0x5A7BFF, opacity: 0.45), radius: 9, x: 0, y: 4)
    }
}

struct NoticeToast: View {
    let text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "info.circle.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color(hex: 0x7DB9FF))
            Text(text)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(.white.opacity(0.95))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(Capsule().fill(.ultraThinMaterial))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
        .shadow(color: .black.opacity(0.35), radius: 16, x: 0, y: 8)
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
        window.isMovableByWindowBackground = true
        window.isOpaque = false
        window.backgroundColor = .clear
        window.appearance = NSAppearance(named: .darkAqua)
    }
}
