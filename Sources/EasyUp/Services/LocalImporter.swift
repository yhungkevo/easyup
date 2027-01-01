import Combine
import Foundation
import UniformTypeIdentifiers

/// A video the user opened in the editor.
struct EditorTarget: Identifiable, Equatable {
    let id: UUID
    let url: URL
    let title: String

    init(url: URL, title: String) {
        self.id = UUID()
        self.url = url
        self.title = title
    }
}

enum LocalImportStatus: Equatable {
    case queued
    case reading
    case fixing(Double)
    case ready(note: String?)
    case failed(String)
    case cancelled

    var isActive: Bool {
        switch self {
        case .queued, .reading, .fixing: return true
        case .ready, .failed, .cancelled: return false
        }
    }

    var isFinished: Bool { !isActive }
}

/// One video file that was dropped on the app or chosen in the editor.
struct LocalImportJob: Identifiable, Equatable {
    let id: UUID
    let sourceURL: URL
    let title: String
    var status: LocalImportStatus = .queued
    var outputURL: URL?
    let addedAt: Date

    init(sourceURL: URL) {
        self.id = UUID()
        self.sourceURL = sourceURL
        self.title = sourceURL.deletingPathExtension().lastPathComponent
        self.addedAt = Date()
    }
}

/// Takes local video files, reads them, auto-fixes them to a compatible MP4
/// and opens the editor when they are ready.
@MainActor
final class LocalImporter: ObservableObject {
    @Published private(set) var jobs: [LocalImportJob] = []
    /// Set when a video is ready to edit. The main window shows the editor.
    @Published var editing: EditorTarget?

    private let settings: AppSettings
    private var running = false
    private var processes: [UUID: Process] = [:]
    private var cancelled = Set<UUID>()

    init(settings: AppSettings) {
        self.settings = settings
    }

    static func isVideoFile(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        let known: Set<String> = [
            "mp4", "m4v", "mov", "mkv", "webm", "avi", "flv", "ts", "mts",
            "m2ts", "3gp", "wmv", "mpg", "mpeg", "ogv"
        ]
        if known.contains(ext) { return true }
        let type = (try? url.resourceValues(forKeys: [.contentTypeKey]))?.contentType
        return type?.conforms(to: .movie) ?? false
    }

    /// Adds files to the import list. Returns the number of new jobs.
    @discardableResult
    func importFiles(_ urls: [URL]) -> Int {
        var added = 0
        for raw in urls {
            let url = raw.standardizedFileURL
            guard FileManager.default.fileExists(atPath: url.path) else { continue }
            guard Self.isVideoFile(url) else { continue }
            if let existing = jobs.first(where: { $0.sourceURL.path == url.path && $0.status.isActive }) {
                _ = existing
                continue
            }
            if let existing = jobs.first(where: { $0.sourceURL.path == url.path }),
               case .ready = existing.status, let output = existing.outputURL {
                if editing == nil {
                    editing = EditorTarget(url: output, title: existing.title)
                }
                continue
            }
            jobs.insert(LocalImportJob(sourceURL: url), at: 0)
            added += 1
        }
        if added > 0 { pump() }
        return added
    }

    func open(_ jobID: UUID) {
        guard let job = jobs.first(where: { $0.id == jobID }),
              case .ready = job.status,
              let output = job.outputURL else { return }
        editing = EditorTarget(url: output, title: job.title)
    }

    func openFile(at url: URL) {
        editing = EditorTarget(url: url, title: url.deletingPathExtension().lastPathComponent)
    }

    func cancel(_ id: UUID) {
        guard let index = jobs.firstIndex(where: { $0.id == id }) else { return }
        switch jobs[index].status {
        case .queued:
            jobs[index].status = .cancelled
        case .reading, .fixing:
            cancelled.insert(id)
            processes[id]?.terminate()
        default:
            break
        }
    }

