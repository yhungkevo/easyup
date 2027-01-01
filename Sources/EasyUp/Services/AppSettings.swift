import Foundation
import Combine

enum VideoQuality: String, CaseIterable, Identifiable {
    case best
    case p1080
    case p720

    var id: String { rawValue }

    var shortLabel: String {
        switch self {
        case .best: return "Best"
        case .p1080: return "1080p"
        case .p720: return "720p"
        }
    }
}

/// Color mood behind the translucent window.
enum BackdropTheme: String, CaseIterable, Identifiable {
    case onyx
    case champagne
    case platinum

    var id: String { rawValue }

    var label: String {
        switch self {
        case .onyx: return "Onyx"
        case .champagne: return "Champagne"
        case .platinum: return "Platinum"
        }
    }
}

enum CookieSource: String, CaseIterable, Identifiable {
    case none
    case safari
    case chrome
    case firefox
    case brave
    case edge
    case file

    var id: String { rawValue }

    var label: String {
        switch self {
        case .none: return "Do not use cookies"
        case .safari: return "Safari"
        case .chrome: return "Chrome"
        case .firefox: return "Firefox"
        case .brave: return "Brave"
        case .edge: return "Microsoft Edge"
        case .file: return "cookies.txt file"
        }
    }
}

/// All user preferences, persisted in UserDefaults.
@MainActor
final class AppSettings: ObservableObject {
    static let defaultTemplate = "%(title).170s [%(id)s].%(ext)s"

    private enum Keys {
        static let downloadDirectory = "downloadDirectory"
        static let autoDownloadFromClipboard = "autoDownloadFromClipboard"
        static let quality = "quality"
        static let embedThumbnail = "embedThumbnail"
        static let embedMetadata = "embedMetadata"
        static let saveInfoJSON = "saveInfoJSON"
        static let allowPlaylists = "allowPlaylists"
        static let playSoundOnComplete = "playSoundOnComplete"
        static let maxConcurrent = "maxConcurrent"
        static let ytDlpPath = "ytDlpPath"
        static let ffmpegPath = "ffmpegPath"
        static let cookieSource = "cookieSource"
        static let cookiesFile = "cookiesFile"
        static let filenameTemplate = "filenameTemplate"
        static let autoRemux = "autoRemux"
        static let updateRepository = "updateRepository"
        static let autoCheckUpdates = "autoCheckUpdates"
        static let autoInstallUpdates = "autoInstallUpdates"
        static let backdropTheme = "backdropTheme"
        static let windowOpacity = "windowOpacity"
    }

    private let store: UserDefaults

    @Published var downloadDirectory: String {
        didSet { store.set(downloadDirectory, forKey: Keys.downloadDirectory) }
    }
    @Published var autoDownloadFromClipboard: Bool {
        didSet { store.set(autoDownloadFromClipboard, forKey: Keys.autoDownloadFromClipboard) }
    }
    @Published var quality: VideoQuality {
        didSet { store.set(quality.rawValue, forKey: Keys.quality) }
    }
    @Published var embedThumbnail: Bool {
        didSet { store.set(embedThumbnail, forKey: Keys.embedThumbnail) }
    }
    @Published var embedMetadata: Bool {
        didSet { store.set(embedMetadata, forKey: Keys.embedMetadata) }
    }
    @Published var saveInfoJSON: Bool {
        didSet { store.set(saveInfoJSON, forKey: Keys.saveInfoJSON) }
    }
    @Published var allowPlaylists: Bool {
        didSet { store.set(allowPlaylists, forKey: Keys.allowPlaylists) }
    }
    @Published var playSoundOnComplete: Bool {
        didSet { store.set(playSoundOnComplete, forKey: Keys.playSoundOnComplete) }
    }
    @Published var maxConcurrent: Int {
        didSet { store.set(maxConcurrent, forKey: Keys.maxConcurrent) }
    }
    @Published var ytDlpPath: String {
        didSet { store.set(ytDlpPath, forKey: Keys.ytDlpPath) }
    }
    @Published var ffmpegPath: String {
        didSet { store.set(ffmpegPath, forKey: Keys.ffmpegPath) }
    }
    @Published var cookieSource: CookieSource {
        didSet { store.set(cookieSource.rawValue, forKey: Keys.cookieSource) }
    }
    @Published var cookiesFile: String {
        didSet { store.set(cookiesFile, forKey: Keys.cookiesFile) }
    }
    @Published var filenameTemplate: String {
        didSet { store.set(filenameTemplate, forKey: Keys.filenameTemplate) }
    }
    @Published var autoRemux: Bool {
        didSet { store.set(autoRemux, forKey: Keys.autoRemux) }
    }
    @Published var updateRepository: String {
        didSet { store.set(updateRepository, forKey: Keys.updateRepository) }
    }
    @Published var autoCheckUpdates: Bool {
        didSet { store.set(autoCheckUpdates, forKey: Keys.autoCheckUpdates) }
    }
    @Published var autoInstallUpdates: Bool {
        didSet { store.set(autoInstallUpdates, forKey: Keys.autoInstallUpdates) }
    }
    @Published var backdropTheme: BackdropTheme {
        didSet { store.set(backdropTheme.rawValue, forKey: Keys.backdropTheme) }
    }
    /// How strong the dark tint over the desktop blur is. Lower is clearer.
    @Published var windowOpacity: Double {
        didSet {
            let clamped = min(max(windowOpacity, 0.35), 1.0)
            if clamped != windowOpacity { windowOpacity = clamped; return }
            store.set(windowOpacity, forKey: Keys.windowOpacity)
        }
    }

