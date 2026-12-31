import AppKit
import SwiftUI

struct RootView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ZStack {
            AmbientBackground()

            VStack(spacing: 0) {
                TopBar()
                UpdateBanner()
                content
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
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
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: model.notice)
        .animation(.easeInOut(duration: 0.18), value: model.tab)
        .ignoresSafeArea()
    }

    @ViewBuilder
    private var content: some View {
        switch model.tab {
        case .downloads:
            DownloadsView()
                .transition(.opacity)
        case .settings:
            SettingsView()
                .transition(.opacity)
        }
    }
}

struct TopBar: View {
    @EnvironmentObject private var model: AppModel
    @Namespace private var namespace

    var body: some View {
        ZStack {
            HStack {
                HStack(spacing: 10) {
                    BrandMark(size: 30)
                    Text("easyup!")
                        .font(.system(size: 19, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.96))
                }
                Spacer()
                ToolStatusChip(status: model.toolStatus) {
                    withAnimation { model.tab = .settings }
                }
            }
            .padding(.leading, 92)
            .padding(.trailing, 24)

            HStack(spacing: 4) {
                tabButton(.downloads, title: "Downloads", icon: "arrow.down.circle.fill")
                tabButton(.settings, title: "Settings", icon: "gearshape.fill")
            }
            .padding(4)
            .background(Capsule().fill(.ultraThinMaterial))
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
            .shadow(color: .black.opacity(0.22), radius: 12, x: 0, y: 6)
        }
        .frame(height: 64)
    }

    private func tabButton(_ tab: AppTab, title: String, icon: String) -> some View {
        let selected = model.tab == tab
        return Button {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) { model.tab = tab }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 12, weight: .semibold))
                Text(title).font(.system(size: 13, weight: .semibold, design: .rounded))
            }
            .foregroundStyle(selected ? Color.white : Color.white.opacity(0.55))
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background {
                if selected {
                    Capsule()
                        .fill(LinearGradient(
                            colors: [Color.white.opacity(0.24), Color.white.opacity(0.10)],
                            startPoint: .top,
                            endPoint: .bottom
                        ))
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.26), lineWidth: 0.8))
                        .shadow(color: Color(hex: 0x4C8DFF, opacity: 0.35), radius: 10, x: 0, y: 2)
                        .matchedGeometryEffect(id: "tab", in: namespace)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct ToolStatusChip: View {
    let status: ToolStatus
    let action: () -> Void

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
                    .foregroundStyle(.white.opacity(0.75))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Capsule().fill(Color.white.opacity(0.06)))
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
        }
        .buttonStyle(.plain)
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

/// In-app notice shown under the top bar when a new version is ready.
struct UpdateBanner: View {
    @EnvironmentObject private var updates: UpdateService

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
            .frame(maxWidth: 980)
            .glassCard(cornerRadius: 16)
            .padding(.horizontal, 28)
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
