import Foundation
import SwiftUI

/// Where a download is in its life cycle.
enum DownloadStatus: Equatable {
    case queued
    case preparing
    case downloading
    case processing
    case optimizing
    case completed
    case failed(String)
    case cancelled

    var isActive: Bool {
        switch self {
        case .queued, .preparing, .downloading, .processing, .optimizing: return true
        case .completed, .failed, .cancelled: return false
        }
    }

    var isFinished: Bool { !isActive }

    var isFailed: Bool {
        if case .failed = self { return true }
        return false
    }
}

/// One row in the queue. This is a value type so SwiftUI can diff rows cheaply.
struct DownloadItem: Identifiable, Equatable {
    let id: UUID
    let url: URL
    let host: String
    var title: String = ""
    var uploader: String?
    var status: DownloadStatus = .queued
    var progress: Double = 0
    var speed: Double?
    var eta: Int?
    var downloadedBytes: Int64?
    var totalBytes: Int64?
    var filePath: String?
    var errorMessage: String?
    var note: String?
    let addedAt: Date
    var finishedAt: Date?

    init(url: URL) {
        self.id = UUID()
        self.url = url
        self.host = (url.host ?? "").lowercased()
        self.addedAt = Date()
    }

    var source: SourceInfo { SourceInfo.forHost(host) }

    var displayTitle: String {
        if !title.isEmpty { return title }
        switch status {
        case .queued: return "Waiting…"
        case .failed, .cancelled: return "\(source.name) link"
        default: return "Fetching video info…"
        }
    }
}

/// Visual identity for the site a link belongs to.
struct SourceInfo {
    let name: String
    let symbol: String
    let color: Color
    let color2: Color

    static func forHost(_ rawHost: String) -> SourceInfo {
        let h = rawHost.lowercased().replacingOccurrences(of: "www.", with: "")
        func matches(_ suffix: String) -> Bool { h == suffix || h.hasSuffix("." + suffix) }

        if matches("youtu.be") || matches("youtube.com") {
            return SourceInfo(name: "YouTube", symbol: "play.fill",
                              color: Color(hex: 0xFF5468), color2: Color(hex: 0xC81E36))
        }
        if matches("instagram.com") || matches("instagr.am") {
            return SourceInfo(name: "Instagram", symbol: "camera.fill",
                              color: Color(hex: 0xF0609F), color2: Color(hex: 0xAE4BE2))
        }
        if matches("tiktok.com") {
            return SourceInfo(name: "TikTok", symbol: "music.note",
                              color: Color(hex: 0x24DDE6), color2: Color(hex: 0x0E86B8))
        }
        if matches("x.com") || matches("twitter.com") {
            return SourceInfo(name: "X", symbol: "at",
                              color: Color(hex: 0xB7C1D6), color2: Color(hex: 0x606A83))
        }
        if matches("vimeo.com") {
            return SourceInfo(name: "Vimeo", symbol: "v.circle.fill",
                              color: Color(hex: 0x3FCBFF), color2: Color(hex: 0x1B76DE))
        }
        if matches("twitch.tv") {
            return SourceInfo(name: "Twitch", symbol: "message.fill",
                              color: Color(hex: 0xAA74FF), color2: Color(hex: 0x6736DB))
        }
        if matches("reddit.com") || matches("redd.it") {
            return SourceInfo(name: "Reddit", symbol: "bubble.left.and.bubble.right.fill",
                              color: Color(hex: 0xFF7C48), color2: Color(hex: 0xDB3C1D))
        }
        return SourceInfo(name: "Link", symbol: "arrow.down",
                          color: Color(hex: 0x5BA9FF), color2: Color(hex: 0x3C5AFF))
    }
}
