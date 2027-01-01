import AVFoundation
import AppKit
import AVKit
import SwiftUI

// MARK: - Editor model

@MainActor
final class EditorModel: ObservableObject {
    let sourceURL: URL
    @Published var info: MediaInfo?
    @Published var edits = VideoEdits()
    @Published var loadError: String?
    @Published var exporting = false
    @Published var exportProgress: Double = 0
    @Published var exportError: String?
    @Published var exportedURL: URL?

    private var loaded = false
    private var exportTask: Task<Void, Never>?
    private var exportProcess: Process?

    init(sourceURL: URL) {
        self.sourceURL = sourceURL
    }

    func loadIfNeeded() async {
        guard !loaded else { return }
        loaded = true
        guard let ffprobe = ToolLocator.locate(.ffprobe) else {
            loadError = "ffprobe is not available. Check Settings → Tools."
            return
        }
        guard let info = await MediaProbe.probe(file: sourceURL, ffprobe: ffprobe), info.width > 0, info.height > 0 else {
            loadError = "This file could not be read as a video."
            return
        }
        self.info = info
        edits.trimStart = 0
        edits.trimEnd = info.duration
    }

    var hasChanges: Bool {
        guard let info else { return false }
        let fullEnd = info.duration
        let trimmed = edits.trimStart > 0.05 || (edits.trimEnd ?? fullEnd) < fullEnd - 0.05
        return trimmed || edits.hasCrop || edits.aspect != .original || edits.watermark.enabled
            || edits.normalizeAudio || abs(edits.audioGainDB) > 0.01 || (edits.hdrToSDR && info.isHDR)
    }

    func resetEdits() {
        guard let info else { return }
        edits = VideoEdits()
        edits.trimStart = 0
        edits.trimEnd = info.duration
        exportError = nil
    }

    func cancelExport() {
        exportProcess?.terminate()
        exportTask?.cancel()
    }

    func export(ffmpegPath: String = "") {
        guard let info, !exporting else { return }
        guard let ffmpeg = ToolLocator.locate(.ffmpeg, customPath: ffmpegPath) else {
            exportError = "ffmpeg is not available. Check Settings → Tools."
            return
        }
        exportError = nil
        exportedURL = nil
        exportProgress = 0
        exporting = true
        let output = VideoEditor.uniqueOutputURL(for: sourceURL)
        let snapshot = edits
        exportTask = Task { [weak self] in
            guard let self else { return }
            let result = await VideoEditor.export(
                source: self.sourceURL,
                output: output,
                info: info,
                edits: snapshot,
                ffmpeg: ffmpeg,
                onProgress: { fraction in
                    Task { @MainActor in self.exportProgress = fraction }
                },
                onSpawn: { process in
                    Task { @MainActor in self.exportProcess = process }
                }
            )
            self.exportTask = nil
            self.exportProcess = nil
            self.exporting = false
            if Task.isCancelled {
                self.exportError = "Export canceled."
                return
            }
            switch result {
            case .success(let url):
                self.exportedURL = url
                self.exportProgress = 1
            case .failure(let error):
                self.exportError = error.message
            }
        }
    }
}

// MARK: - Playback

@MainActor
final class PlaybackController: ObservableObject {
    let player = AVPlayer()
    @Published var currentTime: Double = 0
    @Published var isPlaying = false

    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var trimStart: Double = 0
    private var trimEnd: Double = .infinity
    private var playToEnd = false

