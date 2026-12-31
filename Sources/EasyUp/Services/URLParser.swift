import Foundation

/// Finds and validates links. Only http and https links are accepted.
enum URLParser {
    static func firstURL(in text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 4096 else { return nil }

        if let direct = validate(trimmed) { return direct }

        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else {
            return nil
        }
        let ns = trimmed as NSString
        let matches = detector.matches(in: trimmed, options: [], range: NSRange(location: 0, length: ns.length))
        for match in matches {
            if let url = match.url, let valid = validate(url.absoluteString) { return valid }
        }
        return nil
    }

    static func validate(_ string: String) -> URL? {
        let s = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let parts = URLComponents(string: s) else { return nil }
        guard let scheme = parts.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return nil }
        guard let host = parts.host, !host.isEmpty else { return nil }
        return parts.url
    }
}
