import Foundation

/// Facts about a video file, read with ffprobe.
struct MediaInfo: Equatable {
    var duration: Double
    var width: Int            // display width, after rotation is applied
    var height: Int           // display height, after rotation is applied
    var rotation: Int
    var videoCodec: String
    var audioCodec: String?
    var pixelFormat: String
    var formatName: String
    var isHDR: Bool
    var hdrKind: String?
    var fps: Double
    var fileExtension: String

    var hasAudio: Bool { audioCodec != nil }

    var is8Bit: Bool {
        let p = pixelFormat.lowercased()
        let tenBitHints = ["10", "12", "16", "9le", "9be", "p010", "p016"]
        return !tenBitHints.contains(where: { p.contains($0) })
    }

    var hdrLabel: String {
        if isHDR { return hdrKind ?? "HDR" }
        return "SDR"
    }
}

/// Shared ffmpeg filter chains.
enum FilterChains {
    /// Converts PQ/HLG HDR to SDR BT.709 with zscale + tonemap (hable).
    static let hdrToSDR = "zscale=t=linear:npl=100,format=gbrpf32le,zscale=p=bt709,tonemap=tonemap=hable:desat=0,zscale=t=bt709:m=bt709:r=tv,format=yuv420p"
}

enum MediaProbe {
    static func probe(file: URL, ffprobe: URL) async -> MediaInfo? {
        let result = await FFmpegRunner.capture(executable: ffprobe, arguments: [
            "-v", "error", "-print_format", "json", "-show_format", "-show_streams", file.path
        ])
        guard result.status == 0, let data = result.stdout.data(using: .utf8) else { return nil }
        return parse(jsonData: data, fileExtension: file.pathExtension)
    }

    /// Parses ffprobe JSON. Kept separate so it can be tested without ffprobe.
    static func parse(jsonData: Data, fileExtension: String) -> MediaInfo? {
        guard let root = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any] else { return nil }
        let format = root["format"] as? [String: Any] ?? [:]
        let streams = root["streams"] as? [[String: Any]] ?? []

        guard let video = streams.first(where: { ($0["codec_type"] as? String) == "video" && !isAttachedPicture($0) }) else {
            return nil
        }
        let audio = streams.first(where: { ($0["codec_type"] as? String) == "audio" })

        let formatName = format["format_name"] as? String ?? ""
        var duration = number(format["duration"]) ?? 0
        if duration <= 0 { duration = number(video["duration"]) ?? 0 }

        let codedWidth = max(0, Int(number(video["width"]) ?? 0))
        let codedHeight = max(0, Int(number(video["height"]) ?? 0))
        let sideData = video["side_data_list"] as? [[String: Any]] ?? []
        let tags = video["tags"] as? [String: Any] ?? [:]

        var rotation = 0
        for item in sideData {
            if let value = number(item["rotation"]) { rotation = Int(value.rounded()) }
        }
        if rotation == 0, let value = number(tags["rotate"]) { rotation = Int(value.rounded()) }
        let swapped = abs(rotation) % 180 == 90
        let displayWidth = swapped ? codedHeight : codedWidth
        let displayHeight = swapped ? codedWidth : codedHeight

        let transfer = (video["color_transfer"] as? String ?? "").lowercased()
        let primaries = (video["color_primaries"] as? String ?? "").lowercased()
        let codecTag = (video["codec_tag_string"] as? String ?? "").lowercased()
        let pixelFormat = video["pix_fmt"] as? String ?? ""
        let codec = (video["codec_name"] as? String ?? "").lowercased()
        let pixel = pixelFormat.lowercased()
        let is10Bit = ["10", "12", "p010", "p016", "9le", "9be"].contains(where: { pixel.contains($0) })

        var hdrKind: String?
        if transfer == "smpte2084" { hdrKind = "HDR10" }
        if transfer == "arib-std-b67" { hdrKind = "HLG" }
        for item in sideData {
            let type = (item["side_data_type"] as? String ?? "").lowercased()
            if type.contains("mastering display") || type.contains("content light") { hdrKind = hdrKind ?? "HDR" }
            if type.contains("dovi") || type.contains("dolby vision") { hdrKind = "Dolby Vision" }
        }
        if ["dvh1", "dvhe", "dav1"].contains(codecTag) { hdrKind = "Dolby Vision" }
        if hdrKind == nil && is10Bit && primaries == "bt2020" { hdrKind = "HDR" }
        let isHDR = hdrKind != nil

        return MediaInfo(
            duration: duration,
            width: displayWidth,
            height: displayHeight,
            rotation: rotation,
            videoCodec: codec,
            audioCodec: (audio?["codec_name"] as? String)?.lowercased(),
            pixelFormat: pixelFormat,
            formatName: formatName,
            isHDR: isHDR,
            hdrKind: hdrKind,
            fps: parseFraction(video["avg_frame_rate"] as? String) ?? parseFraction(video["r_frame_rate"] as? String) ?? 30,
            fileExtension: fileExtension
        )
    }

    private static func isAttachedPicture(_ stream: [String: Any]) -> Bool {
        if let disposition = stream["disposition"] as? [String: Any], let value = number(disposition["attached_pic"]), value != 0 {
            return true
        }
        return false
    }

    private static func number(_ value: Any?) -> Double? {
        if let n = value as? NSNumber { return n.doubleValue }
        if let s = value as? String { return Double(s) }
        return nil
    }

    private static func parseFraction(_ text: String?) -> Double? {
        guard let text else { return nil }
        let parts = text.split(separator: "/")
        if parts.count == 2, let a = Double(parts[0]), let b = Double(parts[1]), b > 0 { return a / b }
        return Double(text)
    }
}