    init(sourceURL: URL) {
        let item = AVPlayerItem(url: sourceURL)
        player.replaceCurrentItem(with: item)
        player.actionAtItemEnd = .pause
        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.1, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            Task { @MainActor in self?.tick(time.seconds) }
        }
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.playerReachedEnd() }
        }
    }

    deinit {
        if let timeObserver { player.removeTimeObserver(timeObserver) }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
    }

    func setTrim(start: Double, end: Double) {
        trimStart = max(0, start)
        trimEnd = max(trimStart + 0.1, end)
    }

    func seek(to seconds: Double) {
        let time = CMTime(seconds: max(0, seconds), preferredTimescale: 600)
        player.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero)
        currentTime = max(0, seconds)
    }

    func togglePlay() {
        if isPlaying {
            player.pause()
            isPlaying = false
            return
        }
        if currentTime < trimStart - 0.02 || currentTime >= trimEnd - 0.06 {
            seek(to: trimStart)
        }
        playToEnd = true
        player.play()
        isPlaying = true
    }

    func pause() {
        player.pause()
        isPlaying = false
        playToEnd = false
    }

    func applyGain(_ decibels: Double) {
        player.volume = Float(min(1, max(0, pow(10, decibels / 20))))
    }

    private func tick(_ seconds: Double) {
        guard seconds.isFinite else { return }
        if playToEnd, serverIsPastEnd(seconds) {
            player.pause()
            isPlaying = false
            playToEnd = false
            currentTime = trimEnd
            return
        }
        // Skip tiny steps so SwiftUI does not redraw for no visible change.
        if abs(seconds - currentTime) >= 0.01 {
            currentTime = seconds
        }
    }

    private func serverIsPastEnd(_ seconds: Double) -> Bool {
        trimEnd.isFinite && seconds >= trimEnd - 0.02
    }

    private func playerReachedEnd() {
        playToEnd = false
        isPlaying = false
        if let duration = player.currentItem?.duration.seconds, duration.isFinite {
            currentTime = trimEnd.isFinite ? min(trimEnd, duration) : duration
        }
    }
}

// MARK: - Editor sheet

