import SwiftUI

struct DownloadsView: View {
    @EnvironmentObject private var downloads: DownloadManager
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ScrollView(.vertical) {
            VStack(spacing: 16) {
                CaptureCard()

                let items = downloads.items
                if items.isEmpty {
                    EmptyStateView()
                } else {
                    QueueHeader()
                    LazyVStack(spacing: 10) {
                        ForEach(items) { item in
                            DownloadRow(item: item) {
                                if let path = item.filePath {
                                    model.openEditor(
                                        url: URL(fileURLWithPath: path),
                                        title: item.displayTitle
                                    )
                                }
                            }
                            .transition(.asymmetric(
                                insertion: .move(edge: .top).combined(with: .opacity),
                                removal: .opacity.combined(with: .scale(scale: 0.97))
                            ))
                        }
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 4)
            .padding(.bottom, 28)
            .frame(maxWidth: 1040)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: downloads.items.map(\.id))
    }
}

// MARK: - Capture card

struct CaptureCard: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.easyTheme) private var theme
    @FocusState private var fieldFocused: Bool

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "link")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(theme.accent)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(theme.accent.opacity(0.18)))
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.12), lineWidth: 1))

                TextField("Paste a video link…", text: $model.inputText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.white)
                    .focused($fieldFocused)
                    .onSubmit { model.submitInput() }

                if !model.inputText.isEmpty {
                    IconButton(systemName: "xmark", help: "Clear", size: 26) {
                        model.inputText = ""
                    }
                }

                Button {
                    model.pasteFromClipboard()
                } label: {
                    Label("Paste", systemImage: "doc.on.clipboard")
                }
                .buttonStyle(SecondaryButtonStyle())
                .help("Paste a link from the clipboard")

                Button {
                    model.submitInput()
                } label: {
                    Label("Download", systemImage: "arrow.down")
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!model.hasValidInput)
                .opacity(model.hasValidInput ? 1 : 0.45)
            }
            .padding(8)
            .padding(.leading, 4)
            .background {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Color.black.opacity(0.24))
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .strokeBorder(
                                fieldFocused ? theme.accent.opacity(0.75) : Color.white.opacity(0.11),
                                lineWidth: fieldFocused ? 1.5 : 1
                            )
                    )
                    .shadow(color: fieldFocused ? theme.glow.opacity(0.32) : .clear, radius: 14, x: 0, y: 4)
            }
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: fieldFocused)

            Rectangle()
                .fill(Color.white.opacity(0.08))
                .frame(height: 1)

            HStack(spacing: 14) {
                HStack(spacing: 12) {
                    ToggleSwitch(
                        isOn: $settings.autoDownloadFromClipboard,
                        tint: Color(hex: 0x2FD98A),
                        label: "Copy & Download"
                    )
                    Button {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.65)) {
                            settings.autoDownloadFromClipboard.toggle()
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Copy & Download")
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.95))
                            Text(settings.autoDownloadFromClipboard
                                 ? "On — copied links start automatically"
                                 : "Off — copy a link to start it")
                                .font(.system(size: 11.5))
                                .foregroundStyle(settings.autoDownloadFromClipboard
                                                 ? Color(hex: 0x7CE3B0)
                                                 : Color.white.opacity(0.5))
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Copy & Download")
                    .accessibilityValue(settings.autoDownloadFromClipboard ? "On" : "Off")
                }

                Spacer(minLength: 10)

                VStack(alignment: .trailing, spacing: 4) {
                    Text("SAVE TO")
                        .font(.system(size: 9.5, weight: .bold))
                        .tracking(1.1)
                        .foregroundStyle(.white.opacity(0.38))
                    HStack(spacing: 8) {
                        Button {
                            model.chooseFolder()
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "folder.fill")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(Color(hex: 0xFFD36A))
                                Text(model.folderDisplay)
                                    .font(.system(size: 12.5, weight: .medium))
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                    .foregroundStyle(.white.opacity(0.92))
                                Image(systemName: "chevron.up.chevron.down")
                                    .font(.system(size: 9, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.45))
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(Color.white.opacity(0.08)))
                            .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
                        }
                        .buttonStyle(PressBounceStyle())
                        .help("Choose download folder")

                        IconButton(systemName: "arrow.up.forward.app", help: "Show folder in Finder", size: 28) {
                            model.revealDownloadFolder()
                        }
                    }
                }
            }
        }
        .padding(18)
        .glassCard(cornerRadius: 28)
    }
}

