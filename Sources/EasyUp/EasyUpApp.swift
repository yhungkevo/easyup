import AppKit
import Combine
import SwiftUI

enum AppTab {
    case downloads
    case settings
}

@MainActor
final class AppModel: ObservableObject {
    @Published var tab: AppTab = .downloads
    @Published var inputText: String = ""
    @Published var notice: String?
    @Published var toolStatus = ToolStatus()

    let settings: AppSettings
    let downloads: DownloadManager
    let updates: UpdateService
    private let clipboardWatcher: ClipboardWatcher
    private var bag = Set<AnyCancellable>()
    private var noticeTask: Task<Void, Never>?

    init() {
        let settings = AppSettings()
        self.settings = settings
        self.downloads = DownloadManager(settings: settings)
        self.updates = UpdateService(settings: settings)
        self.clipboardWatcher = ClipboardWatcher()

        clipboardWatcher.onURL = { [weak self] url in
            guard let self else { return }
            guard self.settings.autoDownloadFromClipboard else { return }
            if self.downloads.enqueue(url: url, origin: .clipboard) {
                self.flash("Link copied — download started")
            }
        }

        settings.$autoDownloadFromClipboard
            .sink { [weak self] enabled in self?.clipboardWatcher.setEnabled(enabled) }
            .store(in: &bag)

        settings.$ytDlpPath
            .merge(with: settings.$ffmpegPath)
            .dropFirst(2)
            .debounce(for: .milliseconds(350), scheduler: RunLoop.main)
            .sink { [weak self] _ in self?.refreshTools() }
            .store(in: &bag)

        refreshTools()
        updates.start()
    }

    // MARK: - Input

    var hasValidInput: Bool {
        URLParser.firstURL(in: inputText) != nil
    }

    func submitInput() {
        guard let url = URLParser.firstURL(in: inputText) else {
            flash("That does not look like an http or https link.")
            return
        }
        if downloads.enqueue(url: url) {
            inputText = ""
        } else {
            flash("That link is already in the list.")
        }
    }

    func pasteFromClipboard() {
        guard let text = NSPasteboard.general.string(forType: .string),
              let url = URLParser.firstURL(in: text) else {
            flash("No link found on the clipboard.")
            return
        }
        inputText = url.absoluteString
    }

    // MARK: - Folder

    var folderDisplay: String {
        let path = settings.downloadDirectoryURL.path
        let home = NSHomeDirectory()
        if path == home { return "~" }
        if path.hasPrefix(home + "/") { return "~" + path.dropFirst(home.count) }
        return path
    }

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.title = "Choose Download Folder"
        panel.prompt = "Choose"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = settings.downloadDirectoryURL
        if panel.runModal() == .OK, let url = panel.url {
            settings.downloadDirectory = url.path
        }
    }

    func revealDownloadFolder() {
        let dir = settings.downloadDirectoryURL
        if FileManager.default.fileExists(atPath: dir.path) {
            NSWorkspace.shared.open(dir)
        } else {
            flash("The download folder does not exist yet.")
        }
    }

    // MARK: - Tools

    func refreshTools() {
        let ytDlp = ToolLocator.locate(.ytDlp, customPath: settings.ytDlpPath)
        let ffmpeg = ToolLocator.locate(.ffmpeg, customPath: settings.ffmpegPath)
        let ffprobe = ToolLocator.locate(.ffprobe)
        Task {
            async let ytVersion = ToolProbe.version(of: ytDlp)
            async let ffVersion = ToolProbe.version(of: ffmpeg)
            async let probeVersion = ToolProbe.version(of: ffprobe)
            let status = ToolStatus(
                ytDlp: ToolInfo(url: ytDlp, version: await ytVersion),
                ffmpeg: ToolInfo(url: ffmpeg, version: await ffVersion),
                ffprobe: ToolInfo(url: ffprobe, version: await probeVersion)
            )
            self.toolStatus = status
        }
    }

    // MARK: - Notice

    func flash(_ message: String) {
        notice = message
        noticeTask?.cancel()
        noticeTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            guard !Task.isCancelled else { return }
            self?.notice = nil
        }
    }
}

@main
@MainActor
struct EasyUpApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .environmentObject(model.settings)
                .environmentObject(model.downloads)
                .environmentObject(model.updates)
                .frame(minWidth: 920, minHeight: 640)
                .preferredColorScheme(.dark)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1000, height: 720)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") { model.tab = .settings }
                    .keyboardShortcut(",", modifiers: .command)
            }
            CommandGroup(replacing: .newItem) { }
        }
    }
}
