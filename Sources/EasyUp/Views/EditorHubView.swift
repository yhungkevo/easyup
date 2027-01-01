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

                HStack(spacing: 12) {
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
            .padding(.horizontal, 24)
            .padding(.top, 4)
            .padding(.bottom, 28)
            .frame(maxWidth: 1040)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: importer.jobs.map(\.id))
    }

    // MARK: - Drop zone

    private var dropZone: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(RadialGradient(
                        colors: [theme.accent.opacity(targeted ? 0.5 : 0.28), .clear],
                        center: .center,
                        startRadius: 0,
                        endRadius: 118
                    ))
                    .frame(width: 220, height: 220)
                Circle()
                    .fill(.ultraThinMaterial)
                    .frame(width: 96, height: 96)
                    .overlay(Circle().strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(0.5), Color.white.opacity(0.08)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ), lineWidth: 1
                    ))
                    .shadow(color: .black.opacity(0.3), radius: 18, x: 0, y: 10)
                Image(systemName: targeted ? "arrow.down.doc.fill" : "film.stack")
                    .font(.system(size: 36, weight: .semibold))
                    .foregroundStyle(LinearGradient(
                        colors: [theme.accent, theme.accent2],
                        startPoint: .top,
                        endPoint: .bottom
                    ))
                    .symbolEffect(.bounce, value: targeted)
                    .scaleEffect(targeted ? 1.12 : 1)
            }

            VStack(spacing: 6) {
                Text(targeted ? "Release to open in the Editor" : "Drop a video to edit")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.96))
                Text("Any video file works — even one that was not downloaded with easyup!. When Auto-fix videos is on, easyup! remuxes it to a compatible MP4 before the editor opens.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(.white.opacity(0.55))
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)
                    .frame(maxWidth: 540)
            }

            HStack(spacing: 10) {
                Button {
                    model.chooseVideoToEdit()
                } label: {
                    Label("Choose video…", systemImage: "folder")
                }
                .buttonStyle(PrimaryButtonStyle())

                if !settings.autoRemux {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text("Auto-fix is off")
                            .font(.system(size: 11.5, weight: .semibold))
                    }
                    .foregroundStyle(Color(hex: 0xFFC857))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color(hex: 0xFFC857, opacity: 0.12)))
                    .overlay(Capsule().strokeBorder(Color(hex: 0xFFC857, opacity: 0.28), lineWidth: 1))
                    .help("Turn on Auto-fix videos in Settings to remux dropped videos automatically.")
                }
            }
        }
        .padding(.vertical, 30)
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity)
        .glassCard(cornerRadius: 28)
        .overlay {
            if targeted {
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .strokeBorder(theme.accent, style: StrokeStyle(lineWidth: 2.5, dash: [12, 8]))
                    .shadow(color: theme.glow.opacity(0.6), radius: 16, x: 0, y: 0)
            }
        }
        .scaleEffect(targeted ? 1.008 : 1)
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: targeted)
        .contentShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .onDrop(of: [UTType.fileURL.identifier], isTargeted: $targeted) { providers in
            loadFiles(providers)
            return true
        }
    }

    // MARK: - Imports

    private var importList: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("Imports")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.75))
                Text("\(importer.jobs.count)")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white.opacity(0.6))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.white.opacity(0.08)))
                Spacer()
                if importer.jobs.contains(where: { $0.status.isFinished }) {
                    Button("Clear finished") {
                        withAnimation { importer.clearFinished() }
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }
            }
            .padding(.horizontal, 4)
            .padding(.top, 4)

            LazyVStack(spacing: 10) {
                ForEach(importer.jobs) { job in
                    ImportRow(job: job)
                        .transition(.asymmetric(
                            insertion: .move(edge: .top).combined(with: .opacity),
                            removal: .opacity.combined(with: .scale(scale: 0.97))
                        ))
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
        HStack(alignment: .center, spacing: 13) {
            ZStack {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(LinearGradient(
                        colors: [theme.accent.opacity(0.8), theme.accent2.opacity(0.7)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ))
                Image(systemName: "film.fill")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(.white)
            }
            .frame(width: 44, height: 44)
            .shadow(color: theme.glow.opacity(0.35), radius: 8, x: 0, y: 4)

            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(job.title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.96))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 6)
                    ImportStatusPill(status: job.status)
                }

                Text(detailText)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(detailColor)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .monospacedDigit()

                if case .fixing(let progress) = job.status {
                    ProgressBar(
                        progress: progress,
                        indefinite: progress <= 0.001,
                        colors: [theme.warm, Color(hex: 0xFF9F5A)]
                    )
                } else if case .reading = job.status {
                    ProgressBar(progress: 0, indefinite: true, colors: [theme.accent, theme.accent2])
                }
            }

            trailingActions
        }
        .padding(14)
        .glassCard(cornerRadius: 20)
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Color.white.opacity(hover ? 0.2 : 0), lineWidth: 1)
        )
        .onHover { hover = $0 }
        .animation(.easeOut(duration: 0.16), value: hover)
    }

    @ViewBuilder
    private var trailingActions: some View {
        HStack(spacing: 6) {
            switch job.status {
            case .queued, .reading, .fixing:
                IconButton(systemName: "xmark", help: "Cancel import", size: 28) {
                    withAnimation { importer.cancel(job.id) }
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
                    withAnimation { importer.remove(job.id) }
                }
            case .failed, .cancelled:
                IconButton(systemName: "arrow.clockwise", help: "Try again", size: 28) {
                    withAnimation { importer.retry(job.id) }
                }
                IconButton(systemName: "xmark", help: "Remove from list", size: 28) {
                    withAnimation { importer.remove(job.id) }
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
        case .failed: return Color(hex: 0xFF9AAC)
        case .ready: return Color.white.opacity(0.55)
        default: return Color.white.opacity(0.55)
        }
    }
}

struct ImportStatusPill: View {
    let status: LocalImportStatus

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: 8.5, weight: .bold))
            Text(label).font(.system(size: 10.5, weight: .bold, design: .rounded))
        }
        .foregroundStyle(color)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Capsule().fill(color.opacity(0.14)))
        .overlay(Capsule().strokeBorder(color.opacity(0.28), lineWidth: 1))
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
        case .queued, .reading: return Color(hex: 0xC9D4EA)
        case .fixing: return Color(hex: 0xFFC857)
        case .ready: return Color(hex: 0x4CE39A)
        case .failed: return Color(hex: 0xFF8CA0)
        case .cancelled: return Color(hex: 0x9AA6BD)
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
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(theme.accent)
                .frame(width: 30, height: 30)
                .background(Circle().fill(theme.accent.opacity(0.16)))
                .overlay(Circle().strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
            Text(title)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(.white.opacity(0.94))
            Text(text)
                .font(.system(size: 11.5))
                .foregroundStyle(.white.opacity(0.5))
                .fixedSize(horizontal: false, vertical: true)
                .lineSpacing(1.5)
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: 20)
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Color.white.opacity(hover ? 0.22 : 0), lineWidth: 1)
        )
        .scaleEffect(hover ? 1.015 : 1)
        .shadow(color: hover ? theme.glow.opacity(0.25) : .clear, radius: 16, x: 0, y: 8)
        .onHover { hover = $0 }
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: hover)
    }
}