struct EditorView: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.dismiss) private var dismiss

    let title: String
    @StateObject private var model: EditorModel
    @StateObject private var controller: PlaybackController

    init(sourceURL: URL, title: String) {
        self.title = title
        _model = StateObject(wrappedValue: EditorModel(sourceURL: sourceURL))
        _controller = StateObject(wrappedValue: PlaybackController(sourceURL: sourceURL))
    }

    private var duration: Double {
        let infoDuration = model.info?.duration ?? 0
        return max(infoDuration, 0.1)
    }

    var body: some View {
        ZStack {
            AmbientBackground()
            VStack(spacing: 14) {
                header
                if let error = model.loadError {
                    Spacer()
                    VStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 26))
                            .foregroundStyle(Color(hex: 0xD8B66C))
                        Text(error)
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(.white.opacity(0.85))
                    }
                    Spacer()
                } else {
                    HStack(alignment: .top, spacing: 16) {
                        leftColumn
                        rightColumn
                    }
                }
            }
            .padding(18)
        }
        .frame(width: 960, height: 700)
        .easyTheme(settings.themePalette)
        .preferredColorScheme(.dark)
        .task {
            await model.loadIfNeeded()
            controller.setTrim(start: model.edits.trimStart, end: model.edits.trimEnd ?? duration)
        }
        .onChange(of: model.edits.trimStart) { _, value in
            controller.setTrim(start: value, end: model.edits.trimEnd ?? duration)
            if controller.currentTime < value { controller.seek(to: value) }
        }
        .onChange(of: model.edits.trimEnd) { _, value in
            controller.setTrim(start: model.edits.trimStart, end: value ?? duration)
            if controller.currentTime > (value ?? duration) { controller.seek(to: value ?? duration) }
        }
        .onChange(of: model.edits.audioGainDB) { _, value in
            controller.applyGain(model.edits.normalizeAudio ? 0 : value)
        }
        .onChange(of: model.edits.normalizeAudio) { _, normalize in
            controller.applyGain(normalize ? 0 : model.edits.audioGainDB)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willResignActiveNotification)) { _ in
            // Do not keep decoding video while another app is in front.
            controller.pause()
        }
        .onDisappear {
            controller.pause()
            if model.exporting { model.cancelExport() }
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "scissors")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Luxury.gold)
                .frame(width: 30, height: 30)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Luxury.gold.opacity(0.14)))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color.white.opacity(0.10), lineWidth: 0.8))
            VStack(alignment: .leading, spacing: 1) {
                Text("Edit video")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white.opacity(0.96))
                Text(title)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.5))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            if let info = model.info {
                HStack(spacing: 5) {
                    Text("\(info.width)×\(info.height)")
                    Text("·")
                    Text(info.hdrLabel)
                    if let audio = info.audioCodec {
                        Text("·")
                        Text(audio.uppercased())
                    }
                }
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(.white.opacity(0.55))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color.white.opacity(0.06)))
                .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Color.white.opacity(0.10), lineWidth: 0.8))
            }
            IconButton(systemName: "xmark", help: "Close editor", size: 28) {
                if model.exporting { model.cancelExport() }
                dismiss()
            }
        }
    }

    // MARK: Left column (preview + timeline)

    private var leftColumn: some View {
        VStack(spacing: 12) {
            VideoPreview(controller: controller, model: model)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    Button {
                        controller.togglePlay()
                    } label: {
                        Image(systemName: controller.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Luxury.ink)
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(LinearGradient(
                                colors: [Luxury.gold, Luxury.goldBright],
                                startPoint: .topLeading, endPoint: .bottomTrailing
                            )))
                            .overlay(Circle().strokeBorder(Color.white.opacity(0.24), lineWidth: 0.8))
                    }
                    .buttonStyle(.plain)
                    .disabled(model.info == nil)
                    .help(controller.isPlaying ? "Pause" : "Play the trimmed clip")
                    .accessibilityLabel(controller.isPlaying ? "Pause" : "Play")

                    Text("\(formatClock(controller.currentTime)) / \(formatClock(model.edits.trimEnd ?? duration))")
                        .font(.system(size: 12, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.85))

                    if controller.isPlaying {
                        Text("PREVIEW")
                            .font(.system(size: 9, weight: .bold))
                            .tracking(0.8)
                            .foregroundStyle(Color(hex: 0xE7C98A))
                    }

                    Spacer()

                    Button("Use full video") {
                        model.edits.trimStart = 0
                        model.edits.trimEnd = duration
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    .disabled(model.info == nil || (model.edits.trimStart <= 0.01 && (model.edits.trimEnd ?? duration) >= duration - 0.05))
                    .help("Reset the trim range to the whole video")
                }

                TrimTimeline(
                    duration: duration,
                    currentTime: controller.currentTime,
                    start: $model.edits.trimStart,
                    end: Binding(
                        get: { model.edits.trimEnd ?? duration },
                        set: { model.edits.trimEnd = $0 }
                    ),
                    onScrub: { time in
                        controller.pause()
                        controller.seek(to: time)
                    }
                )
                .disabled(model.info == nil)

                HStack(spacing: 6) {
                    Image(systemName: "info.circle")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.4))
                    Text("Drag the handles to trim. Drag the line to preview. Export creates a new MP4 and keeps the original.")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.42))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
            }
            .padding(14)
            .glassCard(cornerRadius: 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Right column (tools)

    private var rightColumn: some View {
        VStack(spacing: 12) {
            ScrollView(.vertical) {
                VStack(spacing: 12) {
                    aspectSection
                    watermarkSection
                    audioSection
                    if model.info?.isHDR == true {
                        hdrSection
                    }
                }
                .padding(.bottom, 2)
            }
            .scrollIndicators(.hidden)
            exportSection
        }
        .frame(width: 340)
    }

    private var aspectSection: some View {
        EditorCard(title: "Crop & aspect ratio", icon: "crop") {
            VStack(alignment: .leading, spacing: 10) {
                EditorSegmented(
                    options: AspectPreset.allCases.map { SegmentOption(value: $0, label: $0.label) },
                    selection: $model.edits.aspect
                )
                if model.edits.aspect != .original {
                    HStack(spacing: 8) {
                        Text("Fit")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.6))
                        EditorSegmented(
                            options: FitMode.allCases.map { SegmentOption(value: $0, label: $0.label) },
                            selection: $model.edits.fit
                        )
                    }
                }
                VStack(spacing: 7) {
                    EditSliderRow(label: "Left", value: $model.edits.cropLeft, range: 0...0.45)
                    EditSliderRow(label: "Right", value: $model.edits.cropRight, range: 0...0.45)
                    EditSliderRow(label: "Top", value: $model.edits.cropTop, range: 0...0.45)
                    EditSliderRow(label: "Bottom", value: $model.edits.cropBottom, range: 0...0.45)
                }
                HStack {
                    Text(cropSummary)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.45))
                        .monospacedDigit()
                    Spacer()
                    if model.edits.hasCrop {
                        Button("Reset crop") {
                            model.edits.cropLeft = 0
                            model.edits.cropRight = 0
                            model.edits.cropTop = 0
                            model.edits.cropBottom = 0
                        }
                        .buttonStyle(SecondaryButtonStyle())
                    }
                }
            }
        }
    }

    private var watermarkSection: some View {
        EditorCard(title: "Watermark removal", icon: "eye.slash") {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Remove a static logo or text")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                    Spacer()
                    ToggleSwitch(isOn: $model.edits.watermark.enabled, tint: Color(hex: 0xD8B66C), label: "Remove watermark")
                }
                if model.edits.watermark.enabled {
                    EditorSegmented(
                        options: WatermarkCorner.allCases.map { SegmentOption(value: $0, label: cornerLabel($0)) },
                        selection: $model.edits.watermark.corner
                    )
                    EditSliderRow(label: "Width", value: $model.edits.watermark.widthFraction, range: 0.04...0.6, percent: true)
                    EditSliderRow(label: "Height", value: $model.edits.watermark.heightFraction, range: 0.04...0.5, percent: true)
                    EditSliderRow(label: "Margin", value: $model.edits.watermark.marginFraction, range: 0...0.15, percent: true)
                    Text("The box in the preview shows the area that is removed. It works best for a fixed logo that stays in one place. Moving or full-screen watermarks cannot be removed cleanly.")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.42))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var audioSection: some View {
        EditorCard(title: "Audio", icon: "speaker.wave.2.fill") {
            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    Text("Volume")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.6))
                    Spacer()
                    Text(gainLabel)
                        .font(.system(size: 11.5, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.9))
                }
                Slider(value: $model.edits.audioGainDB, in: -20...20, step: 1)
                    .tint(Color(hex: 0xD8B66C))
                    .disabled(model.edits.normalizeAudio)
                    .opacity(model.edits.normalizeAudio ? 0.4 : 1)
                HStack {
                    Text("Normalize loudness")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                    Spacer()
                    ToggleSwitch(isOn: $model.edits.normalizeAudio, tint: Color(hex: 0xD8B66C), label: "Normalize loudness")
                }
                Text("Normalize sets a steady loudness (-14 LUFS) and limits peaks. It works best on speech and vlogs.")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.42))
                    .fixedSize(horizontal: false, vertical: true)
                if model.info?.hasAudio == false {
                    Text("This video has no audio track.")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(Color(hex: 0xD8B66C))
                }
            }
        }
    }

    private var hdrSection: some View {
        EditorCard(title: "HDR", icon: "sun.max.fill") {
            if let info = model.info, info.isHDR {
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Convert \(info.hdrLabel) to SDR")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.85))
                        Text("Uses tone mapping to BT.709. Turn on when HDR looks too dark or washed out in other apps.")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.white.opacity(0.42))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 6)
                    ToggleSwitch(isOn: $model.edits.hdrToSDR, tint: Color(hex: 0xD8B66C), label: "Convert HDR to SDR")
                }
            }
        }
    }

    private var exportSection: some View {
        EditorCard(title: "Export", icon: "square.and.arrow.up") {
            VStack(alignment: .leading, spacing: 10) {
                if model.exporting {
                    HStack {
                        Text("Exporting…")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.9))
                        Spacer()
                        Text("\(Int((model.exportProgress * 100).rounded()))%")
                            .font(.system(size: 12, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(.white.opacity(0.8))
                    }
                    ProgressBar(progress: model.exportProgress, indefinite: false, colors: [Color(hex: 0xD8B66C), Color(hex: 0xF0DCA8)])
                    Button("Cancel export") { model.cancelExport() }
                        .buttonStyle(SecondaryButtonStyle())
                } else {
                    if let exported = model.exportedURL {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 6) {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(Color(hex: 0x73C993))
                                Text("Saved \(exported.lastPathComponent)")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.92))
                                    .lineLimit(2)
                                    .truncationMode(.middle)
                            }
                            HStack(spacing: 8) {
                                Button("Reveal in Finder") {
                                    NSWorkspace.shared.activateFileViewerSelecting([exported])
                                }
                                .buttonStyle(SecondaryButtonStyle())
                                Button("Close") { dismiss() }
                                    .buttonStyle(SecondaryButtonStyle())
                            }
                        }
                    }
                    if let error = model.exportError {
                        Text(error)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Color(hex: 0xE7919C))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    HStack(spacing: 8) {
                        Button {
                            model.export(ffmpegPath: settings.ffmpegPath)
                        } label: {
                            Label(model.exportedURL == nil ? "Export MP4" : "Export another copy", systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(model.info == nil)
                        Spacer()
                        Button("Reset all") { model.resetEdits() }
                            .buttonStyle(SecondaryButtonStyle())
                            .disabled(model.info == nil || (!model.hasChanges && model.exportedURL == nil))
                    }
                }
                Text(exportSummary)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.42))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var exportSummary: String {
        guard let info = model.info else { return "Export is available after the video is read." }
        let g = VideoGeometry.compute(info: info, edits: model.edits)
        var parts: [String] = ["H.264 + AAC", "\(g.targetWidth)×\(g.targetHeight)"]
        let start = model.edits.trimStart
        let end = min(model.edits.trimEnd ?? info.duration, info.duration)
        parts.append(formatClock(max(0.1, end - start)))
        parts.append(info.isHDR && model.edits.hdrToSDR ? "SDR" : (info.isHDR ? "HDR" : "SDR"))
        return "New MP4 beside the original: “\(model.sourceURL.deletingPathExtension().lastPathComponent) (edited).mp4” · " + parts.joined(separator: " · ")
    }

    private var cropSummary: String {
        guard let info = model.info else { return "" }
        let g = VideoGeometry.compute(info: info, edits: model.edits)
        return "Crop \(g.cropWidth)×\(g.cropHeight) · Output \(g.targetWidth)×\(g.targetHeight)"
    }

    private var gainLabel: String {
        if model.edits.normalizeAudio { return "Normalized" }
        let value = Int(model.edits.audioGainDB.rounded())
        if value == 0 { return "0 dB" }
        return value > 0 ? "+\(value) dB" : "\(value) dB"
    }

    private func cornerLabel(_ corner: WatermarkCorner) -> String {
        switch corner {
        case .topLeft: return "Top left"
        case .topRight: return "Top right"
        case .bottomLeft: return "Bottom left"
        case .bottomRight: return "Bottom right"
        }
    }
}

