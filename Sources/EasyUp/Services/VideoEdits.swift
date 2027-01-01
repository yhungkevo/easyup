import Foundation

// MARK: - Edit model

enum AspectPreset: String, CaseIterable, Identifiable {
    case original
    case portrait
    case square
    case portrait45
    case landscape

    var id: String { rawValue }

    var label: String {
        switch self {
        case .original: return "Original"
        case .portrait: return "9:16"
        case .square: return "1:1"
        case .portrait45: return "4:5"
        case .landscape: return "16:9"
        }
    }

    /// Width divided by height. Nil keeps the source aspect.
    var ratio: Double? {
        switch self {
        case .original: return nil
        case .portrait: return 9.0 / 16.0
        case .square: return 1.0
        case .portrait45: return 4.0 / 5.0
        case .landscape: return 16.0 / 9.0
        }
    }
}

enum FitMode: String, CaseIterable, Identifiable {
    case crop
    case blurPad
    case blackPad

    var id: String { rawValue }

    var label: String {
        switch self {
        case .crop: return "Crop"
        case .blurPad: return "Blur pad"
        case .blackPad: return "Black pad"
        }
    }
}

enum WatermarkCorner: String, CaseIterable, Identifiable {
    case topLeft
    case topRight
    case bottomLeft
    case bottomRight

    var id: String { rawValue }

    var label: String {
        switch self {
        case .topLeft: return "Top left"
        case .topRight: return "Top right"
        case .bottomLeft: return "Bottom left"
        case .bottomRight: return "Bottom right"
        }
    }
}

struct WatermarkEdit: Equatable {
    var enabled = false
    var corner: WatermarkCorner = .topLeft
    var widthFraction: Double = 0.20
    var heightFraction: Double = 0.12
    var marginFraction: Double = 0.02

    /// Area to remove, in source coordinates from 0 to 1.
    func normalizedRect() -> (x: Double, y: Double, w: Double, h: Double) {
        let w = min(max(widthFraction, 0.03), 0.9)
        let h = min(max(heightFraction, 0.03), 0.9)
        let m = min(max(marginFraction, 0.0), 0.2)
        var x = m
        var y = m
        switch corner {
        case .topLeft: x = m; y = m
        case .topRight: x = 1 - m - w; y = m
        case .bottomLeft: x = m; y = 1 - m - h
        case .bottomRight: x = 1 - m - w; y = 1 - m - h
        }
        x = min(max(x, 0), max(0, 1 - w))
        y = min(max(y, 0), max(0, 1 - h))
        return (x, y, w, h)
    }
}

struct VideoEdits: Equatable {
    var trimStart: Double = 0
    var trimEnd: Double?
    var cropLeft: Double = 0
    var cropRight: Double = 0
    var cropTop: Double = 0
    var cropBottom: Double = 0
    var aspect: AspectPreset = .original
    var fit: FitMode = .crop
    var hdrToSDR: Bool = false
    var audioGainDB: Double = 0
    var normalizeAudio: Bool = false
    var watermark = WatermarkEdit()

    var hasCrop: Bool {
        cropLeft > 0.001 || cropRight > 0.001 || cropTop > 0.001 || cropBottom > 0.001
    }
}

// MARK: - Geometry

struct EditGeometry: Equatable {
    var srcWidth: Int
    var srcHeight: Int
    var cropX: Int
    var cropY: Int
    var cropWidth: Int
    var cropHeight: Int
    var targetWidth: Int
    var targetHeight: Int
    var watermark: PixelRect?
    var hasCrop: Bool
}

enum VideoGeometry {
    static func clamp(_ value: Double, _ low: Double, _ high: Double) -> Double {
        min(max(value, low), high)
    }

    static func evenFloor(_ value: Int, minimum: Int = 2) -> Int {
        max(minimum, (value / 2) * 2)
    }

    static func evenFloorZero(_ value: Int) -> Int {
        max(0, (value / 2) * 2)
    }

