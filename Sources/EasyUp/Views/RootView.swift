import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct RootView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var importer: LocalImporter
    @State private var dropTargeted = false

    var body: some View {
        ZStack {
            AmbientBackground(translucent: true)

            HStack(spacing: 0) {
                SideRail()
                    .padding(.leading, 14)
                    .padding(.top, 46)
                    .padding(.bottom, 14)

                VStack(spacing: 0) {
                    ScreenHeader()
                    UpdateBanner()
                    content
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .background(WindowAccessor())

            if let notice = model.notice {
                VStack {
                    Spacer()
                    NoticeToast(text: notice)
                        .padding(.bottom, 26)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .allowsHitTesting(false)
            }

            if dropTargeted {
                DropGlowOverlay()
                    .transition(.opacity)
                    .allowsHitTesting(false)
            }
        }
        .easyTheme(settings.themePalette)
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: model.notice)
        .animation(.easeInOut(duration: 0.2), value: model.tab)
        .animation(.easeInOut(duration: 0.18), value: dropTargeted)
        .ignoresSafeArea()
        .onDrop(
            of: [UTType.fileURL.identifier, UTType.url.identifier, UTType.plainText.identifier],
            isTargeted: $dropTargeted
        ) { providers in
            handleDrop(providers)
            return true
        }
        .sheet(item: $importer.editing) { target in
            EditorView(sourceURL: target.url, title: target.title)
                .easyTheme(settings.themePalette)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.tab {
        case .downloads:
            DownloadsView()
                .transition(.opacity)
        case .editor:
            EditorHubView()
                .transition(.opacity)
        case .settings:
            SettingsView()
                .transition(.opacity)
        }
    }

    private func handleDrop(_ providers: [NSItemProvider]) {
        for provider in providers {
            let fileType = UTType.fileURL.identifier
            if provider.hasItemConformingToTypeIdentifier(fileType) {
                provider.loadItem(forTypeIdentifier: fileType, options: nil) { item, _ in
                    let url: URL?
                    if let data = item as? Data {
                        url = URL(dataRepresentation: data, relativeTo: nil)
                    } else if let value = item as? URL {
                        url = value
                    } else if let text = item as? String {
                        url = URL(string: text)
                    } else {
                        url = nil
                    }
                    guard let url else { return }
                    Task { @MainActor in
                        _ = model.importFileURLs([url])
                    }
                }
            } else if provider.canLoadObject(ofClass: NSURL.self) {
                _ = provider.loadObject(ofClass: NSURL.self) { object, _ in
                    guard let url = object as? URL else { return }
                    Task { @MainActor in
                        model.handleDroppedLink(url)
                    }
                }
            } else if provider.canLoadObject(ofClass: NSString.self) {
                _ = provider.loadObject(ofClass: NSString.self) { object, _ in
                    guard let text = object as? String,
                          let url = URLParser.firstURL(in: text) else { return }
                    Task { @MainActor in
                        model.handleDroppedLink(url)
                    }
                }
            }
        }
    }
}

// MARK: - Side rail

struct SideRail: View {
    @EnvironmentObject private var model: AppModel
    @Namespace private var namespace

    var body: some View {
        VStack(spacing: 8) {
            BrandMark(size: 42)
                .padding(.top, 16)
                .padding(.bottom, 8)

            RailNavButton(icon: "arrow.down.circle.fill", title: "Downloads", selected: model.tab == .downloads, namespace: namespace) {
                withAnimation(.spring(response: 0.38, dampingFraction: 0.72)) { model.tab = .downloads }
            }
            RailNavButton(icon: "scissors", title: "Editor", selected: model.tab == .editor, namespace: namespace) {
                withAnimation(.spring(response: 0.38, dampingFraction: 0.72)) { model.tab = .editor }
            }
            RailNavButton(icon: "slider.horizontal.3", title: "Settings", selected: model.tab == .settings, namespace: namespace) {
                withAnimation(.spring(response: 0.38, dampingFraction: 0.72)) { model.tab = .settings }
            }

            Spacer(minLength: 12)

            ToolPulseButton()
                .padding(.bottom, 8)
        }
        .padding(.horizontal, 10)
        .frame(width: 88)
        .frame(maxHeight: .infinity)
        .background {
            ZStack {
                RoundedRectangle(cornerRadius: 34, style: .continuous)
                    .fill(.ultraThinMaterial)
                RoundedRectangle(cornerRadius: 34, style: .continuous)
                    .fill(LinearGradient(
                        colors: [Color.white.opacity(0.13), Color.white.opacity(0.03), Color.white.opacity(0.05)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ))
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: 34, style: .continuous)
                .strokeBorder(LinearGradient(
                    colors: [Color.white.opacity(0.4), Color.white.opacity(0.07), Color.white.opacity(0.15)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.3), radius: 22, x: 0, y: 12)
    }
}

struct RailNavButton: View {
    let icon: String
    let title: String
    let selected: Bool
    let namespace: Namespace.ID
    let action: () -> Void

    @Environment(\.easyTheme) private var theme
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .semibold))
                    .symbolRenderingMode(.hierarchical)
                    .symbolEffect(.bounce, value: selected)
                    .frame(height: 23)
                Text(title)
                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(selected ? Color.white : Color.white.opacity(hover ? 0.92 : 0.55))
            .frame(width: 68, height: 58)
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: 19, style: .continuous)
                        .fill(LinearGradient(
                            colors: [theme.accent.opacity(0.58), theme.accent2.opacity(0.4)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ))
                        .overlay(RoundedRectangle(cornerRadius: 19, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.34), lineWidth: 1))
                        .shadow(color: theme.glow.opacity(0.5), radius: 14, x: 0, y: 6)
                        .matchedGeometryEffect(id: "rail.selection", in: namespace)
                } else if hover {
                    RoundedRectangle(cornerRadius: 19, style: .continuous)
                        .fill(Color.white.opacity(0.09))
                }
            }
            .scaleEffect(hover && !selected ? 1.06 : 1)
            .contentShape(RoundedRectangle(cornerRadius: 19, style: .continuous))
        }
        .buttonStyle(PressBounceStyle())
        .onHover { hover = $0 }
        .animation(.spring(response: 0.3, dampingFraction: 0.65), value: hover)
        .help(title)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct ToolPulseButton: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.easyTheme) private var theme
    @State private var hover = false

    private var color: Color {
        if !model.toolStatus.ytDlpFound { return Color(hex: 0xFF6B81) }
        return model.toolStatus.ffmpegFound ? Color(hex: 0x3EE08F) : Color(hex: 0xFFC857)
    }

    var body: some View {
        Button {
            withAnimation(.spring(response: 0.38, dampingFraction: 0.72)) { model.tab = .settings }
        } label: {
            VStack(spacing: 5) {
                ZStack {
                    Circle().fill(color.opacity(hover ? 0.28 : 0.16)).frame(width: 36, height: 36)
                    Circle().strokeBorder(color.opacity(hover ? 0.8 : 0.45), lineWidth: 1.2).frame(width: 36, height: 36)
                    Circle().fill(color).frame(width: 9, height: 9).shadow(color: color.opacity(0.9), radius: 6)
                }
                .frame(height: 23)
                .scaleEffect(hover ? 1.08 : 1)
                Text("Tools")
                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(hover ? 0.92 : 0.55))
            }
            .frame(width: 68, height: 58)
            .background {
                if hover {
                    RoundedRectangle(cornerRadius: 19, style: .continuous).fill(Color.white.opacity(0.09))
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 19, style: .continuous))
        }
        .buttonStyle(PressBounceStyle())
        .onHover { hover = $0 }
        .animation(.spring(response: 0.3, dampingFraction: 0.65), value: hover)
        .help(tooltip)
        .accessibilityLabel("Tool status: \(model.toolStatus.label)")
    }

    private var tooltip: String {
        let status = model.toolStatus
        let yt = status.ytDlp.version.map { " (v\($0))" } ?? ""
        let ff = status.ffmpeg.version.map { " (v\($0))" } ?? ""
        let probe = status.ffprobe.version.map { " (v\($0))" } ?? ""
        return [
            "yt-dlp: \(status.ytDlp.url?.path ?? "not found")\(yt)",
            "ffmpeg: \(status.ffmpeg.url?.path ?? "not found")\(ff)",
            "ffprobe: \(status.ffprobe.url?.path ?? "not found")\(probe)",
            "Click to open Settings."
        ].joined(separator: "\n")
    }
}

