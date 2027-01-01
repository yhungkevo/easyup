import AppKit
import Combine
import Foundation

struct UpdateRelease: Equatable {
    let version: String
    let tag: String
    let notes: String
    let pageURL: URL
    let zipURL: URL?
    let dmgURL: URL?
    let publishedAt: Date?
}

enum UpdatePhase: Equatable {
    case idle
    case checking
    case upToDate
    case available(UpdateRelease)
    case downloading(UpdateRelease, Double)
    case installing(UpdateRelease)
    case relaunching(UpdateRelease)
    case failed(String)

    var release: UpdateRelease? {
        switch self {
        case .available(let r), .downloading(let r, _), .installing(let r), .relaunching(let r):
            return r
        default:
            return nil
        }
    }
}

struct UpdateError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

/// Progress callback for the update download.
final class UpdateDownloadDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private let onProgress: @Sendable (Double) -> Void
    private let lock = NSLock()
    private var lastSent: TimeInterval = 0
    private var lastFraction: Double = -1

    init(onProgress: @escaping @Sendable (Double) -> Void) {
        self.onProgress = onProgress
    }

    func urlSession(_ session: URLSession,
                    downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64,
                    totalBytesExpectedToWrite: Int64) {
        guard totalBytesExpectedToWrite > 0 else { return }
        let fraction = min(1, Double(totalBytesWritten) / Double(totalBytesExpectedToWrite))
        let now = Date().timeIntervalSinceReferenceDate
        lock.lock()
        let changed = abs(fraction - lastFraction) >= 0.002 || fraction >= 1
        let due = changed && (fraction >= 1 || now - lastSent >= 0.15)
        if due {
            lastSent = now
            lastFraction = fraction
        }
        lock.unlock()
        guard due else { return }
        onProgress(fraction)
    }
}

/// Checks GitHub Releases for a newer version, schedules checks at 00:00 and 12:00,
/// and installs an update by replacing the app bundle and relaunching.
@MainActor
final class UpdateService: ObservableObject {
    @Published private(set) var phase: UpdatePhase = .idle
    @Published var bannerVisible = false
    @Published private(set) var lastChecked: Date?

    let settings: AppSettings
    private let session: URLSession
    private var scheduler: Task<Void, Never>?
    private var checkTask: Task<Void, Never>?
    private var installTask: Task<Void, Never>?

    init(settings: AppSettings) {
        self.settings = settings
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 900
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        self.session = URLSession(configuration: config)
    }

    // MARK: - Versions and repository

    static func normalizeVersion(_ raw: String) -> String {
        var v = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if v.lowercased().hasPrefix("v") { v.removeFirst() }
        if let cut = v.firstIndex(where: { $0 == "-" || $0 == "+" }) { v = String(v[..<cut]) }
        return v
    }

    /// True when candidate is a newer dotted version than current.
    static func isNewer(_ candidate: String, than current: String) -> Bool {
        let a = normalizeVersion(candidate).split(separator: ".").map { Int($0) ?? 0 }
        let b = normalizeVersion(current).split(separator: ".").map { Int($0) ?? 0 }
        let count = max(a.count, b.count)
        for i in 0..<count {
            let x = i < a.count ? a[i] : 0
            let y = i < b.count ? b[i] : 0
            if x != y { return x > y }
        }
        return false
    }