    /// Computes crop, output size and watermark rectangles in pixels.
    static func compute(info: MediaInfo, edits: VideoEdits) -> EditGeometry {
        let srcW = max(2, info.width)
        let srcH = max(2, info.height)

        var left = clamp(edits.cropLeft, 0, 0.8)
        var right = clamp(edits.cropRight, 0, 0.8)
        if left + right > 0.85 {
            let factor = 0.85 / (left + right)
            left *= factor
            right *= factor
        }
        var top = clamp(edits.cropTop, 0, 0.8)
        var bottom = clamp(edits.cropBottom, 0, 0.8)
        if top + bottom > 0.85 {
            let factor = 0.85 / (top + bottom)
            top *= factor
            bottom *= factor
        }

        var cropW = min(evenFloor(Int(((1 - left - right) * Double(srcW)).rounded())), evenFloor(srcW))
        var cropH = min(evenFloor(Int(((1 - top - bottom) * Double(srcH)).rounded())), evenFloor(srcH))
        cropW = max(2, cropW)
        cropH = max(2, cropH)

        var cropX = evenFloorZero(Int((left * Double(srcW)).rounded()))
        var cropY = evenFloorZero(Int((top * Double(srcH)).rounded()))
        if cropX + cropW > srcW { cropX = max(0, evenFloorZero(srcW - cropW)) }
        if cropY + cropH > srcH { cropY = max(0, evenFloorZero(srcH - cropH)) }

        let actualCrop = cropX != 0 || cropY != 0 || cropW != evenFloor(srcW) || cropH != evenFloor(srcH)

        var targetW = cropW
        var targetH = cropH
        if let ratio = edits.aspect.ratio {
            let cropRatio = Double(cropW) / Double(cropH)
            if cropRatio > ratio {
                targetH = cropH
                targetW = evenFloor(Int((Double(cropH) * ratio).rounded()))
            } else {
                targetW = cropW
                targetH = evenFloor(Int((Double(cropW) / ratio).rounded()))
            }
            targetW = max(2, targetW)
            targetH = max(2, targetH)
        }

        var watermarkRect: PixelRect?
        if edits.watermark.enabled {
            let r = edits.watermark.normalizedRect()
            var x = Int((r.x * Double(srcW)).rounded())
            var y = Int((r.y * Double(srcH)).rounded())
            var w = Int((r.w * Double(srcW)).rounded())
            var h = Int((r.h * Double(srcH)).rounded())
            x = max(1, min(x, srcW - 2))
            y = max(1, min(y, srcH - 2))
            w = max(2, min(w, srcW - x - 1))
            h = max(2, min(h, srcH - y - 1))
            watermarkRect = PixelRect(x: x, y: y, width: w, height: h)
        }

        return EditGeometry(
            srcWidth: srcW,
            srcHeight: srcH,
            cropX: cropX,
            cropY: cropY,
            cropWidth: cropW,
            cropHeight: cropH,
            targetWidth: targetW,
            targetHeight: targetH,
            watermark: watermarkRect,
            hasCrop: actualCrop
        )
    }
}

// MARK: - Export

struct ExportPlan: Equatable {
    let arguments: [String]
    let outputDuration: Double
    let geometry: EditGeometry
    let reencodesVideo: Bool
}

enum VideoEditor {
    static func posix(_ value: Double, digits: Int = 3) -> String {
        String(format: "%.\(digits)f", locale: Locale(identifier: "en_US_POSIX"), value)
    }