// MARK: - Header

struct ScreenHeader: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.easyTheme) private var theme

    private var title: String {
        switch model.tab {
        case .downloads: return "Downloads"
        case .editor: return "Editor"
        case .settings: return "Settings"
        }
    }

    private var subtitle: String {
        switch model.tab {
        case .downloads: return "Copy a link or drop it here. easyup! keeps the video."
        case .editor: return "Drop any video. Easyup! fixes it and opens the editor."
        case .settings: return "Make the window, downloads and tools yours."
        }
    }

    private var icon: String {
        switch model.tab {
        case .downloads: return "arrow.down.circle.fill"
        case .editor: return "scissors"
        case .settings: return "slider.horizontal.3"
        }
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 9) {
                    Image(systemName: icon)
                        .font(.system(size: 20, weight: .semibold))
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(theme.accent)
                        .contentTransition(.symbolEffect(.replace))
                    Text(title)
                        .font(.system(size: 27, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white.opacity(0.97))
                        .contentTransition(.opacity)
                }
                Text(subtitle)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.52))
            }
            Spacer()
            ToolStatusChip(status: model.toolStatus) {
                withAnimation(.spring(response: 0.38, dampingFraction: 0.72)) { model.tab = .settings }
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 24)
        .padding(.bottom, 12)
    }
}

