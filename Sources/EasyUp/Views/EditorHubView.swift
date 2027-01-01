import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Drop zone for local videos. Files are auto-fixed and opened in the editor.
struct EditorHubView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var importer: LocalImporter
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.easyTheme) private var theme
    @State private var targeted = false

    var body: some View {
        ScrollView(.vertical) {
            VStack(spacing: 16) {
                dropZone

                if !importer.jobs.isEmpty {
                    importList
                }

                HStack(alignment: .top, spacing: 12) {
                    EditorTipCard(
                        icon: "scissors",
                        title: "Trim & crop",
                        text: "Cut the ends, change the aspect ratio and remove a watermark."
                    )
                    EditorTipCard(
                        icon: "wand.and.stars",
                        title: "Auto-fix",
                        text: settings.autoRemux
                            ? "Videos that are not compatible are remuxed to MP4 first."
                            : "Auto-fix is off. The editor opens the file as it is."
                    )
                    EditorTipCard(
                        icon: "square.and.arrow.up",
                        title: "Keep the original",
                        text: "Exports save a new MP4 beside the source file."
                    )
                }
            }
            .padding(.horizontal, 28)
            .padding(.top, 4)
            .padding(.bottom, 32)
            .frame(maxWidth: 1040)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .animation(.easeOut(duration: 0.15), value: importer.jobs.map(\.id))
    }

    // MARK: - Drop zone

    private var dropZone: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(RadialGradient(
                        colors: [theme.accent.opacity(targeted ? 0.22 : 0.11), .clear],
                        center: .center,
                        startRadius: 0,
                        endRadius: 78
                    ))
                    .frame(width: 150, height: 150)
                Circle()
                    .fill(Color(hex: 0x101013, opacity: 0.85))
                    .frame(width: 72, height: 72)
                    .overlay(Circle().strokeBorder(theme.accent.opacity(targeted ? 0.75 : 0.32), lineWidth: 1))
                Image(systemName: targeted ? "arrow.down.doc" : "film")
                    .font(.system(size: 26, weight: .medium))
                    .foregroundStyle(theme.accent)
            }

            VStack(spacing: 5) {
                Text(targeted ? "Release to open in the Editor" : "Drop a video to edit")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.94))
                Text("Any video file works — even one that was not downloaded with easyup!. When Auto-fix videos is on, easyup! remuxes it to a compatible MP4 before the editor opens.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(Color.white.opacity(0.48))
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)
                    .frame(maxWidth: 520)
            }

            HStack(spacing: 10) {
                Button {
                    model.chooseVideoToEdit()
                } label: {
                    Label("Choose video…", systemImage: "folder")
                }
                .buttonStyle(PrimaryButtonStyle())

                if !settings.autoRemux {
                    HStack(spacing: 5) {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.system(size: 10, weight: .medium))
                        Text("Auto-fix is off")
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .foregroundStyle(Color(hex: 0xE0B45C))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color(hex: 0xE0B45C, opacity: 0.10))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(Color(hex: 0xE0B45C, opacity: 0.22), lineWidth: 0.8)
                    )
                    .help("Turn on Auto-fix videos in Settings to remux dropped videos automatically.")
                }
            }
        }
        .padding(.vertical, 34)
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity)
        .glassCard(cornerRadius: 14)
        .overlay {
            if targeted {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(theme.accent.opacity(0.8), style: StrokeStyle(lineWidth: 1.5, dash: [8, 6]))
            }
        }
        .animation(.easeOut(duration: 0.10), value: targeted)
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .onDrop(of: [UTType.fileURL.identifier], isTargeted: $targeted) { providers in
            loadFiles(providers)
            return true
        }
    }

    // MARK: - Imports

    private var importList: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("Imports")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.72))
                Text("\(importer.jobs.count)")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.55))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Color.white.opacity(0.07))
                    )
                Spacer()
                if importer.jobs.contains(where: { $0.status.isFinished }) {
                    Button("Clear finished") {
                        importer.clearFinished()
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }
            }
            .padding(.horizontal, 2)
            .padding(.top, 2)

            LazyVStack(spacing: 8) {
                ForEach(importer.jobs) { job in
                    ImportRow(job: job)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
        }
    }

    private func loadFiles(_ providers: [NSItemProvider]) {
        for provider in providers {
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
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
        }
    }
}

// MARK: - Import row

