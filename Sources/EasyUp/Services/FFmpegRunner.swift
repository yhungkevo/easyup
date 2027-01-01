import Foundation

struct MediaToolError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

/// Runs ffmpeg and ffprobe processes and reads their output. No shell is used.
enum FFmpegRunner {
    struct RunResult {
        let status: Int32
        let log: String
    }

    struct CaptureResult {
        let status: Int32
        let stdout: String
        let stderr: String
    }

    /// Runs ffmpeg with `-progress pipe:1` style output. Progress lines
    /// (out_time_us / out_time_ms) become a 0...1 fraction of totalDuration.
    static func run(executable: URL,
                    arguments: [String],
                    totalDuration: Double?,
                    qualityOfService: QualityOfService = .utility,
                    onProgress: (@Sendable (Double) -> Void)? = nil,
                    onSpawn: (@Sendable (Process) -> Void)? = nil) async -> RunResult {
        await withCheckedContinuation { continuation in
            let process = Process()
            process.executableURL = executable
            process.arguments = arguments
            process.qualityOfService = qualityOfService
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = pipe
            process.standardInput = FileHandle.nullDevice
            let exited = DispatchSemaphore(value: 0)
            process.terminationHandler = { _ in exited.signal() }

            do {
                try process.run()
            } catch {
                continuation.resume(returning: RunResult(
                    status: -1,
                    log: "Could not start \(executable.lastPathComponent): \(error.localizedDescription)"
                ))
                return
            }
            onSpawn?(process)
            try? pipe.fileHandleForWriting.close()
            let reader = pipe.fileHandleForReading

            DispatchQueue.global(qos: .userInitiated).async {
                var buffer = Data()
                var log = ""
                let progressKeys = ["frame=", "fps=", "out_time=", "speed=", "progress=", "bitrate=",
                                    "total_size=", "stream_0_0_q=", "dup_frames=", "drop_frames="]

                func handle(_ rawLine: String) {
                    let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
                    if line.isEmpty { return }

                    if line.hasPrefix("out_time_us=") || line.hasPrefix("out_time_ms=") {
                        let value = line.split(separator: "=", maxSplits: 1).last.map(String.init) ?? ""
                        if let micros = Double(value), let total = totalDuration, total > 0 {
                            let fraction = min(max((micros / 1_000_000.0) / total, 0), 1)
                            onProgress?(fraction)
                        }
                        return
                    }
                    if progressKeys.contains(where: { line.hasPrefix($0) }) { return }

                    log += line + "\n"
                    if log.count > 6000 { log = String(log.suffix(4000)) }
                }

                while true {
                    let chunk: Data
                    do {
                        chunk = try reader.read(upToCount: 8192) ?? Data()
                    } catch {
                        break
                    }
                    if chunk.isEmpty { break }
                    buffer.append(chunk)
                    while let newline = buffer.firstIndex(of: 0x0A) {
                        let lineData = buffer.subdata(in: buffer.startIndex..<newline)
                        buffer.removeSubrange(buffer.startIndex...newline)
                        handle(String(decoding: lineData, as: UTF8.self))
                    }
                }
                if !buffer.isEmpty { handle(String(decoding: buffer, as: UTF8.self)) }

                exited.wait()
                continuation.resume(returning: RunResult(
                    status: process.terminationStatus,
                    log: log.trimmingCharacters(in: .whitespacesAndNewlines)
                ))
            }
        }
    }

    /// Runs a tool and captures stdout and stderr. Used for ffprobe JSON.
    static func capture(executable: URL, arguments: [String]) async -> CaptureResult {
        await withCheckedContinuation { continuation in
            let process = Process()
            process.executableURL = executable
            process.arguments = arguments
            process.qualityOfService = .utility
            let outPipe = Pipe()
            let errPipe = Pipe()
            process.standardOutput = outPipe
            process.standardError = errPipe
            process.standardInput = FileHandle.nullDevice
            let exited = DispatchSemaphore(value: 0)
            process.terminationHandler = { _ in exited.signal() }

            do {
                try process.run()
            } catch {
                continuation.resume(returning: CaptureResult(status: -1, stdout: "", stderr: error.localizedDescription))
                return
            }
            try? outPipe.fileHandleForWriting.close()
            try? errPipe.fileHandleForWriting.close()

            DispatchQueue.global(qos: .userInitiated).async {
                var outData = Data()
                var errData = Data()
                let group = DispatchGroup()
                group.enter()
                DispatchQueue.global(qos: .utility).async {
                    outData = outPipe.fileHandleForReading.readDataToEndOfFile()
                    group.leave()
                }
                group.enter()
                DispatchQueue.global(qos: .utility).async {
                    errData = errPipe.fileHandleForReading.readDataToEndOfFile()
                    group.leave()
                }
                group.wait()
                exited.wait()
                continuation.resume(returning: CaptureResult(
                    status: process.terminationStatus,
                    stdout: String(decoding: outData, as: UTF8.self),
                    stderr: String(decoding: errData, as: UTF8.self)
                ))
            }
        }
    }
}
