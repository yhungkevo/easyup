import AppKit
import Combine
import Foundation

enum DownloadOrigin {
    case manual
    case clipboard
}

/// Runs yt-dlp processes and turns their output into queue state.
/// Arguments are passed as an array to Process. No shell is involved.
@MainActor
final class DownloadManager: ObservableObject {
    @Published private(set) var items: [DownloadItem] = []

    private let settings: AppSettings
    private var processes: [UUID: Process] = [:]
    private var lastPublish: [UUID: Date] = [:]
    private var maxProgress: [UUID: Double] = [:]
    private var lastFile: [UUID: String] = [:]
    private var lastError: [UUID: String] = [:]
    private var cancelled: Set<UUID> = []
    private var fixProcesses: [UUID: Process] = [:]
    private var fixProgress: [UUID: Double] = [:]
    private var lastFixPublish: [UUID: Date] = [:]
    private var optimizing: Set<UUID> = []
    private var bag = Set<AnyCancellable>()
    private var isPumping = false
    private var needsPump = false

    init(settings: AppSettings) {
        self.settings = settings
        // Start waiting items when the user raises the limit.
        // @Published sends before the new value is stored, so pump on the next turn.
        settings.$maxConcurrent
            .dropFirst()
            .sink { [weak self] _ in
                Task { @MainActor in self?.pump() }
            }
            .store(in: &bag)
    }

    // MARK: - Public API

    /// Adds a link to the queue. Returns false when the link is a duplicate.
    @discardableResult
    func enqueue(url: URL, origin: DownloadOrigin = .manual) -> Bool {
        let key = url.absoluteString
        let duplicate = items.contains { item in
            item.url.absoluteString == key && (origin == .clipboard || !item.status.isFinished)
        }
        if duplicate { return false }
        items.insert(DownloadItem(url: url), at: 0)
        pump()
        return true
    }

    func cancel(_ id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        switch items[index].status {
        case .queued:
            items[index].status = .cancelled
            items[index].finishedAt = Date()
        case .preparing, .downloading, .processing, .optimizing:
            cancelled.insert(id)
            processes[id]?.terminate()
            fixProcesses[id]?.terminate()
        default:
            break
        }
    }

    func retry(_ id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        switch items[index].status {
        case .failed, .cancelled:
            resetState(id)
            items[index].status = .queued
            items[index].errorMessage = nil
            items[index].progress = 0
            items[index].speed = nil
            items[index].eta = nil
            items[index].downloadedBytes = nil
            items[index].totalBytes = nil
            items[index].filePath = nil
            items[index].finishedAt = nil
            items[index].note = nil
            pump()
        default:
            break
        }
    }

    func remove(_ id: UUID) {
        if let item = items.first(where: { $0.id == id }), item.status.isActive {
            cancel(id)
        }
        items.removeAll { $0.id == id }
    }

    func clearFinished() {
        items.removeAll { $0.status.isFinished }
    }

    func reveal(_ id: UUID) {
        guard let item = items.first(where: { $0.id == id }),
              let path = item.filePath,
              FileManager.default.fileExists(atPath: path) else { return }
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }

    // MARK: - Queue

    private func pump() {
        // A failed start can call pump again. Queue it instead of recursing.
        if isPumping {
            needsPump = true
            return
        }
        isPumping = true
        defer { isPumping = false }
        let limit = max(1, min(settings.maxConcurrent, 4))
        repeat {
            needsPump = false
            while processes.count + optimizing.count < limit {
                let next = items
                    .filter { $0.status == .queued }
                    .min { $0.addedAt < $1.addedAt }
                guard let next else { break }
                start(next.id)
            }
        } while needsPump
    }

    private func start(_ id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }

        guard let ytDlp = ToolLocator.locate(.ytDlp, customPath: settings.ytDlpPath) else {
            fail(id, "yt-dlp was not found. Open Settings and check its path.")
            pump()
            return
        }
        guard let ffmpeg = ToolLocator.locate(.ffmpeg, customPath: settings.ffmpegPath) else {
            fail(id, "ffmpeg was not found. Install it with “brew install ffmpeg” or set its path in Settings.")
            pump()
            return
        }