// MARK: - Preview + overlay

struct VideoPreview: View {
    @ObservedObject var controller: PlaybackController
    @ObservedObject var model: EditorModel

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.black)
            PlayerSurface(player: controller.player)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            if let info = model.info {
                EditOverlay(info: info, edits: model.edits)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .allowsHitTesting(false)
                if !controller.isPlaying {
                    Image(systemName: "play.circle.fill")
                        .font(.system(size: 44, weight: .regular))
                        .foregroundStyle(.white.opacity(0.82))
                        .shadow(color: .black.opacity(0.4), radius: 8, x: 0, y: 3)
                        .allowsHitTesting(false)
                }
            } else {
                VStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Reading video…")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.55))
                }
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.8)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            if model.info != nil { controller.togglePlay() }
        }
    }
}

struct PlayerSurface: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.player = player
        view.controlsStyle = .none
        view.videoGravity = .resizeAspect
        view.showsFullScreenToggleButton = false
        view.showsFrameSteppingButtons = false
        return view
    }

    func updateNSView(_ nsView: AVPlayerView, context: Context) {
        if nsView.player !== player {
            nsView.player = player
        }
    }
}

/// Draws the crop shade, aspect guide and watermark box over the video.
struct EditOverlay: View {
    let info: MediaInfo
    let edits: VideoEdits

