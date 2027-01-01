import AppKit
import Foundation

/// Watches the pasteboard while Copy & Download is on.
/// Only a new copy triggers the callback; turning the watcher on does not
/// download whatever is already on the pasteboard.
@MainActor
final class ClipboardWatcher {
    private let pasteboard = NSPasteboard.general
    private var timer: Timer?
    private var lastChangeCount: Int = 0

    var onURL: ((URL) -> Void)?

    init() {
        lastChangeCount = pasteboard.changeCount
    }

    func setEnabled(_ enabled: Bool) {
        timer?.invalidate()
        timer = nil
        lastChangeCount = pasteboard.changeCount
        guard enabled else { return }

        let timer = Timer(timeInterval: 0.6, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.poll() }
        }
        // Let macOS group this timer with other work to save power.
        timer.tolerance = 0.15
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func poll() {
        guard pasteboard.changeCount != lastChangeCount else { return }
        lastChangeCount = pasteboard.changeCount
        guard let text = pasteboard.string(forType: .string),
              let url = URLParser.firstURL(in: text) else { return }
        onURL?(url)
    }
}