// MARK: - Auto remux

struct PixelRect: Equatable {
    var x: Int
    var y: Int
    var width: Int
    var height: Int
}

enum FixAction: Equatable {
    case none
    case remuxCopy
    case transcode(hdr: Bool)
    case skip(String)
}

/// Decides how to turn a finished download into a broadly compatible MP4, and runs the fix.
enum MediaFixer {
    static func plan(for info: MediaInfo) -> FixAction {
        guard info.width > 0, info.height > 0 else {
            return .skip("No video stream was found in this file.")
        }
        let ext = info.fileExtension.lowercased()
        let containerOK = ["mp4", "m4v", "mov"].contains(ext) && info.formatName.contains("mp4")
        let videoOK = ["h264", "hevc"].contains(info.videoCodec)
        let audioOK = info.audioCodec == nil || ["aac", "mp3"].contains(info.audioCodec ?? "")
        let cleanSDR = info.is8Bit && !info.isHDR

        if containerOK && videoOK && audioOK && cleanSDR { return .none }
        if videoOK && audioOK && cleanSDR { return .remuxCopy }
        return .transcode(hdr: info.isHDR)
    }

    /// Repairs the file in place and returns the final playable MP4 URL.
    static func fix(source: URL,
                    info: MediaInfo,
                    action: FixAction,
                    ffmpeg: URL,
                    onProgress: (@Sendable (Double) -> Void)? = nil,
                    onSpawn: (@Sendable (Process) -> Void)? = nil) async -> Result<URL, MediaToolError> {
        let fm = FileManager.default
        let dir = source.deletingLastPathComponent()
        let sourceExt = source.pathExtension.lowercased()

        let finalURL: URL
        if sourceExt == "mp4" {
            finalURL = source
        } else {
            var candidate = source.deletingPathExtension().appendingPathExtension("mp4")
            var index = 2
            while fm.fileExists(atPath: candidate.path) {
                let base = source.deletingPathExtension().lastPathComponent
                candidate = dir.appendingPathComponent("\(base) \(index).mp4")
                index += 1
            }
            finalURL = candidate
        }

        let tempURL = dir.appendingPathComponent(".easyup-\(UUID().uuidString).mp4")
        let baseArgs = ["-y", "-hide_banner", "-nostats", "-loglevel", "error", "-progress", "pipe:1", "-nostdin", "-i", source.path]

        var args: [String]
        switch action {
        case .none, .skip:
            return .success(source)
        case .remuxCopy:
            args = baseArgs + [
                "-map", "0:V:0", "-map", "0:a:0?", "-map_metadata", "0", "-sn", "-dn",
                "-c", "copy"
            ]
            if info.videoCodec == "hevc" { args += ["-tag:v", "hvc1"] }
            args += ["-movflags", "+faststart", "-f", "mp4", tempURL.path]
        case .transcode(let hdr):
            let videoFilter = hdr ? FilterChains.hdrToSDR : "format=yuv420p"
            args = baseArgs + [
                "-map", "0:V:0", "-map", "0:a:0?", "-map_metadata", "0", "-sn", "-dn",
                "-vf", videoFilter,
                "-c:v", "libx264", "-preset", "veryfast", "-crf", "20", "-pix_fmt", "yuv420p"
            ]
            if hdr { args += ["-color_primaries", "bt709", "-color_trc", "bt709", "-colorspace", "bt709"] }
            args += ["-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart", "-f", "mp4", tempURL.path]
        }

        let result = await FFmpegRunner.run(executable: ffmpeg, arguments: args, totalDuration: max(info.duration, 0.1), onProgress: onProgress, onSpawn: onSpawn)
        guard result.status == 0, fm.fileExists(atPath: tempURL.path) else {
            try? fm.removeItem(at: tempURL)
            let detail = result.log.split(separator: "\n").last.map(String.init) ?? "ffmpeg stopped with code \(result.status)"
            return .failure(MediaToolError(message: detail))
        }

        // Swap the fixed file into place. The old file goes to the Trash.
        if finalURL == source {
            let backup = dir.appendingPathComponent(".easyup-\(UUID().uuidString).bak")
            do {
                try fm.moveItem(at: source, to: backup)
                do {
                    try fm.moveItem(at: tempURL, to: finalURL)
                } catch {
                    try? fm.moveItem(at: backup, to: source)
                    throw error
                }
                try? fm.trashItem(at: backup, resultingItemURL: nil)
            } catch {
                try? fm.removeItem(at: tempURL)
                return .failure(MediaToolError(message: "Could not replace the original file: \(error.localizedDescription)"))
            }
        } else {
            do {
                try fm.moveItem(at: tempURL, to: finalURL)
            } catch {
                try? fm.removeItem(at: tempURL)
                return .failure(MediaToolError(message: "Could not save the fixed MP4: \(error.localizedDescription)"))
            }
            try? fm.trashItem(at: source, resultingItemURL: nil)
        }
        return .success(finalURL)
    }
}