struct ImportRow: View {
    @EnvironmentObject private var importer: LocalImporter
    @Environment(\.easyTheme) private var theme
    let job: LocalImportJob
    @State private var hover = false

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(LinearGradient(
                        colors: [Color(hex: 0x24242A), Color(hex: 0x16161A)],
                        startPoint: .top,
                        endPoint: .bottom
                    ))
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(theme.accent.opacity(0.28), lineWidth: 0.8)
                Image(systemName: "film")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(theme.accent)
            }
            .frame(width: 42, height: 42)

            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(job.title)
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.94))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 6)
                    ImportStatusPill(status: job.status)
                }

                Text(detailText)
                    .font(.system(size: 11.5, weight: .regular))
                    .foregroundStyle(detailColor)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .monospacedDigit()

                if case .fixing(let progress) = job.status {
                    ProgressBar(
                        progress: progress,
                        indefinite: progress <= 0.001,
                        colors: [theme.accent, theme.accent2]
                    )
                } else if case .reading = job.status {
                    ProgressBar(progress: 0, indefinite: true, colors: [theme.accent, theme.accent2])
                }
            }

            trailingActions
        }
        .padding(14)
        .glassCard(cornerRadius: 12)
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(hover ? theme.accent.opacity(0.22) : Color.clear, lineWidth: 0.8)
        )
        .onHover { hover = $0 }
        .animation(.easeOut(duration: 0.10), value: hover)
    }

    @ViewBuilder
    private var trailingActions: some View {
        HStack(spacing: 6) {
            switch job.status {
            case .queued, .reading, .fixing:
                IconButton(systemName: "xmark", help: "Cancel import", size: 28) {
                    importer.cancel(job.id)
                }
            case .ready:
                Button {
                    importer.open(job.id)
                } label: {
                    Label("Open editor", systemImage: "scissors")
                }
                .buttonStyle(SecondaryButtonStyle())
                if let output = job.outputURL, FileManager.default.fileExists(atPath: output.path) {
                    IconButton(systemName: "folder", help: "Reveal in Finder", size: 28) {
                        NSWorkspace.shared.activateFileViewerSelecting([output])
                    }
                }
                IconButton(systemName: "trash", help: "Remove from list", size: 28) {
                    importer.remove(job.id)
                }
            case .failed, .cancelled:
                IconButton(systemName: "arrow.clockwise", help: "Try again", size: 28) {
                    importer.retry(job.id)
                }
                IconButton(systemName: "xmark", help: "Remove from list", size: 28) {
                    importer.remove(job.id)
                }
            }
        }
    }

    private var detailText: String {
        switch job.status {
        case .queued:
            return "Waiting to be read…"
        case .reading:
            return "Reading video info…"
        case .fixing(let progress):
            if progress > 0.01 {
                let pct = Int((progress * 100).rounded())
                return "Fixing for playback…  \(pct)%"
            }
            return "Remuxing to a compatible MP4…"
        case .ready(let note):
            if let note, !note.isEmpty { return note }
            return "Ready to edit."
        case .failed(let message):
            return message
        case .cancelled:
            return "Canceled"
        }
    }

    private var detailColor: Color {
        switch job.status {
        case .failed: return Color(hex: 0xE7919C)
        default: return Color.white.opacity(0.50)
        }
    }
}

struct ImportStatusPill: View {
    let status: LocalImportStatus

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: 8, weight: .semibold))
            Text(label).font(.system(size: 10.5, weight: .medium))
        }
        .foregroundStyle(color)
        .padding(.horizontal, 6)
        .padding(.vertical, 2.5)
        .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(color.opacity(0.12)))
        .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(color.opacity(0.22), lineWidth: 0.8))
        .fixedSize()
    }

    private var label: String {
        switch status {
        case .queued: return "Waiting"
        case .reading: return "Reading"
        case .fixing: return "Fixing"
        case .ready: return "Ready"
        case .failed: return "Failed"
        case .cancelled: return "Canceled"
        }
    }

    private var symbol: String {
        switch status {
        case .queued: return "clock"
        case .reading: return "sparkles"
        case .fixing: return "wand.and.stars"
        case .ready: return "checkmark"
        case .failed: return "exclamationmark"
        case .cancelled: return "minus"
        }
    }

    private var color: Color {
        switch status {
        case .queued, .reading: return Color(hex: 0xD5D5D8)
        case .fixing: return Color(hex: 0xE7C98A)
        case .ready: return Color(hex: 0x73C993)
        case .failed: return Color(hex: 0xE0737E)
        case .cancelled: return Color(hex: 0x9A9CA3)
        }
    }
}

// MARK: - Tip card

struct EditorTipCard: View {
    let icon: String
    let title: String
    let text: String

    @Environment(\.easyTheme) private var theme
    @State private var hover = false

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Image(systemName: icon)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(theme.accent)
                .frame(width: 28, height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(theme.accent.opacity(0.12))
                )
            Text(title)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.92))
            Text(text)
                .font(.system(size: 11.5))
                .foregroundStyle(Color.white.opacity(0.46))
                .fixedSize(horizontal: false, vertical: true)
                .lineSpacing(1.5)
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: 12)
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(hover ? theme.accent.opacity(0.20) : Color.clear, lineWidth: 0.8)
        )
        .onHover { hover = $0 }
        .animation(.easeOut(duration: 0.10), value: hover)
    }
}
