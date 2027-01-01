import AppKit
import Combine
import SwiftUI
import UniformTypeIdentifiers

enum AppTab {
    case downloads
    case editor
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
    let importer: LocalImporter
    let updates: UpdateService
    private let clipboardWatcher: ClipboardWatcher
    private var bag = Set<AnyCancellable>()
    private var noticeTask: Task<Void, Never>?

    init() {
        let settings = AppSettings()
        self.settings = settings
        self.downloads = DownloadManager(settings: settings)
        self.importer = LocalImporter(settings: settings)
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

    /// Starts a download from the link on the clipboard. Used by the menu bar extra.
    func downloadFromClipboardNow() {
        guard let text = NSPasteboard.general.string(forType: .string),
              let url = URLParser.firstURL(in: text) else {
            flash("No link found on the clipboard.")
            return
        }
        if downloads.enqueue(url: url) {
            withAnimation(.spring(response: 0.36, dampingFraction: 0.78)) { tab = .downloads }
            flash("Link copied — download started")
        } else {
            flash("That link is already in the list.")
        }
    }

    // MARK: - Editor and drops

    func openEditor(url: URL, title: String) {
        importer.editing = EditorTarget(url: url, title: title)
    }

    /// Imports video files into the editor queue. Returns the number of new files.
    @discardableResult
    func importFileURLs(_ urls: [URL]) -> Int {
        let videos = urls.filter { LocalImporter.isVideoFile($0) && FileManager.default.fileExists(atPath: $0.path) }
        guard !videos.isEmpty else {
            flash("Only video files can be opened in the Editor.")
            return 0
        }
        let count = importer.importFiles(videos)
        if count > 0 {
            withAnimation(.spring(response: 0.36, dampingFraction: 0.78)) { tab = .editor }
        }
        return count
    }

    func handleDroppedLink(_ url: URL) {
        if downloads.enqueue(url: url) {
            withAnimation(.spring(response: 0.36, dampingFraction: 0.78)) { tab = .downloads }
            flash("Link dropped — download started")
        } else {
            flash("That link is already in the list.")
        }
    }

    func chooseVideoToEdit() {
        let panel = NSOpenPanel()
        panel.title = "Choose a Video"
        panel.prompt = "Open"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.movie, .video]
        if panel.runModal() == .OK {
            let urls = panel.urls
            if !urls.isEmpty {
                _ = importFileURLs(urls)
            }
        }
    }

    // MARK: - Window

    func showApp() {
        NSApp.activate()
        if let window = NSApp.windows.first(where: { $0.canBecomeMain }) {
            window.makeKeyAndOrderFront(nil)
        }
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
                .environmentObject(model.importer)
                .environmentObject(model.updates)
                .frame(minWidth: 980, minHeight: 660)
                .preferredColorScheme(.dark)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1080, height: 760)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") { model.tab = .settings }
                    .keyboardShortcut(",", modifiers: .command)
            }
            CommandGroup(replacing: .newItem) { }
            CommandMenu("Navigate") {
                Button("Downloads") {
                    model.showApp()
                    model.tab = .downloads
                }
                .keyboardShortcut("1", modifiers: .command)
                Button("Editor") {
                    model.showApp()
                    model.tab = .editor
                }
                .keyboardShortcut("2", modifiers: .command)
                Button("Settings") {
                    model.showApp()
                    model.tab = .settings
                }
                .keyboardShortcut("3", modifiers: .command)
                Divider()
                Button("Edit a Video…") {
                    model.showApp()
                    model.tab = .editor
                    model.chooseVideoToEdit()
                }
                .keyboardShortcut("o", modifiers: .command)
            }
        }

        MenuBarExtra {
            MenuBarMenu()
                .environmentObject(model)
                .environmentObject(model.settings)
                .environmentObject(model.downloads)
                .environmentObject(model.importer)
                .environmentObject(model.updates)
        } label: {
            Image(nsImage: MenuBarGlyph.image())
                .renderingMode(.template)
                .accessibilityLabel("easyup!")
        }
        .menuBarExtraStyle(.menu)
    }
}

struct MenuBarMenu: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var downloads: DownloadManager
    @EnvironmentObject private var updates: UpdateService

    private var activeCount: Int {
        downloads.items.filter { $0.status.isActive }.count
    }

    var body: some View {
        Button("Open easyup!") {
            model.showApp()
        }
        Divider()
        Button("Download Link from Clipboard") {
            model.showApp()
            model.downloadFromClipboardNow()
        }
        Button("Edit a Video…") {
            model.showApp()
            model.tab = .editor
            model.chooseVideoToEdit()
        }
        Button("Show Downloads Folder") {
            model.revealDownloadFolder()
        }
        Divider()
        if activeCount > 0 {
            Text("\(activeCount) download\(activeCount == 1 ? "" : "s") in progress")
        } else {
            Text("Queue is empty")
        }
        Button("Check for Updates…") {
            model.showApp()
            model.tab = .settings
            updates.check(manual: true)
        }
        Divider()
        Button("Quit easyup!") {
            NSApp.terminate(nil)
        }
        .keyboardShortcut("q", modifiers: .command)
    }
}