    static func uniqueOutputURL(for source: URL) -> URL {
        let dir = source.deletingLastPathComponent()
        let base = source.deletingPathExtension().lastPathComponent
        var candidate = dir.appendingPathComponent("\(base) (edited).mp4")
        var index = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = dir.appendingPathComponent("\(base) (edited \(index)).mp4")
            index += 1
        }
        return candidate
    }

    /// Builds the ffmpeg command for the chosen edits. Pure function, easy to test.
    static func buildPlan(source: URL, output: URL, info: MediaInfo, edits: VideoEdits) -> ExportPlan {
        let geometry = VideoGeometry.compute(info: info, edits: edits)
        let fullEnd = info.duration > 0 ? info.duration : (edits.trimEnd ?? 0)
        let trimStart = edits.trimStart <= 0.05 ? 0 : min(edits.trimStart, max(0, fullEnd - 0.2))
        let trimEnd = min(edits.trimEnd ?? fullEnd, fullEnd)
        let isTrimming = trimStart > 0.001 || trimEnd < fullEnd - 0.05
        let clipDuration = max(0.2, trimEnd - trimStart)

        let tonemap = edits.hdrToSDR && info.isHDR
        let aspectChanged = edits.aspect.ratio != nil
        let blurPad = aspectChanged && edits.fit == .blurPad
        let needsVideoFilter = geometry.hasCrop || aspectChanged || edits.watermark.enabled || tonemap

        // Video chain, up to (but not including) the aspect fit.
        var videoChain: [String] = []
        if let wm = geometry.watermark {
            videoChain.append("delogo=x=\(wm.x):y=\(wm.y):w=\(wm.width):h=\(wm.height)")
        }
        if geometry.hasCrop {
            videoChain.append("crop=\(geometry.cropWidth):\(geometry.cropHeight):\(geometry.cropX):\(geometry.cropY)")
        }
        if tonemap {
            videoChain.append(FilterChains.hdrToSDR)
        }
        if aspectChanged && !blurPad {
            switch edits.fit {
            case .crop:
                videoChain.append("scale=\(geometry.targetWidth):\(geometry.targetHeight):force_original_aspect_ratio=increase")
                videoChain.append("crop=\(geometry.targetWidth):\(geometry.targetHeight)")
                videoChain.append("setsar=1")
            case .blackPad:
                videoChain.append("scale=\(geometry.targetWidth):\(geometry.targetHeight):force_original_aspect_ratio=decrease")
                videoChain.append("pad=\(geometry.targetWidth):\(geometry.targetHeight):(ow-iw)/2:(oh-ih)/2:black")
                videoChain.append("setsar=1")
            case .blurPad:
                break
            }
        }
        if needsVideoFilter && !tonemap {
            videoChain.append("format=yuv420p")
        }

        let reencodeVideo = needsVideoFilter || isTrimming
        let audioCodecOK = info.audioCodec.map { ["aac", "mp3"].contains($0) } ?? true
        let audioNeedsEncode = isTrimming || abs(edits.audioGainDB) > 0.01 || edits.normalizeAudio || !audioCodecOK

        var audioChain: [String] = []
        if edits.normalizeAudio { audioChain.append("loudnorm=I=-14:TP=-1.5:LRA=11") }
        if abs(edits.audioGainDB) > 0.01 { audioChain.append("volume=\(posix(edits.audioGainDB, digits: 2))dB") }

        var args: [String] = ["-y", "-hide_banner", "-nostats", "-loglevel", "error", "-progress", "pipe:1", "-nostdin"]
        if trimStart > 0 { args += ["-ss", posix(trimStart)] }
        if isTrimming { args += ["-t", posix(clipDuration)] }
        args += ["-i", source.path]

        if blurPad {
            let prefix = videoChain.isEmpty ? "" : videoChain.joined(separator: ",") + ","
            let w = geometry.targetWidth
            let h = geometry.targetHeight
            var graph = "[0:v]\(prefix)split=2[bgsrc][fgsrc];"
            graph += "[bgsrc]scale=\(w):\(h):force_original_aspect_ratio=increase,crop=\(w):\(h),boxblur=luma_radius=24:luma_power=2[bg];"
            graph += "[fgsrc]scale=\(w):\(h):force_original_aspect_ratio=decrease[fg];"
            graph += "[bg][fg]overlay=(W-w)/2:(H-h)/2:shortest=1,setsar=1,format=yuv420p[vout]"
            if info.hasAudio && audioNeedsEncode {
                let chain = audioChain.isEmpty ? "anull" : audioChain.joined(separator: ",")
                graph += ";[0:a]\(chain)[aout]"
                args += ["-filter_complex", graph, "-map", "[vout]", "-map", "[aout]"]
            } else {
                args += ["-filter_complex", graph, "-map", "[vout]"]
                if info.hasAudio { args += ["-map", "0:a:0"] }
            }
        } else {
            if reencodeVideo {
                args += ["-vf", videoChain.isEmpty ? "format=yuv420p" : videoChain.joined(separator: ",")]
            }
            args += ["-map", "0:V:0"]
            if info.hasAudio { args += ["-map", "0:a:0"] }
            if info.hasAudio && audioNeedsEncode {
                args += ["-af", audioChain.isEmpty ? "anull" : audioChain.joined(separator: ",")]
            }
        }

        args += ["-map_metadata", "0", "-sn", "-dn"]

        if reencodeVideo {
            args += ["-c:v", "libx264", "-preset", "veryfast", "-crf", "19", "-pix_fmt", "yuv420p"]
            if tonemap { args += ["-color_primaries", "bt709", "-color_trc", "bt709", "-colorspace", "bt709"] }
        } else {
            args += ["-c:v", "copy"]
        }

        if info.hasAudio {
            if audioNeedsEncode {
                args += ["-c:a", "aac", "-b:a", "192k"]
            } else {
                args += ["-c:a", "copy"]
            }
        }

        args += ["-movflags", "+faststart", "-f", "mp4", output.path]
        return ExportPlan(arguments: args, outputDuration: clipDuration, geometry: geometry, reencodesVideo: reencodeVideo)
    }

    /// Renders the edits to a new MP4. The source file is never changed.
    static func export(source: URL,
                       output: URL,
                       info: MediaInfo,
                       edits: VideoEdits,
                       ffmpeg: URL,
                       onProgress: (@Sendable (Double) -> Void)? = nil,
                       onSpawn: (@Sendable (Process) -> Void)? = nil) async -> Result<URL, MediaToolError> {
        let plan = buildPlan(source: source, output: output, info: info, edits: edits)
        let result = await FFmpegRunner.run(
            executable: ffmpeg,
            arguments: plan.arguments,
            totalDuration: plan.outputDuration,
            qualityOfService: .userInitiated,
            onProgress: onProgress,
            onSpawn: onSpawn
        )
        guard result.status == 0, FileManager.default.fileExists(atPath: output.path) else {
            try? FileManager.default.removeItem(at: output)
            let detail = result.log.split(separator: "\n").last.map(String.init)
                ?? "ffmpeg stopped with code \(result.status)"
            return .failure(MediaToolError(message: detail))
        }
        return .success(output)
    }
}
