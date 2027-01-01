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
                    LazyVStack(spacing: 8) {
                        ForEach(items) { item in
                            DownloadRow(item: item) {
                                if let path = item.filePath {
                                    model.openEditor(
                                        url: URL(fileURLWithPath: path),
                                        title: item.displayTitle
                                    )
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 28)
            .padding(.top, 4)
            .padding(.bottom, 32)
            .frame(maxWidth: 1040)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .animation(.easeOut(duration: 0.15), value: downloads.items.map(\.id))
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
            HStack(spacing: 8) {
                Image(systemName: "link")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(theme.accent)
                    .frame(width: 30, height: 30)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(theme.accent.opacity(0.14))
                    )

                TextField("Paste a video link…", text: $model.inputText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14, weight: .regular))
                    .foregroundStyle(Color.white.opacity(0.94))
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
            .padding(7)
            .padding(.leading, 3)
            .background {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.black.opacity(0.26))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(
                                fieldFocused ? theme.accent.opacity(0.65) : Color.white.opacity(0.10),
                                lineWidth: fieldFocused ? 1.2 : 0.8
                            )
                    )
            }
            .animation(.easeOut(duration: 0.12), value: fieldFocused)

            Rectangle()
                .fill(Luxury.hairline)
                .frame(height: 1)

            HStack(spacing: 14) {
                HStack(spacing: 10) {
                    ToggleSwitch(
                        isOn: $settings.autoDownloadFromClipboard,
                        tint: Luxury.gold,
                        label: "Copy & Download"
                    )
                    Button {
                        settings.autoDownloadFromClipboard.toggle()
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Copy & Download")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(Color.white.opacity(0.92))
                            Text(settings.autoDownloadFromClipboard
                                 ? "On — copied links start automatically"
                                 : "Off — copy a link to start it")
                                .font(.system(size: 11.5))
                                .foregroundStyle(settings.autoDownloadFromClipboard
                                                 ? theme.accent.opacity(0.9)
                                                 : Color.white.opacity(0.48))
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
                        .font(.system(size: 9.5, weight: .semibold))
                        .tracking(0.8)
                        .foregroundStyle(Color.white.opacity(0.36))
                    HStack(spacing: 6) {
                        Button {
                            model.chooseFolder()
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "folder")
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(Luxury.gold)
                                Text(model.folderDisplay)
                                    .font(.system(size: 12, weight: .medium))
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                    .foregroundStyle(Color.white.opacity(0.90))
                                Image(systemName: "chevron.up.chevron.down")
                                    .font(.system(size: 8.5, weight: .semibold))
                                    .foregroundStyle(Color.white.opacity(0.40))
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(Color.white.opacity(0.06))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.8)
                            )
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
        .padding(16)
        .glassCard(cornerRadius: 14)
    }
}

// MARK: - Queue

struct QueueHeader: View {
    @EnvironmentObject private var downloads: DownloadManager

    var body: some View {
        let items = downloads.items
        HStack(spacing: 8) {
            Text("Queue")
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.72))
            Text("\(items.count)")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.55))
                .padding(.horizontal, 6)
                .padding(.vertical, 1.5)
                .background(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(Color.white.opacity(0.07))
                )
            Spacer()
            if items.contains(where: { $0.status.isFinished }) {
                Button("Clear finished") {
                    downloads.clearFinished()
                }
                .buttonStyle(SecondaryButtonStyle())
            }
        }
        .padding(.horizontal, 2)
        .padding(.top, 2)
    }
}

struct DownloadRow: View {
    @EnvironmentObject private var downloads: DownloadManager
    @Environment(\.easyTheme) private var theme
    let item: DownloadItem
    var onEdit: () -> Void = {}