    var body: some View {
        GeometryReader { geo in
            let vr = fittedRect(
                in: CGSize(width: geo.size.width, height: geo.size.height),
                aspect: Double(info.width) / Double(max(1, info.height))
            )
            let g = VideoGeometry.compute(info: info, edits: edits)
            Canvas { context, _ in
                guard vr.width > 1, vr.height > 1 else { return }
                let srcW = Double(g.srcWidth)
                let srcH = Double(g.srcHeight)

                let cropRect = CGRect(
                    x: vr.minX + CGFloat(Double(g.cropX) / srcW) * vr.width,
                    y: vr.minY + CGFloat(Double(g.cropY) / srcH) * vr.height,
                    width: CGFloat(Double(g.cropWidth) / srcW) * vr.width,
                    height: CGFloat(Double(g.cropHeight) / srcH) * vr.height
                )

                if g.hasCrop {
                    var shade = Path(vr)
                    shade.addRect(cropRect)
                    context.fill(shade, with: .color(.black.opacity(0.38)), style: FillStyle(eoFill: true))
                    context.stroke(Path(cropRect), with: .color(.white.opacity(0.7)), lineWidth: 1.2)
                }

                if let ratio = edits.aspect.ratio {
                    let target = fittedRect(in: cropRect.size, aspect: ratio)
                    let targetRect = CGRect(
                        x: cropRect.minX + target.minX,
                        y: cropRect.minY + target.minY,
                        width: target.width,
                        height: target.height
                    )
                    if edits.fit == .crop {
                        var cut = Path(cropRect)
                        cut.addRect(targetRect)
                        context.fill(cut, with: .color(.black.opacity(0.42)), style: FillStyle(eoFill: true))
                        context.stroke(Path(targetRect), with: .color(Color(hex: 0xD8B66C)), style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                    } else {
                        context.stroke(Path(targetRect), with: .color(Color(hex: 0xD8B66C)), style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                        if edits.fit == .blackPad {
                            context.fill(Path(targetRect), with: .color(.black.opacity(0.45)))
                        }
                    }
                }

                if let wm = g.watermark {
                    let rect = CGRect(
                        x: vr.minX + CGFloat(Double(wm.x) / srcW) * vr.width,
                        y: vr.minY + CGFloat(Double(wm.y) / srcH) * vr.height,
                        width: CGFloat(Double(wm.width) / srcW) * vr.width,
                        height: CGFloat(Double(wm.height) / srcH) * vr.height
                    )
                    let path = Path(roundedRect: rect, cornerRadius: 3)
                    context.fill(path, with: .color(Color(hex: 0xD8B66C, opacity: 0.22)))
                    context.stroke(path, with: .color(Color(hex: 0xD8B66C)), style: StrokeStyle(lineWidth: 1.4, dash: [4, 3]))
                    context.draw(
                        Text("Watermark").font(.system(size: 8.5, weight: .bold)).foregroundColor(.white),
                        at: CGPoint(x: rect.midX, y: rect.midY)
                    )
                }
            }
        }
    }

    private func fittedRect(in container: CGSize, aspect: Double) -> CGRect {
        guard aspect > 0, container.width > 0, container.height > 0 else { return .zero }
        let containerAspect = container.width / container.height
        if containerAspect > aspect {
            let h = container.height
            let w = h * aspect
            return CGRect(x: (container.width - w) / 2, y: 0, width: w, height: h)
        }
        let w = container.width
        let h = w / aspect
        return CGRect(x: 0, y: (container.height - h) / 2, width: w, height: h)
    }
}

// MARK: - Trim timeline

struct TrimTimeline: View {
    let duration: Double
    let currentTime: Double
    @Binding var start: Double
    @Binding var end: Double
    let onScrub: (Double) -> Void

    private enum DragTarget { case start, end, playhead }
    @State private var dragTarget: DragTarget?

    var body: some View {
        VStack(spacing: 6) {
            GeometryReader { geo in
                let w = max(1, geo.size.width)
                let h = geo.size.height
                let s = x(for: min(max(start, 0), end), width: w)
                let e = x(for: min(max(end, start), duration), width: w)
                let p = x(for: min(max(currentTime, 0), duration), width: w)
                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(LinearGradient(
                            colors: [Color(hex: 0x18181B), Color(hex: 0x24221F), Color(hex: 0x141416)],
                            startPoint: .leading, endPoint: .trailing
                        ))
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)

                    Rectangle().fill(Color.black.opacity(0.55)).frame(width: s, height: h)
                    Rectangle().fill(Color.black.opacity(0.55)).frame(width: max(0, w - e), height: h).offset(x: e)

                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(Color(hex: 0xD8B66C), lineWidth: 1.6)
                        .frame(width: max(1, e - s), height: h)
                        .offset(x: s)
                    Rectangle()
                        .fill(Color(hex: 0xD8B66C, opacity: 0.12))
                        .frame(width: max(0, e - s), height: h)
                        .offset(x: s)

                    handle(height: h).offset(x: s - 5)
                    handle(height: h).offset(x: e - 5)

                    Rectangle()
                        .fill(.white)
                        .frame(width: 2, height: h + 6)
                        .offset(x: min(max(p - 1, 0), w - 2), y: -3)
                        .shadow(color: .white.opacity(0.6), radius: 3)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let rawX = min(max(value.location.x, 0), w)
                            if dragTarget == nil {
                                let ds = abs(rawX - s)
                                let de = abs(rawX - e)
                                if ds <= 14 && ds <= de {
                                    dragTarget = .start
                                } else if de <= 14 {
                                    dragTarget = .end
                                } else {
                                    dragTarget = .playhead
                                }
                            }
                            let t = Double(rawX / w) * duration
                            let minGap = min(0.2, duration)
                            switch dragTarget {
                            case .start:
                                start = min(max(0, t), max(0, end - minGap))
                            case .end:
                                end = max(min(duration, t), min(duration, start + minGap))
                            case .playhead, .none:
                                onScrub(min(max(t, 0), duration))
                            }
                        }
                        .onEnded { _ in dragTarget = nil }
                )
                .accessibilityElement()
                .accessibilityLabel("Trim range")
                .accessibilityValue("Start \(formatClock(start)), end \(formatClock(end))")
            }
            .frame(height: 46)

            HStack(spacing: 0) {
                Text("Start \(formatClock(start))")
                Spacer()
                Text("Length \(formatClock(max(0, end - start)))")
                    .foregroundStyle(Color(hex: 0xF1DFB2))
                Spacer()
                Text("End \(formatClock(end))")
            }
            .font(.system(size: 10.5, weight: .semibold))
            .monospacedDigit()
            .foregroundStyle(.white.opacity(0.6))
        }
    }

    private func x(for time: Double, width: CGFloat) -> CGFloat {
        guard duration > 0 else { return 0 }
        return CGFloat(min(max(time / duration, 0), 1)) * width
    }

    private func handle(height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 4, style: .continuous)
            .fill(.white)
            .frame(width: 10, height: height + 6)
            .overlay(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .strokeBorder(Color(hex: 0xC9A45C), lineWidth: 1.5)
            )
            .shadow(color: .black.opacity(0.4), radius: 4, x: 0, y: 2)
            .offset(y: -3)
    }
}