    init(store: UserDefaults = .standard) {
        self.store = store
        let d = store
        let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first?.path
            ?? NSHomeDirectory() + "/Downloads"

        downloadDirectory = d.string(forKey: Keys.downloadDirectory) ?? downloads
        autoDownloadFromClipboard = d.bool(forKey: Keys.autoDownloadFromClipboard)
        quality = VideoQuality(rawValue: d.string(forKey: Keys.quality) ?? "") ?? .best
        embedThumbnail = d.object(forKey: Keys.embedThumbnail) as? Bool ?? true
        embedMetadata = d.object(forKey: Keys.embedMetadata) as? Bool ?? true
        saveInfoJSON = d.bool(forKey: Keys.saveInfoJSON)
        allowPlaylists = d.bool(forKey: Keys.allowPlaylists)
        playSoundOnComplete = d.object(forKey: Keys.playSoundOnComplete) as? Bool ?? true
        maxConcurrent = min(max(d.object(forKey: Keys.maxConcurrent) as? Int ?? 2, 1), 4)
        ytDlpPath = d.string(forKey: Keys.ytDlpPath) ?? ""
        ffmpegPath = d.string(forKey: Keys.ffmpegPath) ?? ""
        cookieSource = CookieSource(rawValue: d.string(forKey: Keys.cookieSource) ?? "") ?? .none
        cookiesFile = d.string(forKey: Keys.cookiesFile) ?? ""
        filenameTemplate = d.string(forKey: Keys.filenameTemplate) ?? Self.defaultTemplate
        autoRemux = d.object(forKey: Keys.autoRemux) as? Bool ?? true
        updateRepository = d.string(forKey: Keys.updateRepository) ?? ""
        autoCheckUpdates = d.object(forKey: Keys.autoCheckUpdates) as? Bool ?? true
        autoInstallUpdates = d.object(forKey: Keys.autoInstallUpdates) as? Bool ?? false
        backdropTheme = BackdropTheme(rawValue: d.string(forKey: Keys.backdropTheme) ?? "") ?? .onyx
        windowOpacity = min(max(d.object(forKey: Keys.windowOpacity) as? Double ?? 0.78, 0.35), 1.0)
    }

    var downloadDirectoryURL: URL {
        URL(fileURLWithPath: (downloadDirectory as NSString).expandingTildeInPath, isDirectory: true)
    }

    /// Never pass an unchecked user template to yt-dlp.
    var safeFilenameTemplate: String {
        let t = filenameTemplate.trimmingCharacters(in: .whitespacesAndNewlines)
        let invalid = t.isEmpty
            || t.hasPrefix("-")
            || t.contains("/")
            || t.contains("\0")
            || t.count > 180
            || !t.contains("%(ext)s")
        return invalid ? Self.defaultTemplate : t
    }

    func resetToDefaults() {
        let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first?.path
            ?? NSHomeDirectory() + "/Downloads"
        downloadDirectory = downloads
        autoDownloadFromClipboard = false
        quality = .best
        embedThumbnail = true
        embedMetadata = true
        saveInfoJSON = false
        allowPlaylists = false
        playSoundOnComplete = true
        maxConcurrent = 2
        ytDlpPath = ""
        ffmpegPath = ""
        cookieSource = .none
        cookiesFile = ""
        filenameTemplate = Self.defaultTemplate
        autoRemux = true
        updateRepository = ""
        autoCheckUpdates = true
        autoInstallUpdates = false
        backdropTheme = .onyx
        windowOpacity = 0.78
    }
}