// MARK: - Queue

struct QueueHeader: View {
    @EnvironmentObject private var downloads: DownloadManager

    var body: some View {
        let items = downloads.items
        HStack(spacing: 8) {
            Text("Queue")
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(.white.opacity(0.75))
            Text("\(items.count)")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.white.opacity(0.6))
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Capsule().fill(Color.white.opacity(0.08)))
            Spacer()
            if items.contains(where: { $0.status.isFinished }) {
                Button("Clear finished") {
                    withAnimation { downloads.clearFinished() }
                }
                .buttonStyle(SecondaryButtonStyle())
            }
        }
        .padding(.horizontal, 4)
        .padding(.top, 4)
    }
}

struct DownloadRow: View {
    @EnvironmentObject private var downloads: DownloadManager
    @Environment(\.easyTheme) private var theme
    let item: DownloadItem
    var onEdit: () -> Void = {}

    @State private var hover = false

    var body: some View {
        HStack(alignment: .center, spacing: 13) {
            SourceTile(info: item.source, size: 44)

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(item.displayTitle)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.96))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(item.title.isEmpty ? item.url.absoluteString : item.title)
                    Spacer(minLength: 6)
                    StatusPill(status: item.status)
                }

                Text(detailText)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(detailColor)
                    .lineLimit(item.status.isFailed || item.note != nil ? 2 : 1)
                    .truncationMode(.middle)
                    .monospacedDigit()
                    .help(detailText)

                if item.status.isActive {
                    ProgressBar(
                        progress: item.progress,
                        indefinite: item.progress == 0 && (item.status == .downloading || item.status == .preparing || item.status == .optimizing),
                        colors: barColors
                    )
                }
            }

            trailingActions
        }
        .padding(14)
        .glassCard(cornerRadius: 20)
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(
                    hover ? theme.accent.opacity(0.4) : Color.white.opacity(0),
                    lineWidth: 1
                )
        )
        .shadow(color: hover ? theme.glow.opacity(0.18) : .clear, radius: 16, x: 0, y: 8)
        .onHover { hover = $0 }
        .animation(.spring(response: 0.3, dampingFraction: 0.72), value: hover)
    }

    @ViewBuilder
    private var trailingActions: some View {
        HStack(spacing: 6) {
            switch item.status {
            case .queued, .preparing, .downloading, .processing, .optimizing:
                IconButton(systemName: "xmark", help: "Cancel download", size: 28) {
                    withAnimation { downloads.cancel(item.id) }
                }
            case .completed:
                if let path = item.filePath, FileManager.default.fileExists(atPath: path) {
                    Button {
                        onEdit()
                    } label: {
                        Label("Edit", systemImage: "scissors")
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    .help("Trim, crop, change the aspect ratio, audio and more")
                    IconButton(systemName: "folder", help: "Reveal in Finder", size: 28) {
                        downloads.reveal(item.id)
                    }
                }
                IconButton(systemName: "trash", help: "Remove from list", size: 28) {
                    withAnimation { downloads.remove(item.id) }
                }
            case .failed, .cancelled:
                IconButton(systemName: "arrow.clockwise", help: "Try again", size: 28) {
                    withAnimation { downloads.retry(item.id) }
                }
                IconButton(systemName: "xmark", help: "Remove from list", size: 28) {
                    withAnimation { downloads.remove(item.id) }
                }
            }
        }
    }

    private var detailText: String {
        switch item.status {
        case .queued:
            return "Waiting for a free slot"
        case .preparing:
            return "Reading video info…"
        case .downloading:
            var parts: [String] = ["\(Int((item.progress * 100).rounded()))%"]
            if let speed = item.speed { parts.append(formatSpeed(speed)) }
            if let eta = item.eta { parts.append("\(formatETA(eta)) left") }
            return parts.joined(separator: "  ·  ")
        case .processing:
            return "Merging audio and video, adding metadata…"
        case .optimizing:
            if item.progress > 0.01 {
                return "Optimizing for playback…  \(Int((item.progress * 100).rounded()))%"
            }
            return "Checking the video and optimizing for playback…"
        case .completed:
            var parts: [String] = []
            if let path = item.filePath {
                if let size = fileSize(at: path) { parts.append(formatBytes(size)) }
                let folder = (path as NSString).deletingLastPathComponent
                parts.append("Saved to \((folder as NSString).lastPathComponent)")
            } else if let total = item.totalBytes {
                parts.append(formatBytes(total))
            }
            if let note = item.note, !note.isEmpty { parts.append(note) }
            return parts.isEmpty ? "Saved" : parts.joined(separator: "  ·  ")
        case .failed(let message):
            return message
        case .cancelled:
            return "Canceled"
        }
    }

    private var detailColor: Color {
        if item.status.isFailed { return Color(hex: 0xFF9AAC) }
        if case .completed = item.status { return Color.white.opacity(0.5) }
        return Color.white.opacity(0.55)
    }

    private var barColors: [Color] {
        let theme = self.theme
        switch item.status {
        case .processing: return [Color(hex: 0xB18CFF), Color(hex: 0xF07CD0)]
        case .optimizing: return [theme.warm, Color(hex: 0xFF9F5A)]
        case .downloading: return [theme.accent, theme.accent2]
        default: return [Color(hex: 0x7FA8FF), Color(hex: 0x8E7BFF)]
        }
    }

    private func fileSize(at path: String) -> Int64? {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: path),
              let number = attrs[.size] as? NSNumber else { return nil }
        return number.int64Value
    }
}

