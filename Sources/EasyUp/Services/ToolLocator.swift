import Foundation

enum Tool: String {
    case ytDlp
    case ffmpeg
    case ffprobe

    var bundledName: String {
        switch self {
        case .ytDlp: return "yt-dlp"
        case .ffmpeg: return "ffmpeg"
        case .ffprobe: return "ffprobe"
        }
    }

    var binaryName: String {
        switch self {
        case .ytDlp: return "yt-dlp"
        case .ffmpeg: return "ffmpeg"
        case .ffprobe: return "ffprobe"
        }
    }
}

struct ToolInfo: Equatable {
    var url: URL?
    var version: String?
}

struct ToolStatus: Equatable {
    var ytDlp = ToolInfo()
    var ffmpeg = ToolInfo()
    var ffprobe = ToolInfo()

    var ytDlpFound: Bool { ytDlp.url != nil }
    var ffmpegFound: Bool { ffmpeg.url != nil }
    var ffprobeFound: Bool { ffprobe.url != nil }
    var isReady: Bool { ytDlpFound && ffmpegFound && ffprobeFound }

    var label: String {
        if !ytDlpFound { return "yt-dlp missing" }
        if !ffmpegFound { return "ffmpeg missing" }
        if !ffprobeFound { return "ffprobe missing" }
        return "Tools ready"
    }
}

/// Finds bundled or installed tools. Paths are always checked before use.
enum ToolLocator {
    static func bundledURL(for tool: Tool) -> URL? {
        guard let dir = Bundle.main.resourceURL else { return nil }
        let url = dir.appendingPathComponent(tool.bundledName)
        return FileManager.default.isExecutableFile(atPath: url.path) ? url : nil
    }

    static func locate(_ tool: Tool, customPath: String = "") -> URL? {
        let custom = customPath.trimmingCharacters(in: .whitespacesAndNewlines)
        if !custom.isEmpty {
            let expanded = (custom as NSString).expandingTildeInPath
            guard FileManager.default.isExecutableFile(atPath: expanded) else { return nil }
            return URL(fileURLWithPath: expanded)
        }

        if let bundled = bundledURL(for: tool) { return bundled }

        // Prefer the siblings of a found ffmpeg (for example a custom build).
        if tool == .ffprobe, let ffmpeg = bundledURL(for: .ffmpeg) ?? locateInStandardPaths(.ffmpeg) {
            let sibling = ffmpeg.deletingLastPathComponent().appendingPathComponent("ffprobe")
            if FileManager.default.isExecutableFile(atPath: sibling.path) { return sibling }
        }
        return locateInStandardPaths(tool)
    }

    private static func locateInStandardPaths(_ tool: Tool) -> URL? {
        let dirs = ["/opt/homebrew/bin", "/usr/local/bin", "/opt/local/bin", "/usr/bin"]
        for dir in dirs {
            let path = dir + "/" + tool.binaryName
            if FileManager.default.isExecutableFile(atPath: path) {
                return URL(fileURLWithPath: path)
            }
        }
        return nil
    }

    /// A clean environment for child processes. The app starts from Finder,
    /// so PATH must be set explicitly to let yt-dlp find node and ffmpeg.
    static func environment(ffmpeg: URL?) -> [String: String] {
        var env = ProcessInfo.processInfo.environment
        var paths = ["/opt/homebrew/bin", "/usr/local/bin", "/opt/local/bin", "/usr/bin", "/bin", "/usr/sbin", "/sbin"]
        if let binDir = ffmpeg?.deletingLastPathComponent().path, !paths.contains(binDir) {
            paths.insert(binDir, at: 0)
        }
        env["PATH"] = paths.joined(separator: ":")
        env["LC_ALL"] = "en_US.UTF-8"
        env["LANG"] = "en_US.UTF-8"
        env["PYTHONIOENCODING"] = "utf-8"
        return env
    }
}

/// Reads the version of a tool without blocking the main thread.
enum ToolProbe {
    static func version(of executable: URL?) async -> String? {
        guard let executable else { return nil }
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                let process = Process()
                process.executableURL = executable
                process.qualityOfService = .utility
                let name = executable.lastPathComponent.lowercased()
                let needsSingleDash = name.contains("ffmpeg") || name.contains("ffprobe")
                process.arguments = [needsSingleDash ? "-version" : "--version"]
                let pipe = Pipe()
                process.standardOutput = pipe
                process.standardError = FileHandle.nullDevice
                process.standardInput = FileHandle.nullDevice
                do {
                    try process.run()
                    try? pipe.fileHandleForWriting.close()
                } catch {
                    continuation.resume(returning: nil)
                    return
                }
                // Read while the tool runs so a large output cannot block it.
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                let text = String(decoding: data, as: UTF8.self)
                let firstLine = text.split(whereSeparator: { $0.isNewline }).first.map(String.init) ?? ""
                continuation.resume(returning: parse(firstLine))
            }
        }
    }

    private static func parse(_ line: String) -> String? {
        let t = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return nil }
        if t.hasPrefix("ffmpeg version ") || t.hasPrefix("ffprobe version ") {
            return t.split(separator: " ").dropFirst(2).first.map(String.init)
        }
        return t.split(separator: " ").first.map(String.init)
    }
}