// MARK: - Editor parts

struct EditorCard<Content: View>: View {
    let title: String
    let icon: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(Color(hex: 0xD8B66C))
                Text(title.uppercased())
                    .font(.system(size: 10.5, weight: .semibold))
                    .tracking(0.9)
                    .foregroundStyle(.white.opacity(0.48))
            }
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: 12)
    }
}

struct EditorSegmented<Value: Hashable>: View {
    let options: [SegmentOption<Value>]
    @Binding var selection: Value

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options) { option in
                let selected = selection == option.value
                Button {
                    selection = option.value
                } label: {
                    Text(option.label)
                        .font(.system(size: 11, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .foregroundStyle(selected ? Color.white.opacity(0.95) : Color.white.opacity(0.55))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 5)
                        .frame(maxWidth: .infinity)
                        .background {
                            if selected {
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(Luxury.gold.opacity(0.18))
                                    .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Luxury.gold.opacity(0.40), lineWidth: 0.8))
                            }
                        }
                        .contentShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.white.opacity(0.05)))
        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color.white.opacity(0.09), lineWidth: 0.8))
        .animation(.easeOut(duration: 0.10), value: selection)
    }
}

struct EditSliderRow: View {
    let label: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var percent: Bool = false

    var body: some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.62))
                .frame(width: 46, alignment: .leading)
            Slider(value: $value, in: range)
                .tint(Color(hex: 0xD8B66C))
            Text(valueLabel)
                .font(.system(size: 10.5, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.82))
                .frame(width: 38, alignment: .trailing)
        }
    }

    private var valueLabel: String {
        if percent {
            return "\(Int((value * 100).rounded()))%"
        }
        return "\(Int((value * 100).rounded()))%"
    }
}

func formatClock(_ seconds: Double) -> String {
    guard seconds.isFinite, seconds >= 0 else { return "0:00" }
    let total = Int(seconds.rounded(.down))
    let m = total / 60
    let s = total % 60
    return String(format: "%d:%02d", m, s)
}
