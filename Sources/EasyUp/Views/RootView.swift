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
                        .padding(.bottom, 24)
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
        .animation(.easeOut(duration: 0.16), value: model.notice)
        .animation(.easeOut(duration: 0.10), value: dropTargeted)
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
        case .editor:
            EditorHubView()
        case .settings:
            SettingsView()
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

// MARK: - Sidebar

struct SideRail: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.easyTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 9) {
                BrandMark(size: 26)
                Text("easyup!")
                    .font(.system(size: 17, weight: .semibold, design: .serif))
                    .foregroundStyle(Luxury.paper)
            }
            .padding(.leading, 18)
            .padding(.top, 50)
            .padding(.bottom, 24)

            Text("WORKSPACE")
                .font(.system(size: 10, weight: .semibold))
                .tracking(0.9)
                .foregroundStyle(Color.white.opacity(0.34))
                .padding(.horizontal, 18)
                .padding(.bottom, 6)

            VStack(spacing: 2) {
                SidebarNavButton(icon: "arrow.down.circle", title: "Downloads", selected: model.tab == .downloads) {
                    model.tab = .downloads
                }
                SidebarNavButton(icon: "scissors", title: "Editor", selected: model.tab == .editor) {
                    model.tab = .editor
                }
                SidebarNavButton(icon: "slider.horizontal.3", title: "Settings", selected: model.tab == .settings) {
                    model.tab = .settings
                }
            }
            .padding(.horizontal, 10)

            Spacer(minLength: 12)

            SidebarToolsRow()
                .padding(.horizontal, 10)
                .padding(.bottom, 12)
        }
        .frame(width: 204)
        .frame(maxHeight: .infinity, alignment: .top)
        .background {
            ZStack {
                Color(hex: 0x09090B).opacity(0.55)
                LinearGradient(
                    colors: [Color.white.opacity(0.03), .clear],
                    startPoint: .top,
                    endPoint: .center
                )
            }
            .ignoresSafeArea()
        }
        .overlay(alignment: .trailing) {
            Rectangle()
                .fill(Color.white.opacity(0.07))
                .frame(width: 1)
                .ignoresSafeArea()
        }
    }
}

struct SidebarNavButton: View {
    let icon: String
    let title: String
    let selected: Bool
    let action: () -> Void

    @Environment(\.easyTheme) private var theme
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: icon)
                    .font(.system(size: 13.5, weight: .medium))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(selected ? theme.accent : Color.white.opacity(hover ? 0.78 : 0.54))
                    .frame(width: 18)
                Text(title)
                    .font(.system(size: 13, weight: selected ? .semibold : .medium))
                    .foregroundStyle(selected ? Color.white.opacity(0.96) : Color.white.opacity(hover ? 0.84 : 0.62))
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 9)
            .frame(height: 32)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(selected ? theme.accent.opacity(0.15) : (hover ? Color.white.opacity(0.055) : Color.clear))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(selected ? theme.accent.opacity(0.26) : Color.clear, lineWidth: 0.8)
            )
            .overlay(alignment: .leading) {
                if selected {
                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                        .fill(theme.accent)
                        .frame(width: 2.5, height: 15)
                        .offset(x: 1)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(PressBounceStyle())
        .onHover { hover = $0 }
        .animation(.easeOut(duration: 0.10), value: hover)
        .help(title)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct SidebarToolsRow: View {
    @EnvironmentObject private var model: AppModel
    @State private var hover = false

    private var color: Color {
        if !model.toolStatus.ytDlpFound { return Color(hex: 0xE0737E) }
        return model.toolStatus.ffmpegFound ? Color(hex: 0x73C993) : Color(hex: 0xE0B45C)
    }

    var body: some View {
        VStack(spacing: 10) {
            Rectangle()
                .fill(Luxury.hairline)
                .frame(height: 1)
            Button {
                model.tab = .settings
            } label: {
                HStack(spacing: 8) {
                    Circle()
                        .fill(color)
                        .frame(width: 7, height: 7)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(model.toolStatus.label)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(Color.white.opacity(hover ? 0.9 : 0.72))
                        Text("Tools")
                            .font(.system(size: 10))
                            .foregroundStyle(Color.white.opacity(0.36))
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color.white.opacity(hover ? 0.06 : 0.025))
                )
                .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
            .buttonStyle(PressBounceStyle())
            .onHover { hover = $0 }
            .animation(.easeOut(duration: 0.10), value: hover)
            .help(tooltip)
            .accessibilityLabel("Tool status: \(model.toolStatus.label)")
        }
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
        case .editor: return "Drop any video. easyup! fixes it and opens the editor."
        case .settings: return "Make the window, downloads and tools yours."
        }
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.96))
                Text(subtitle)
                    .font(.system(size: 12.5, weight: .regular))
                    .foregroundStyle(Color.white.opacity(0.48))
            }
            Spacer(minLength: 12)
            ToolStatusChip(status: model.toolStatus) {
                model.tab = .settings
            }
            .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 6 }
        }
        .padding(.horizontal, 28)
        .padding(.top, 22)
        .padding(.bottom, 14)
    }
}

struct ToolStatusChip: View {
    let status: ToolStatus
    let action: () -> Void

    @Environment(\.easyTheme) private var theme
    @State private var hover = false

    private var color: Color {
        if !status.ytDlpFound { return Color(hex: 0xE0737E) }
        return status.ffmpegFound ? Color(hex: 0x73C993) : Color(hex: 0xE0B45C)
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Circle()
                    .fill(color)
                    .frame(width: 6, height: 6)
                Text(status.label)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Color.white.opacity(hover ? 0.9 : 0.68))
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.white.opacity(hover ? 0.08 : 0.045))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(Color.white.opacity(hover ? 0.16 : 0.09), lineWidth: 0.8)
            )
        }
        .buttonStyle(PressBounceStyle())
        .onHover { hover = $0 }
        .animation(.easeOut(duration: 0.10), value: hover)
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

    var body: some View {
        if case .available(let release) = updates.phase, updates.bannerVisible {
            HStack(spacing: 12) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(Luxury.gold)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Update available — easyup! \(release.version)")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.93))
                    Text(bannerDetail(release))
                        .font(.system(size: 11.5, weight: .regular))
                        .foregroundStyle(Color.white.opacity(0.52))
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
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: 1040)
            .glassCard(cornerRadius: 12)
            .padding(.horizontal, 28)
            .padding(.bottom, 10)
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

    var body: some View {
        ZStack {
            Color.black.opacity(0.34)

            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(theme.accent.opacity(0.85), style: StrokeStyle(lineWidth: 2, dash: [10, 7]))
                .padding(12)

            VStack(spacing: 8) {
                Image(systemName: "arrow.down.doc")
                    .font(.system(size: 28, weight: .medium))
                    .foregroundStyle(theme.accent)
                Text("Drop to collect or edit")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.95))
                Text("Links go to Downloads. Video files open in the Editor.")
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(Color.white.opacity(0.55))
            }
            .padding(.horizontal, 26)
            .padding(.vertical, 20)
            .glassCard(cornerRadius: 14)
        }
        .ignoresSafeArea()
    }
}