    /// Accepts "owner/repo", a full GitHub URL or an SSH remote; returns "owner/repo".
    static func parseRepository(_ raw: String) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return nil }
        if text.hasPrefix("git@github.com:") { text = String(text.dropFirst("git@github.com:".count)) }
        if let range = text.range(of: "github.com/") { text = String(text[range.upperBound...]) }
        text = text.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if text.hasSuffix(".git") { text = String(text.dropLast(4)) }
        let parts = text.split(separator: "/").map(String.init)
        guard parts.count == 2 else { return nil }
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789._-")
        for part in parts {
            if part.isEmpty || part == "." || part == ".." { return nil }
            if part.rangeOfCharacter(from: allowed.inverted) != nil { return nil }
        }
        return parts[0] + "/" + parts[1]
    }

    /// Repository from the Info.plist keys (used as the default in Settings).
    static func defaultRepository(bundle: Bundle = .main) -> String? {
        let info = bundle.infoDictionary
        let owner = info?["EasyUpGitHubOwner"] as? String ?? ""
        let repo = info?["EasyUpGitHubRepo"] as? String ?? ""
        return parseRepository(owner + "/" + repo)
    }

    /// Repository from Settings, or the built-in default.
    var repository: String? {
        Self.parseRepository(settings.updateRepository) ?? Self.defaultRepository()
    }

    var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
    }

    /// Next scheduled check: noon today, or midnight at the start of the next day.
    static func nextCheckDate(after date: Date, calendar: Calendar = .current) -> Date {
        let day = calendar.startOfDay(for: date)
        if let noon = calendar.date(byAdding: .hour, value: 12, to: day), noon > date {
            return noon
        }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: day) {
            return calendar.startOfDay(for: tomorrow)
        }
        return day.addingTimeInterval(43_200)
    }

    // MARK: - Scheduling

    /// Runs a check at launch, then at 00:00 and 12:00 local time each day.
    func start() {
        guard scheduler == nil else { return }
        cleanupStaleWorkItems()
        scheduler = Task { [weak self] in
            guard let self else { return }
            if self.settings.autoCheckUpdates, self.repository != nil {
                self.check()
            }
            while !Task.isCancelled {
                let delay = Self.nextCheckDate(after: Date()).timeIntervalSinceNow
                let nanoseconds = UInt64(max(delay, 1) * 1_000_000_000)
                try? await Task.sleep(nanoseconds: nanoseconds)
                if Task.isCancelled { break }
                if self.settings.autoCheckUpdates, self.repository != nil {
                    self.check()
                }
            }
        }
    }

    // MARK: - Check

    func check(manual: Bool = false) {
        if case .downloading = phase { return }
        if case .installing = phase { return }
        if case .relaunching = phase { return }
        if checkTask != nil { return }
        checkTask = Task { [weak self] in
            guard let self else { return }
            await self.performCheck(manual: manual)
            self.checkTask = nil
        }
    }

    private func performCheck(manual: Bool) async {
        guard repository != nil else {
            if manual { phase = .failed("No GitHub repository is set. Add owner/repo in Settings.") }
            return
        }
        let previous = phase
        if manual { phase = .checking }
        lastChecked = Date()

        do {
            let release = try await fetchLatest()
            guard let release else { return }
            if Self.isNewer(release.version, than: currentVersion) {
                phase = .available(release)
                bannerVisible = true
                if settings.autoInstallUpdates, release.zipURL != nil, Self.installBlocker() == nil {
                    install()
                }
            } else if manual {
                phase = .upToDate
            } else if case .failed = previous {
                phase = .idle
            } else if case .checking = previous {
                phase = .idle
            }
        } catch {
            if manual { phase = .failed(error.localizedDescription) }
        }
    }

    private func fetchLatest() async throws -> UpdateRelease? {
        guard let repo = repository else {
            throw UpdateError("No GitHub repository is set. Add owner/repo in Settings.")
        }
        guard let url = URL(string: "https://api.github.com/repos/\(repo)/releases/latest") else {
            throw UpdateError("The repository name is not valid.")
        }
        var request = URLRequest(url: url)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        request.setValue("easyup-updater", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw UpdateError("The update server gave no answer.")
        }
        if http.statusCode == 404 {
            throw UpdateError("No releases were found for \(repo) yet.")
        }
        guard http.statusCode == 200 else {
            throw UpdateError("GitHub answered with code \(http.statusCode). Try again later.")
        }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw UpdateError("GitHub sent an answer the app cannot read.")
        }
        let tag = json["tag_name"] as? String ?? ""
        let version = Self.normalizeVersion(tag)
        guard !version.isEmpty else {
            throw UpdateError("The latest release has no version tag.")
        }
        let assets = json["assets"] as? [[String: Any]] ?? []
        func assetURL(_ suffix: String) -> URL? {
            let candidates = assets.filter {
                (($0["name"] as? String ?? "").lowercased()).hasSuffix(suffix)
            }
            // Prefer the easyup! asset when a release has other .zip files too.
            let preferred = candidates.first {
                (($0["name"] as? String ?? "").lowercased()).contains("easyup")
            } ?? candidates.first
            guard let item = preferred, let text = item["browser_download_url"] as? String else { return nil }
            return URL(string: text)
        }
        let pageURL = (json["html_url"] as? String).flatMap(URL.init(string:))
            ?? URL(string: "https://github.com/\(repo)/releases")!
        let iso = ISO8601DateFormatter()
        return UpdateRelease(
            version: version,
            tag: tag,
            notes: (json["body"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            pageURL: pageURL,
            zipURL: assetURL(".zip"),
            dmgURL: assetURL(".dmg"),
            publishedAt: (json["published_at"] as? String).flatMap { iso.date(from: $0) }
        )
    }

    // MARK: - Install

    var isBusy: Bool {
        switch phase {
        case .checking, .downloading, .installing, .relaunching: return true
        default: return false
        }
    }

    var canInstall: Bool {
        phase.release?.zipURL != nil && Self.installBlocker() == nil
    }

    func dismissBanner() {
        bannerVisible = false
    }

    /// Downloads the release zip, swaps the app bundle and relaunches.
    func install() {
        guard let release = phase.release, case .available = phase else { return }
        if let blocker = Self.installBlocker() {
            phase = .failed(blocker)
            return
        }
        guard let zipURL = release.zipURL else {
            phase = .failed("This release has no .zip update file. Open the release page instead.")
            return
        }
        installTask?.cancel()
        phase = .downloading(release, 0)
        installTask = Task { [weak self] in
            guard let self else { return }
            var workDir: URL?
            do {
                let zipFile = try await self.download(zipURL: zipURL, release: release)
                workDir = zipFile.deletingLastPathComponent()
                try await self.prepareAndLaunch(zipFile: zipFile, release: release)
            } catch {
                if let workDir { try? FileManager.default.removeItem(at: workDir) }
                self.phase = .failed(error.localizedDescription)
            }
            self.installTask = nil
        }
    }

    /// Removes old update folders left behind by a crash or a killed process.
    private func cleanupStaleWorkItems() {
        let fm = FileManager.default
        let tmp = fm.temporaryDirectory
        guard let entries = try? fm.contentsOfDirectory(
            at: tmp,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: []
        ) else { return }
        let cutoff = Date().addingTimeInterval(-3600)
        for url in entries {
            let name = url.lastPathComponent
            guard name.hasPrefix("easyup-update-") || name.hasPrefix("easyup-backup-") else { continue }
            let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?
                .contentModificationDate ?? .distantPast
            if modified < cutoff {
                try? fm.removeItem(at: url)
            }
        }
    }

    private func download(zipURL: URL, release: UpdateRelease) async throws -> URL {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory
            .appendingPathComponent("easyup-update-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let zipFile = dir.appendingPathComponent("easyup-update.zip")
        do {
            var request = URLRequest(url: zipURL)
            request.setValue("easyup-updater", forHTTPHeaderField: "User-Agent")
            let delegate = UpdateDownloadDelegate { [weak self] fraction in
                Task { @MainActor in
                    guard let self, case .downloading(let current, _) = self.phase else { return }
                    self.phase = .downloading(current, fraction)
                }
            }
            let (tempURL, response) = try await session.download(for: request, delegate: delegate)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                throw UpdateError("The update download failed.")
            }
            let size = (try? fm.attributesOfItem(atPath: tempURL.path)[.size] as? NSNumber)?.int64Value ?? 0
            guard size > 0 else { throw UpdateError("The update file is empty.") }
            do {
                try fm.moveItem(at: tempURL, to: zipFile)
            } catch {
                throw UpdateError("Could not save the update file: \(error.localizedDescription)")
            }
            _ = release
            return zipFile
        } catch {
            try? fm.removeItem(at: dir)
            throw error
        }
    }

    /// The helper waits for this process to quit, swaps the bundles, restores
    /// the old app when the swap fails, then opens the new version.
    static let swapScript = """
    #!/bin/sh
    OLD_PID="$1"
    NEW="$2"
    TARGET="$3"
    BACKUP="$4"
    LOG="$5"
    WORKDIR="$6"
    i=0
    while kill -0 "$OLD_PID" 2>/dev/null && [ "$i" -lt 200 ]; do
      sleep 0.1
      i=$((i + 1))
    done
    if mv "$TARGET" "$BACKUP" >>"$LOG" 2>&1; then
      if mv "$NEW" "$TARGET" >>"$LOG" 2>&1; then
        rm -rf "$BACKUP" >>"$LOG" 2>&1
        /usr/bin/xattr -dr com.apple.quarantine "$TARGET" >>"$LOG" 2>&1
        /usr/bin/open "$TARGET" >>"$LOG" 2>&1
        ( sleep 2; rm -rf "$WORKDIR" ) >/dev/null 2>&1 &
      else
        mv "$BACKUP" "$TARGET" >>"$LOG" 2>&1
      fi
    fi
    """

    private func prepareAndLaunch(zipFile: URL, release: UpdateRelease) async throws {
        phase = .installing(release)
        let fm = FileManager.default
        let staging = zipFile.deletingLastPathComponent().appendingPathComponent("staged", isDirectory: true)
        try fm.createDirectory(at: staging, withIntermediateDirectories: true)

        let dittoStatus = try await Self.runTool("/usr/bin/ditto", ["-x", "-k", zipFile.path, staging.path])
        guard dittoStatus == 0 else {
            throw UpdateError("The update file could not be unpacked. Try again.")
        }
        guard let newApp = Self.findApp(in: staging) else {
            throw UpdateError("The update file does not contain easyup!.app.")
        }
        guard let newBundle = Bundle(url: newApp) else {
            throw UpdateError("The new app could not be read.")
        }
        let newID = newBundle.bundleIdentifier ?? ""
        let currentID = Bundle.main.bundleIdentifier ?? ""
        let newVersion = newBundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        guard !currentID.isEmpty, newID == currentID else {
            throw UpdateError("The update does not match this app.")
        }
        guard Self.normalizeVersion(newVersion) == Self.normalizeVersion(release.version) else {
            throw UpdateError("The update file version (\(newVersion)) does not match the release (\(release.version)).")
        }

        let target = Bundle.main.bundleURL
        let workDir = zipFile.deletingLastPathComponent()
        let script = workDir.appendingPathComponent("swap.sh")
        let log = workDir.appendingPathComponent("update.log")
        let backup = fm.temporaryDirectory.appendingPathComponent("easyup-backup-\(UUID().uuidString).app")

        try Self.swapScript.write(to: script, atomically: true, encoding: .utf8)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [
            script.path,
            String(ProcessInfo.processInfo.processIdentifier),
            newApp.path,
            target.path,
            backup.path,
            log.path,
            workDir.path
        ]
        process.standardInput = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            throw UpdateError("Could not start the update helper: \(error.localizedDescription)")
        }

        phase = .relaunching(release)
        try? await Task.sleep(nanoseconds: 500_000_000)
        NSApp.terminate(nil)
    }

    // MARK: - Helpers

    /// Returns a reason when in-app updates are not possible for this app location.
    static func installBlocker(appURL: URL = Bundle.main.bundleURL, fileManager fm: FileManager = .default) -> String? {
        let path = appURL.path
        if path.contains("/AppTranslocation/") {
            return "easyup! is running from a temporary location. Move it to Applications to use in-app updates."
        }
        if appURL.pathExtension.lowercased() != "app" {
            return "In-app updates need the packaged app (easyup!.app)."
        }
        if !fm.fileExists(atPath: path) {
            return "The app bundle was not found."
        }
        let parent = appURL.deletingLastPathComponent().path
        if !fm.isWritableFile(atPath: parent) {
            return "The folder that holds easyup! is not writable. Move it to Applications to use in-app updates."
        }
        return nil
    }

    static func findApp(in directory: URL) -> URL? {
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else { return nil }
        if let app = items.first(where: { $0.pathExtension.lowercased() == "app" }) { return app }
        for item in items {
            var isDirectory: ObjCBool = false
            guard fm.fileExists(atPath: item.path, isDirectory: &isDirectory), isDirectory.boolValue else { continue }
            if let nested = try? fm.contentsOfDirectory(at: item, includingPropertiesForKeys: nil),
               let app = nested.first(where: { $0.pathExtension.lowercased() == "app" }) {
                return app
            }
        }
        return nil
    }

    private static func runTool(_ path: String, _ arguments: [String]) async throws -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        let exited = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in exited.signal() }
        try process.run()
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            DispatchQueue.global(qos: .userInitiated).async {
                exited.wait()
                continuation.resume()
            }
        }
        return process.terminationStatus
    }
}