        let directory = settings.downloadDirectoryURL
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            fail(id, "Cannot use the download folder: \(error.localizedDescription)")
            pump()
            return
        }

        let process = Process()
        process.executableURL = ytDlp
        process.arguments = buildArguments(url: items[index].url, directory: directory, ffmpeg: ffmpeg)
        process.environment = ToolLocator.environment(ffmpeg: ffmpeg)
        process.qualityOfService = .utility
        process.standardInput = FileHandle.nullDevice

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe

        resetState(id)
        items[index].status = .preparing
        items[index].errorMessage = nil
        items[index].note = nil
        let exited = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in exited.signal() }

        do {
            try process.run()
        } catch {
            fail(id, "Could not start yt-dlp: \(error.localizedDescription)")
            pump()
            return
        }
        // Close our copy of the write end so the reader sees EOF when yt-dlp exits.
        try? pipe.fileHandleForWriting.close()
        processes[id] = process

        let reader = pipe.fileHandleForReading
        Task.detached(priority: .utility) { [weak self] in
            guard let self else { return }
            var tail = Data()
            while true {
                let chunk: Data
                do {
                    chunk = try reader.read(upToCount: 8192) ?? Data()
                } catch {
                    break
                }
                if chunk.isEmpty { break }
                tail.append(chunk)
                while let newline = tail.firstIndex(of: 0x0A) {
                    let lineData = tail.subdata(in: tail.startIndex..<newline)
                    tail.removeSubrange(tail.startIndex...newline)
                    let line = String(decoding: lineData, as: UTF8.self)
                    await self.consume(line: line, for: id)
                }
            }
            if !tail.isEmpty {
                let line = String(decoding: tail, as: UTF8.self)
                await self.consume(line: line, for: id)
            }
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                DispatchQueue.global(qos: .utility).async {
                    exited.wait()
                    continuation.resume()
                }
            }
            let status = process.terminationStatus
            await self.processEnded(id, status: status)
        }
    }

    private func buildArguments(url: URL, directory: URL, ffmpeg: URL) -> [String] {
        var args: [String] = []
        args += ["--newline", "--no-color", "--progress", "--no-simulate"]
        args += ["--progress-template",
                 "download:@@PROG@@%(progress.downloaded_bytes)s|%(progress.total_bytes)s|%(progress.total_bytes_estimate)s|%(progress.speed)s|%(progress.eta)s"]
        args += ["--print", "before_dl:@@META@@%(title)s\u{1F}%(uploader)s"]
        args += ["--print", "after_move:@@FILE@@%(filepath)s"]
        args += ["--paths", directory.path]
        args += ["-o", settings.safeFilenameTemplate]
        args += ["--ffmpeg-location", ffmpeg.path]
        args += ["-f", formatSelector]
        args += ["-S", "res,ext:mp4:m4a"]
        args += ["--merge-output-format", "mp4"]
        args += ["--remux-video", "mp4"]
        if settings.embedMetadata { args += ["--embed-metadata"] }
        if settings.embedThumbnail { args += ["--embed-thumbnail", "--convert-thumbnails", "jpg"] }
        if settings.saveInfoJSON { args += ["--write-info-json"] }
        args += [settings.allowPlaylists ? "--yes-playlist" : "--no-playlist"]

        switch settings.cookieSource {
        case .none:
            break
        case .file:
            let path = (settings.cookiesFile as NSString).expandingTildeInPath
            if !path.isEmpty, FileManager.default.isReadableFile(atPath: path) {
                args += ["--cookies", path]
            }
        default:
            args += ["--cookies-from-browser", settings.cookieSource.rawValue]
        }

        args += ["--socket-timeout", "20"]
        args += ["--", url.absoluteString]
        return args
    }

    private var formatSelector: String {
        switch settings.quality {
        case .best: return "bv*+ba/b"
        case .p1080: return "bv*[height<=1080]+ba/b[height<=1080]/bv*+ba/b"
        case .p720: return "bv*[height<=720]+ba/b[height<=720]/bv*+ba/b"
        }
    }

    // MARK: - Output parsing

    private func consume(line raw: String, for id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        let line = raw.trimmingCharacters(in: .newlines)
        if line.isEmpty { return }

        if line.hasPrefix("@@META@@") {
            let parts = String(line.dropFirst("@@META@@".count)).components(separatedBy: "\u{1F}")
            if let title = cleanField(parts.first), !title.isEmpty {
                items[index].title = title
            }
            items[index].uploader = parts.count > 1 ? cleanField(parts[1]) : nil
            return
        }

        if line.hasPrefix("@@FILE@@") {
            let path = String(line.dropFirst("@@FILE@@".count)).trimmingCharacters(in: .whitespaces)
            if !path.isEmpty {
                items[index].filePath = path
                lastFile[id] = path
            }
            return
        }

        if line.hasPrefix("@@PROG@@") {
            let parts = String(line.dropFirst("@@PROG@@".count)).components(separatedBy: "|")
            let downloaded = parseBytes(parts.first)
            let total = parseBytes(parts.count > 1 ? parts[1] : nil) ?? parseBytes(parts.count > 2 ? parts[2] : nil)
            let speed = parseNumber(parts.count > 3 ? parts[3] : nil)
            let eta = parseNumber(parts.count > 4 ? parts[4] : nil).map { max(0, Int($0)) }

            var fraction = maxProgress[id] ?? 0
            if let d = downloaded, let t = total, t > 0 {
                fraction = max(fraction, min(1.0, Double(d) / Double(t)))
            }

            let wasStarting = items[index].status == .preparing || items[index].status == .processing
            if wasStarting { items[index].status = .downloading }

            let now = Date()
            let due = wasStarting || fraction >= 1.0 || now.timeIntervalSince(lastPublish[id] ?? .distantPast) >= 0.2
            if due {
                lastPublish[id] = now
                maxProgress[id] = fraction
                items[index].progress = fraction
                items[index].downloadedBytes = downloaded
                items[index].totalBytes = total
                items[index].speed = speed
                items[index].eta = eta
            }
            return
        }

        if line.hasPrefix("ERROR:") {
            lastError[id] = String(line.dropFirst("ERROR:".count)).trimmingCharacters(in: .whitespaces)
            return
        }

        let postProcessing = ["[Merger]", "[VideoRemuxer]", "[EmbedThumbnail]", "[Metadata]", "[FixupM3u8]", "[FixupM4a]"]
        if postProcessing.contains(where: { line.contains($0) }) {
            if items[index].status == .downloading || items[index].status == .preparing {
                items[index].status = .processing
                items[index].speed = nil
                items[index].eta = nil
            }
        }
    }

    private func processEnded(_ id: UUID, status: Int32) {
        processes[id] = nil
        let wasCancelled = cancelled.remove(id) != nil

        if let index = items.firstIndex(where: { $0.id == id }) {
            if wasCancelled {
                items[index].status = .cancelled
                items[index].finishedAt = Date()
                items[index].speed = nil
                items[index].eta = nil
            } else if status == 0 {
                if items[index].filePath == nil { items[index].filePath = lastFile[id] }
                items[index].speed = nil
                items[index].eta = nil
                let path = items[index].filePath
                resetState(id)
                if let path, FileManager.default.fileExists(atPath: path) {
                    beginOptimize(id, source: URL(fileURLWithPath: path))
                } else {
                    items[index].status = .completed
                    items[index].progress = 1
                    items[index].finishedAt = Date()
                    announceCompletion()
                    pump()
                }
                return
            } else {
                let message = lastError[id].flatMap { $0.isEmpty ? nil : $0 }
                    ?? "yt-dlp stopped with code \(status)."
                items[index].status = .failed(message)
                items[index].errorMessage = message
                items[index].speed = nil
                items[index].eta = nil
                items[index].finishedAt = Date()
                cancelled.remove(id)
            }
        }

        resetState(id)
        pump()
    }

    // MARK: - Auto remux

    /// Probes a finished download and makes it a compatible MP4 when needed.
    private func beginOptimize(_ id: UUID, source: URL) {
        guard items.contains(where: { $0.id == id }) else { return }
        guard settings.autoRemux else {
            complete(id, source: source, note: nil)
            return
        }

        guard let ffprobe = ToolLocator.locate(.ffprobe),
              let ffmpeg = ToolLocator.locate(.ffmpeg, customPath: settings.ffmpegPath) else {
            complete(id, source: source, note: "Auto-fix skipped: ffmpeg or ffprobe was not found.")
            return
        }

        if let index = items.firstIndex(where: { $0.id == id }) {
            items[index].status = .optimizing
            items[index].progress = 0
            items[index].speed = nil
            items[index].eta = nil
            items[index].note = nil
        }
        optimizing.insert(id)
        fixProgress[id] = 0

        Task.detached(priority: .utility) { [weak self] in
            guard let self else { return }
            guard let info = await MediaProbe.probe(file: source, ffprobe: ffprobe) else {
                await self.complete(id, source: source, note: "Auto-fix skipped: the video could not be read.")
                return
            }
            let action = MediaFixer.plan(for: info)
            switch action {
            case .none:
                await self.complete(id, source: source, note: nil)
            case .skip(let message):
                await self.complete(id, source: source, note: message)
            case .remuxCopy, .transcode(_):
                let cancelledBeforeFix = await self.cancelled.contains(id)
                if cancelledBeforeFix {
                    await self.complete(id, source: source, note: nil)
                    return
                }
                let result = await MediaFixer.fix(
                    source: source,
                    info: info,
                    action: action,
                    ffmpeg: ffmpeg,
                    onProgress: { fraction in
                        Task { @MainActor in self.publishFixProgress(id, fraction) }
                    },
                    onSpawn: { process in
                        Task { @MainActor in
                            guard self.optimizing.contains(id) else { return }
                            // Cancel was pressed before the process was tracked.
                            if self.cancelled.contains(id) {
                                process.terminate()
                            } else {
                                self.fixProcesses[id] = process
                            }
                        }
                    }
                )
                switch result {
                case .success(let url):
                    let note: String
                    if action == .remuxCopy {
                        note = "Remuxed to a compatible MP4."
                    } else if info.isHDR {
                        note = "Converted HDR to SDR in a compatible MP4."
                    } else {
                        note = "Converted to a compatible MP4."
                    }
                    await self.complete(id, source: url, note: note)
                case .failure(let error):
                    await self.complete(id, source: source, note: "Auto-fix failed. The original file is kept. \(error.message)")
                }
            }
        }
    }

    private func publishFixProgress(_ id: UUID, _ fraction: Double) {
        guard optimizing.contains(id), let index = items.firstIndex(where: { $0.id == id }) else { return }
        let now = Date()
        let due = fraction >= 1 || now.timeIntervalSince(lastFixPublish[id] ?? .distantPast) >= 0.2
        guard due else { return }
        lastFixPublish[id] = now
        fixProgress[id] = fraction
        items[index].progress = max(0, min(1, fraction))
    }

    /// Ends the auto-fix step, or marks a download complete when no fix is needed.
    private func complete(_ id: UUID, source: URL, note: String?) {
        optimizing.remove(id)
        fixProcesses[id] = nil
        fixProgress[id] = nil
        lastFixPublish[id] = nil
        let wasCancelled = cancelled.remove(id) != nil
        guard let index = items.firstIndex(where: { $0.id == id }) else { pump(); return }

        if wasCancelled {
            items[index].status = .cancelled
            items[index].speed = nil
            items[index].eta = nil
            items[index].finishedAt = Date()
            pump()
            return
        }

        items[index].filePath = source.path
        items[index].note = note
        items[index].status = .completed
        items[index].progress = 1
        items[index].speed = nil
        items[index].eta = nil
        items[index].finishedAt = Date()
        announceCompletion()
        pump()
    }

    private func fail(_ id: UUID, _ message: String) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].status = .failed(message)
        items[index].errorMessage = message
        items[index].speed = nil
        items[index].eta = nil
        items[index].finishedAt = Date()
    }

    private func resetState(_ id: UUID) {
        lastPublish[id] = nil
        maxProgress[id] = nil
        lastFile[id] = nil
        lastError[id] = nil
    }

    private func announceCompletion() {
        if settings.playSoundOnComplete {
            NSSound(named: NSSound.Name("Glass"))?.play()
        }
        NSApp?.requestUserAttention(.informationalRequest)
    }

    // MARK: - Parsing helpers

    private func cleanField(_ value: String?) -> String? {
        guard let value else { return nil }
        let t = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty || t == "NA" || t == "None" || t == "N/A" { return nil }
        return t
    }

    private func parseNumber(_ value: String?) -> Double? {
        guard let value else { return nil }
        let t = value.trimmingCharacters(in: .whitespaces)
        if t.isEmpty || t == "NA" || t == "None" || t == "N/A" { return nil }
        return Double(t)
    }

    private func parseBytes(_ value: String?) -> Int64? {
        parseNumber(value).map { Int64($0) }
    }
}
