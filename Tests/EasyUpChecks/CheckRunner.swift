import Darwin
import Foundation

/// Standalone checks for the app logic. Runs without XCTest, so it also works
/// with Command Line Tools only (no Xcode). Start it with bash scripts/test.sh.
@main
struct CheckRunner {
    private nonisolated(unsafe) static var failures = 0

    static func check(_ condition: Bool, _ message: String, line: UInt = #line) {
        if !condition {
            failures += 1
            print("FAIL line \(line): \(message)")
        }
    }

    @MainActor
    static func main() async {
        testVersionComparison()
        testRepositoryParsing()
        testNextCheckDate()
        testURLParsing()
        testFilenameTemplateValidation()
        testBackdropSettings()
        testLocalVideoDetection()
        testPortraitAspectGeometry()
        await testQueueRespectsLimitAndCompletesAll()
        await testRaisingLimitStartsWaitingItems()
        await testFailureDoesNotStopOtherDownloads()
        await testCancelStartsNextItem()

        if failures == 0 {
            print("All checks passed.")
        } else {
            print("\(failures) check(s) failed.")
            exit(1)
        }
    }

    // MARK: - Updates

    @MainActor
    static func testVersionComparison() {
        check(UpdateService.isNewer("2.0.1", than: "2.0.0"), "2.0.1 should be newer than 2.0.0")
        check(UpdateService.isNewer("v2.1.0", than: "2.0.9"), "v2.1.0 should be newer than 2.0.9")
        check(UpdateService.isNewer("2.10", than: "2.9"), "2.10 should be newer than 2.9")
        check(!UpdateService.isNewer("2.0.0", than: "2.0.0"), "Equal versions are not newer")
        check(!UpdateService.isNewer("2.0.0", than: "2.0"), "2.0.0 equals 2.0")
        check(!UpdateService.isNewer("1.9.9", than: "2.0.0"), "1.9.9 is older than 2.0.0")
        check(UpdateService.normalizeVersion(" v2.0.1-beta+build ") == "2.0.1", "Version normalization")
    }

    @MainActor
    static func testRepositoryParsing() {
        check(UpdateService.parseRepository("yhungkevo/easyup") == "yhungkevo/easyup", "owner/repo")
        check(UpdateService.parseRepository("https://github.com/yhungkevo/easyup.git") == "yhungkevo/easyup", "HTTPS URL")
        check(UpdateService.parseRepository("git@github.com:yhungkevo/easyup.git") == "yhungkevo/easyup", "SSH remote")
        check(UpdateService.parseRepository("not a repo") == nil, "Text is not a repo")
        check(UpdateService.parseRepository("owner/") == nil, "Missing repo name")
        check(UpdateService.parseRepository("../easyup") == nil, "Parent path is rejected")
        check(UpdateService.parseRepository("") == nil, "Empty repo is rejected")
    }