struct ToolStatusChip: View {
    let status: ToolStatus
    let action: () -> Void

    @Environment(\.easyTheme) private var theme
    @State private var hover = false

    private var color: Color {
        if !status.ytDlpFound { return Color(hex: 0xFF6B81) }
        return status.ffmpegFound ? Color(hex: 0x3EE08F) : Color(hex: 0xFFC857)
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Circle()
                    .fill(color)
                    .frame(width: 7, height: 7)
                    .shadow(color: color.opacity(0.8), radius: 4)
                Text(status.label)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(hover ? 0.95 : 0.75))
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .background(Capsule().fill(hover ? theme.accent.opacity(0.16) : Color.white.opacity(0.07)))
            .overlay(Capsule().strokeBorder(Color.white.opacity(hover ? 0.3 : 0.12), lineWidth: 1))
            .shadow(color: hover ? theme.glow.opacity(0.3) : .clear, radius: 10, x: 0, y: 4)
            .scaleEffect(hover ? 1.04 : 1)
        }
        .buttonStyle(PressBounceStyle())
        .onHover { hover = $0 }
        .animation(.spring(response: 0.28, dampingFraction: 0.62), value: hover)
        .help(tooltip)
        .accessibilityLabel("Tool status: \(status.label)")
    }

    private var tooltip: String {
        var lines: [String] = []
        let yt = status.ytDlp.version.map { " (v\($0))" } ?? ""
        let ff = status.ffmpeg.version.map { " (v\($0))" } ?? ""
        let probe = status.ffprobe.version.map { " (v\($0))" } ?? ""
        lines.append("yt-dlp: \(status.ytDlp.url?.path ?? "not found")\(yt)")
        lines.append("ffmpeg: \(status.ffmpeg.url?.path ?? "not found")\(ff)")
        lines.append("ffprobe: \(status.ffprobe.url?.path ?? "not found")\(probe)")
        lines.append("Click to open Settings.")
        return lines.joined(separator: "\n")
    }
}

// MARK: - Update banner

/// In-app notice shown under the header when a new version is ready.
struct UpdateBanner: View {
    @EnvironmentObject private var updates: UpdateService
    @Environment(\.easyTheme) private var theme

    var body: some View {
        if case .available(let release) = updates.phase, updates.bannerVisible {
            HStack(spacing: 12) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Color(hex: 0x7CE3B0))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Update available — easyup! \(release.version)")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.95))
                    Text(bannerDetail(release))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.55))
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                Spacer(minLength: 10)
                Button("Later") { updates.dismissBanner() }
                    .buttonStyle(SecondaryButtonStyle())
                if updates.canInstall {
                    Button("Install update") { updates.install() }
                        .buttonStyle(PrimaryButtonStyle())
                } else {
                    Button("View release") { NSWorkspace.shared.open(release.pageURL) }
                        .buttonStyle(SecondaryButtonStyle())
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(maxWidth: 1040)
            .glassCard(cornerRadius: 18)
            .padding(.horizontal, 24)
            .padding(.bottom, 8)
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }

    private func bannerDetail(_ release: UpdateRelease) -> String {
        let lines = release.notes
            .split(whereSeparator: { $0.isNewline })
            .map(String.init)
            .map { line -> String in
                var text = line
                text = text.replacingOccurrences(of: #"!\[[^\]]*\]\([^)]*\)"#, with: "", options: .regularExpression)
                text = text.replacingOccurrences(of: #"\[([^\]]*)\]\([^)]*\)"#, with: "$1", options: .regularExpression)
                text = text.replacingOccurrences(of: #"[#*_`>]"#, with: "", options: .regularExpression)
                return text.trimmingCharacters(in: .whitespaces)
            }
        guard let first = lines.first(where: { !$0.isEmpty }) else {
            return "A new version is ready to install."
        }
        return first.count > 140 ? String(first.prefix(140)) + "…" : first
    }
}

// MARK: - Drop overlay

struct DropGlowOverlay: View {
    @Environment(\.easyTheme) private var theme
    @State private var pulse = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.28)

            RoundedRectangle(cornerRadius: 34, style: .continuous)
                .strokeBorder(theme.accent.opacity(0.9), style: StrokeStyle(lineWidth: 3, dash: [14, 10]))
                .padding(12)

            VStack(spacing: 10) {
                Image(systemName: "arrow.down.doc.fill")
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(LinearGradient(colors: [theme.accent, theme.accent2], startPoint: .top, endPoint: .bottom))
                    .symbolEffect(.bounce, value: pulse)
                Text("Drop to collect or edit")
                    .font(.system(size: 19, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text("Links go to Downloads. Video files open in the Editor.")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.6))
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 22)
            .glassCard(cornerRadius: 28)
            .scaleEffect(pulse ? 1.03 : 0.98)
        }
        .ignoresSafeArea()
        .onAppear {
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { pulse = true }
        }
    }
}