// MARK: - Empty state

struct EmptyStateView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.easyTheme) private var theme
    private let sites = ["YouTube", "Instagram", "TikTok", "X", "Vimeo", "Twitch", "Reddit"]

    var body: some View {
        VStack(spacing: 18) {
            ZStack {
                Circle()
                    .fill(RadialGradient(
                        colors: [theme.accent.opacity(0.4), .clear],
                        center: .center,
                        startRadius: 0,
                        endRadius: 92
                    ))
                    .frame(width: 184, height: 184)
                Circle()
                    .fill(.ultraThinMaterial)
                    .frame(width: 84, height: 84)
                    .overlay(Circle().strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(0.48), Color.white.opacity(0.08)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ), lineWidth: 1
                    ))
                    .shadow(color: .black.opacity(0.3), radius: 18, x: 0, y: 10)
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 36, weight: .semibold))
                    .foregroundStyle(LinearGradient(
                        colors: [theme.accent, theme.accent2],
                        startPoint: .top,
                        endPoint: .bottom
                    ))
            }

            VStack(spacing: 6) {
                Text("Copy a link. Keep the video.")
                    .font(.system(size: 21, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.96))
                Text("Turn on Copy & Download, then copy a video link from YouTube, Instagram, TikTok or any site yt-dlp supports. Paste one above if you prefer.")
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.52))
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)
                    .frame(maxWidth: 460)
            }

            HStack(spacing: 8) {
                step(number: "1", icon: "doc.on.doc", title: "Copy a link", caption: "or drop it here")
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.white.opacity(0.25))
                step(number: "2", icon: "wand.and.stars", title: "easyup! fixes it", caption: "MP4, ready everywhere")
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.white.opacity(0.25))
                step(number: "3", icon: "scissors", title: "Shape it", caption: "trim, crop, export")
            }
            .frame(maxWidth: 620)

            HStack(spacing: 8) {
                ForEach(sites, id: \.self) { name in
                    Text(name)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.62))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Color.white.opacity(0.06)))
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
                }
            }

            Button {
                withAnimation(.spring(response: 0.36, dampingFraction: 0.75)) { model.tab = .editor }
            } label: {
                Label("Open the Editor", systemImage: "scissors")
            }
            .buttonStyle(SecondaryButtonStyle())
            .help("Drop in any video, even one that was not downloaded with easyup!")
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 30)
        .padding(.horizontal, 20)
        .glassCard(cornerRadius: 28)
        .padding(.top, 4)
    }

    private func step(number: String, icon: String, title: String, caption: String) -> some View {
        VStack(spacing: 5) {
            HStack(spacing: 5) {
                Text(number)
                    .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white.opacity(0.75))
                    .frame(width: 16, height: 16)
                    .background(Circle().fill(theme.accent.opacity(0.35)))
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(theme.accent)
            }
            Text(title)
                .font(.system(size: 11.5, weight: .bold, design: .rounded))
                .foregroundStyle(.white.opacity(0.9))
            Text(caption)
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.42))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 11)
        .padding(.horizontal, 6)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.055)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.09), lineWidth: 1))
    }
}