    @MainActor
    static func testNextCheckDate() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let morning = calendar.date(from: DateComponents(year: 2026, month: 1, day: 10, hour: 9))!
        let noon = calendar.date(from: DateComponents(year: 2026, month: 1, day: 10, hour: 12))!
        let afternoon = calendar.date(from: DateComponents(year: 2026, month: 1, day: 10, hour: 13))!
        let midnight = calendar.date(from: DateComponents(year: 2026, month: 1, day: 11, hour: 0))!
        check(UpdateService.nextCheckDate(after: morning, calendar: calendar) == noon, "Next check at noon")
        check(UpdateService.nextCheckDate(after: afternoon, calendar: calendar) == midnight, "Next check at midnight")
    }

    // MARK: - Links and templates

    @MainActor
    static func testURLParsing() {
        check(
            URLParser.firstURL(in: "watch this https://example.com/watch?v=1 now")?.absoluteString
                == "https://example.com/watch?v=1",
            "Finds a link inside text"
        )
        check(URLParser.validate("ftp://example.com/file") == nil, "Rejects non-HTTP links")
        check(URLParser.validate("https://") == nil, "Rejects a link without a host")
        check(URLParser.firstURL(in: "") == nil, "Rejects empty text")
        check(URLParser.firstURL(in: String(repeating: "a", count: 5000)) == nil, "Rejects very long text")
    }

    @MainActor
    static func testFilenameTemplateValidation() {
        let (settings, defaults, suite) = makeSettings(maxConcurrent: 1)
        defer { defaults.removePersistentDomain(forName: suite) }

        check(settings.safeFilenameTemplate == AppSettings.defaultTemplate, "Default template is valid")
        settings.filenameTemplate = "%(title)s.%(ext)s"
        check(settings.safeFilenameTemplate == "%(title)s.%(ext)s", "Template with %(ext)s is kept")
        settings.filenameTemplate = "no-extension-token"
        check(settings.safeFilenameTemplate == AppSettings.defaultTemplate, "Template without %(ext)s falls back")
        settings.filenameTemplate = "../bad%(ext)s"
        check(settings.safeFilenameTemplate == AppSettings.defaultTemplate, "Template with a slash falls back")
        settings.filenameTemplate = "-dash%(ext)s"
        check(settings.safeFilenameTemplate == AppSettings.defaultTemplate, "Template with a leading dash falls back")
        settings.filenameTemplate = "   "
        check(settings.safeFilenameTemplate == AppSettings.defaultTemplate, "Empty template falls back")
    }

    // MARK: - Appearance and local imports

    @MainActor
    static func testBackdropSettings() {
        let suite = "easyup-checks-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let settings = AppSettings(store: defaults)
        check(settings.backdropTheme == .aurora, "Default color mood is Aurora")
        check(abs(settings.windowOpacity - 0.82) < 0.001, "Default window opacity is 82%")

        settings.backdropTheme = .ember
        settings.windowOpacity = 0.5
        let reloaded = AppSettings(store: defaults)
        check(reloaded.backdropTheme == .ember, "Color mood is saved")
        check(abs(reloaded.windowOpacity - 0.5) < 0.001, "Window opacity is saved")

        reloaded.windowOpacity = 0.05
        check(abs(reloaded.windowOpacity - 0.3) < 0.001, "Window opacity is clamped to the minimum")
        reloaded.windowOpacity = 5
        check(abs(reloaded.windowOpacity - 1.0) < 0.001, "Window opacity is clamped to the maximum")

        reloaded.backdropTheme = .aurora
        reloaded.windowOpacity = 0.82
        reloaded.resetToDefaults()
        check(reloaded.backdropTheme == .aurora, "Reset keeps Aurora")
        check(abs(reloaded.windowOpacity - 0.82) < 0.001, "Reset restores window opacity")
    }

    @MainActor
    static func testLocalVideoDetection() {
        check(LocalImporter.isVideoFile(URL(fileURLWithPath: "/tmp/clip.mov")), "MOV is a video")
        check(LocalImporter.isVideoFile(URL(fileURLWithPath: "/tmp/clip.MP4")), "MP4 is a video")
        check(LocalImporter.isVideoFile(URL(fileURLWithPath: "/tmp/clip.webm")), "WebM is a video")
        check(!LocalImporter.isVideoFile(URL(fileURLWithPath: "/tmp/notes.txt")), "TXT is not a video")
        check(!LocalImporter.isVideoFile(URL(fileURLWithPath: "/tmp/photo.jpg")), "JPG is not a video")
    }

    // MARK: - Video geometry

    @MainActor
    static func testPortraitAspectGeometry() {
        let info = MediaInfo(
            duration: 10,
            width: 1920,
            height: 1080,
            rotation: 0,
            videoCodec: "h264",
            audioCodec: "aac",
            pixelFormat: "yuv420p",
            formatName: "mp4",
            isHDR: false,
            hdrKind: nil,
            fps: 30,
            fileExtension: "mp4"
        )
        var edits = VideoEdits()
        edits.aspect = .portrait
        let g = VideoGeometry.compute(info: info, edits: edits)
        check(g.srcWidth == 1920 && g.srcHeight == 1080, "Source size is kept")
        check(g.targetWidth < g.targetHeight, "Portrait output is taller than wide")
        check(g.targetWidth % 2 == 0 && g.targetHeight % 2 == 0, "Output sizes are even")
        check(g.watermark == nil, "Watermark is off by default")
        check(!g.hasCrop, "No crop by default")
    }

    // MARK: - Download queue

    /// Writes a fake yt-dlp script. The URL decides the behavior:
    /// "fail" fails, "cancel" hangs, everything else succeeds after 0.3 s.
    private static func writeFakeYtDlp(in root: URL) throws -> URL {
        let yt = root.appendingPathComponent("yt-dlp")
        let script = """
        #!/bin/sh
        url=""
        dir=""
        prev=""
        for a in "$@"; do
          if [ "$prev" = "--paths" ]; then dir="$a"; fi
          prev="$a"
          url="$a"
        done
        case "$url" in
          *fail*)
            echo "ERROR: simulated failure"
            exit 1
            ;;
          *cancel*)
            exec /bin/sleep 10
            ;;
          *)
            printf '@@PROG@@100|1000|1000|100|1\\n'
            /bin/sleep 0.3
            printf '@@PROG@@1000|1000|1000|100|0\\n'
            : > "$dir/out-$$.mp4"
            printf '@@FILE@@%s/out-%s.mp4\\n' "$dir" "$$"
            exit 0
            ;;
        esac
        """
        try script.write(to: yt, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: yt.path)
        return yt
    }

    @MainActor
    private static func makeSettings(maxConcurrent: Int) -> (AppSettings, UserDefaults, String) {
        let suite = "easyup-checks-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        let settings = AppSettings(store: defaults)
        settings.autoRemux = false
        settings.ytDlpPath = ""
        settings.ffmpegPath = "/usr/bin/true"
        settings.playSoundOnComplete = false
        settings.embedThumbnail = false
        settings.embedMetadata = false
        settings.cookieSource = .none
        settings.maxConcurrent = maxConcurrent
        return (settings, defaults, suite)
    }

    @MainActor
    private static func prepareManager(maxConcurrent: Int, root: URL) throws -> (DownloadManager, AppSettings, UserDefaults, String) {
        let yt = try writeFakeYtDlp(in: root)
        let (settings, defaults, suite) = makeSettings(maxConcurrent: maxConcurrent)
        settings.downloadDirectory = root.appendingPathComponent("downloads", isDirectory: true).path
        settings.ytDlpPath = yt.path
        return (DownloadManager(settings: settings), settings, defaults, suite)
    }

    private static func makeRoot() throws -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("easyup-checks-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    @MainActor
    private static func runningCount(_ manager: DownloadManager) -> Int {
        manager.items.filter {
            switch $0.status {
            case .preparing, .downloading, .processing, .optimizing: return true
            case .queued, .completed, .failed, .cancelled: return false
            }
        }.count
    }

    @MainActor
    private static func waitUntil(timeout: TimeInterval, _ condition: @MainActor () -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        return condition()
    }

    @MainActor
    static func testQueueRespectsLimitAndCompletesAll() async {
        do {
            let root = try makeRoot()
            defer { try? FileManager.default.removeItem(at: root) }
            let (manager, _, defaults, suite) = try prepareManager(maxConcurrent: 2, root: root)
            defer { defaults.removePersistentDomain(forName: suite) }

            for i in 0..<5 {
                check(manager.enqueue(url: URL(string: "https://example.com/video-\(i)")!), "New link is added")
            }
            check(
                !manager.enqueue(url: URL(string: "https://example.com/video-0")!),
                "The same link is not added twice while active"
            )

            var peak = 0
            let finished = await waitUntil(timeout: 12) {
                peak = max(peak, self.runningCount(manager))
                return manager.items.allSatisfy { $0.status == .completed }
            }
            check(finished, "All downloads finish")
            check(manager.items.count == 5, "Queue keeps all 5 items")
            check(manager.items.filter { $0.status == .completed }.count == 5, "All 5 downloads complete")
            check(peak <= 2, "No more than 2 downloads run at once (peak \(peak))")
            check(peak >= 1, "At least one download runs")
            for item in manager.items {
                check(item.filePath != nil, "Completed item has a file path")
                if let path = item.filePath {
                    check(FileManager.default.fileExists(atPath: path), "File exists on disk")
                }
                check(item.progress == 1, "Completed item has full progress")
            }
        } catch {
            check(false, "Setup failed: \(error)")
        }
    }

    @MainActor
    static func testRaisingLimitStartsWaitingItems() async {
        do {
            let root = try makeRoot()
            defer { try? FileManager.default.removeItem(at: root) }
            let (manager, settings, defaults, suite) = try prepareManager(maxConcurrent: 1, root: root)
            defer { defaults.removePersistentDomain(forName: suite) }

            for i in 0..<3 {
                check(manager.enqueue(url: URL(string: "https://example.com/raise-\(i)")!), "Link is added")
            }
            let started = await waitUntil(timeout: 3) { self.runningCount(manager) == 1 }
            check(started, "One download starts with limit 1")

            settings.maxConcurrent = 3
            var sawParallel = false
            _ = await waitUntil(timeout: 2) {
                if self.runningCount(manager) >= 2 { sawParallel = true }
                return sawParallel || manager.items.allSatisfy { $0.status.isFinished }
            }
            check(sawParallel, "Waiting items start after the limit is raised")

            let finished = await waitUntil(timeout: 12) {
                manager.items.allSatisfy { $0.status == .completed }
            }
            check(finished, "All items finish after the limit is raised")
        } catch {
            check(false, "Setup failed: \(error)")
        }
    }

    @MainActor
    static func testFailureDoesNotStopOtherDownloads() async {
        do {
            let root = try makeRoot()
            defer { try? FileManager.default.removeItem(at: root) }
            let (manager, _, defaults, suite) = try prepareManager(maxConcurrent: 2, root: root)
            defer { defaults.removePersistentDomain(forName: suite) }

            check(manager.enqueue(url: URL(string: "https://example.com/fail-1")!), "Failing link is added")
            check(manager.enqueue(url: URL(string: "https://example.com/good-1")!), "Good link is added")

            let finished = await waitUntil(timeout: 8) {
                manager.items.allSatisfy { $0.status.isFinished }
            }
            check(finished, "Both items finish")

            let bad = manager.items.first { $0.url.absoluteString.contains("fail") }
            let good = manager.items.first { $0.url.absoluteString.contains("good") }
            if case .failed(let message)? = bad?.status {
                check(message.contains("simulated failure"), "Failure message is kept (got: \(message))")
            } else {
                check(false, "The failing download has a failed status")
            }
            check(good?.status == .completed, "The good download completes")
        } catch {
            check(false, "Setup failed: \(error)")
        }
    }

    @MainActor
    static func testCancelStartsNextItem() async {
        do {
            let root = try makeRoot()
            defer { try? FileManager.default.removeItem(at: root) }
            let (manager, _, defaults, suite) = try prepareManager(maxConcurrent: 1, root: root)
            defer { defaults.removePersistentDomain(forName: suite) }

            check(manager.enqueue(url: URL(string: "https://example.com/cancel-me")!), "Cancel link is added")
            check(manager.enqueue(url: URL(string: "https://example.com/next-up")!), "Next link is added")

            let started = await waitUntil(timeout: 3) {
                manager.items.first { $0.url.absoluteString.contains("cancel") }?.status.isActive == true
            }
            check(started, "The first item starts")
            guard let cancelItem = manager.items.first(where: { $0.url.absoluteString.contains("cancel") }) else {
                check(false, "Cancel item exists")
                return
            }
            manager.cancel(cancelItem.id)

            let cancelled = await waitUntil(timeout: 4) {
                manager.items.first { $0.id == cancelItem.id }?.status == .cancelled
            }
            check(cancelled, "Cancel stops the running process")

            let nextFinished = await waitUntil(timeout: 8) {
                manager.items.first { $0.url.absoluteString.contains("next-up") }?.status == .completed
            }
            check(nextFinished, "The queued item starts after a cancel")
        } catch {
            check(false, "Setup failed: \(error)")
        }
    }
}