    @State private var hover = false

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            SourceTile(info: item.source, size: 42)

            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(item.displayTitle)
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.94))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(item.title.isEmpty ? item.url.absoluteString : item.title)
                    Spacer(minLength: 6)
                    StatusPill(status: item.status)
                }

                Text(detailText)
                    .font(.system(size: 11.5, weight: .regular))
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
        .glassCard(cornerRadius: 12)
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(
                    hover ? theme.accent.opacity(0.22) : Color.clear,
                    lineWidth: 0.8
                )
        )
        .onHover { hover = $0 }
        .animation(.easeOut(duration: 0.10), value: hover)
    }

    @ViewBuilder
    private var trailingActions: some View {
        HStack(spacing: 6) {
            switch item.status {
            case .queued, .preparing, .downloading, .processing, .optimizing:
                IconButton(systemName: "xmark", help: "Cancel download", size: 28) {
                    downloads.cancel(item.id)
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
                    downloads.remove(item.id)
                }
            case .failed, .cancelled:
                IconButton(systemName: "arrow.clockwise", help: "Try again", size: 28) {
                    downloads.retry(item.id)
                }
                IconButton(systemName: "xmark", help: "Remove from list", size: 28) {
                    downloads.remove(item.id)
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
        if item.status.isFailed { return Color(hex: 0xE7919C) }
        if case .completed = item.status { return Color.white.opacity(0.46) }
        return Color.white.opacity(0.50)
    }

    private var barColors: [Color] {
        let theme = self.theme
        switch item.status {
        case .processing: return [theme.accent, theme.accent2]
        case .optimizing: return [theme.warm, theme.accent]
        case .downloading: return [theme.accent, theme.accent2]
        default: return [theme.accent.opacity(0.7), theme.accent]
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
                        colors: [theme.accent.opacity(0.16), .clear],
                        center: .center,
                        startRadius: 0,
                        endRadius: 78
                    ))
                    .frame(width: 150, height: 150)
                Circle()
                    .fill(Color(hex: 0x101013, opacity: 0.85))
                    .frame(width: 66, height: 66)
                    .overlay(Circle().strokeBorder(theme.accent.opacity(0.35), lineWidth: 1))
                Image(systemName: "arrow.down")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(theme.accent)
            }

            VStack(spacing: 5) {
                Text("Copy a link. Keep the video.")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.94))
                Text("Turn on Copy & Download, then copy a video link from YouTube, Instagram, TikTok or any site yt-dlp supports. Paste one above if you prefer.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(Color.white.opacity(0.48))
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)
                    .frame(maxWidth: 440)
            }

            HStack(spacing: 8) {
                step(number: "1", icon: "doc.on.doc", title: "Copy a link", caption: "or drop it here")
                Image(systemName: "chevron.right")
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.22))
                step(number: "2", icon: "wand.and.stars", title: "easyup! fixes it", caption: "MP4, ready everywhere")
                Image(systemName: "chevron.right")
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.22))
                step(number: "3", icon: "scissors", title: "Shape it", caption: "trim, crop, export")
            }
            .frame(maxWidth: 580)

            HStack(spacing: 6) {
                ForEach(sites, id: \.self) { name in
                    Text(name)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.56))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(Color.white.opacity(0.05))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.8)
                        )
                }
            }

            Button {
                model.tab = .editor
            } label: {
                Label("Open the Editor", systemImage: "scissors")
            }
            .buttonStyle(SecondaryButtonStyle())
            .help("Drop in any video, even one that was not downloaded with easyup!")
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .padding(.horizontal, 24)
        .glassCard(cornerRadius: 14)
    }

    private func step(number: String, icon: String, title: String, caption: String) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: 5) {
                Text(number)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(theme.accent.opacity(0.9))
                    .frame(width: 15, height: 15)
                    .background(Circle().fill(theme.accent.opacity(0.14)))
                Image(systemName: icon)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(theme.accent)
            }
            Text(title)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.88))
            Text(caption)
                .font(.system(size: 10))
                .foregroundStyle(Color.white.opacity(0.40))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .padding(.horizontal, 6)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.white.opacity(0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.white.opacity(0.07), lineWidth: 0.8)
        )
    }
}