    func retry(_ id: UUID) {
        guard let index = jobs.firstIndex(where: { $0.id == id }) else { return }
        switch jobs[index].status {
        case .failed, .cancelled:
            cancelled.remove(id)
            processes[id] = nil
            jobs[index].outputURL = nil
            jobs[index].status = .queued
            pump()
        default:
            break
        }
    }

    func remove(_ id: UUID) {
        if let job = jobs.first(where: { $0.id == id }), job.status.isActive {
            cancel(id)
        }
        jobs.removeAll { $0.id == id }
    }

    func clearFinished() {
        jobs.removeAll { $0.status.isFinished }
    }

    // MARK: - Queue

    private func pump() {
        guard !running else { return }
        guard let next = jobs.filter({ $0.status == .queued }).min(by: { $0.addedAt < $1.addedAt }) else { return }
        running = true
        Task { [weak self] in
            await self?.process(next.id)
            guard let self else { return }
            self.running = false
            self.pump()
        }
    }

    private func process(_ id: UUID) async {
        guard let index = jobs.firstIndex(where: { $0.id == id }) else { return }
        let source = jobs[index].sourceURL

        guard let ffprobe = ToolLocator.locate(.ffprobe) else {
            fail(id, "ffprobe was not found. Open Settings and check Tools.")
            return
        }
        jobs[index].status = .reading

        guard let info = await MediaProbe.probe(file: source, ffprobe: ffprobe) else {
            fail(id, "This file could not be read as a video.")
            return
        }
        if cancelled.remove(id) != nil {
            finishCancelled(id)
            return
        }

        guard settings.autoRemux else {
            complete(id, url: source, note: nil)
            return
        }

        let action = MediaFixer.plan(for: info)
        switch action {
        case .none:
            complete(id, url: source, note: "Already a compatible MP4.")
        case .skip(let message):
            complete(id, url: source, note: message)
        case .remuxCopy, .transcode(_):
            guard let ffmpeg = ToolLocator.locate(.ffmpeg, customPath: settings.ffmpegPath) else {
                complete(id, url: source, note: nil)
                return
            }
            if let idx = jobs.firstIndex(where: { $0.id == id }) {
                jobs[idx].status = .fixing(0)
            }
            let result = await MediaFixer.fix(
                source: source,
                info: info,
                action: action,
                ffmpeg: ffmpeg,
                onProgress: { [weak self] fraction in
                    Task { @MainActor [weak self] in self?.publish(id, fraction) }
                },
                onSpawn: { [weak self] process in
                    Task { @MainActor [weak self] in
                        guard let self else { return }
                        if self.cancelled.contains(id) {
                            process.terminate()
                        } else {
                            self.processes[id] = process
                        }
                    }
                }
            )
            processes[id] = nil
            if cancelled.remove(id) != nil {
                finishCancelled(id)
                return
            }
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
                complete(id, url: url, note: note)
            case .failure(let error):
                fail(id, "Could not fix this video. \(error.message)")
            }
        }
    }

    private func publish(_ id: UUID, _ fraction: Double) {
        guard let index = jobs.firstIndex(where: { $0.id == id }) else { return }
        guard case .fixing = jobs[index].status else { return }
        jobs[index].status = .fixing(max(0, min(1, fraction)))
    }

    private func complete(_ id: UUID, url: URL, note: String?) {
        guard let index = jobs.firstIndex(where: { $0.id == id }) else { return }
        jobs[index].outputURL = url
        jobs[index].status = .ready(note: note)
        if editing == nil {
            editing = EditorTarget(url: url, title: jobs[index].title)
        }
    }

    private func fail(_ id: UUID, _ message: String) {
        guard let index = jobs.firstIndex(where: { $0.id == id }) else { return }
        jobs[index].status = .failed(message)
    }

    private func finishCancelled(_ id: UUID) {
        guard let index = jobs.firstIndex(where: { $0.id == id }) else { return }
        jobs[index].status = .cancelled
    }
}
