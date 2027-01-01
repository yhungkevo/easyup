import SwiftUI

struct SettingsToolsSection: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var settings: AppSettings

    @State private var testResult: String?

    var body: some View {
        SettingsSection(title: "Tools & Cookies", icon: "wrench.and.screwdriver", tint: Luxury.gold) {
            SettingRow(title: "yt-dlp", subtitle: toolCaption(for: model.toolStatus.ytDlp)) {
                pathField(text: $settings.ytDlpPath, placeholder: model.toolStatus.ytDlp.url?.path ?? "Auto")
            }
            RowDivider()
            SettingRow(title: "ffmpeg", subtitle: toolCaption(for: model.toolStatus.ffmpeg)) {
                pathField(text: $settings.ffmpegPath, placeholder: model.toolStatus.ffmpeg.url?.path ?? "Auto")
            }
            RowDivider()
            SettingRow(title: "ffprobe", subtitle: toolCaption(for: model.toolStatus.ffprobe)) {
                Text(model.toolStatus.ffprobe.url?.path ?? "Not found")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: 230, alignment: .trailing)
                    .help("ffprobe is found next to ffmpeg, or in the app bundle.")
            }
            RowDivider()
            SettingRow(
                title: "Cookies",
                subtitle: "Needed for private, age-restricted or login-only videos. Read cookies from a browser or from a cookies.txt file."
            ) {
                cookieMenu
            }
            if settings.cookieSource == .file {
                RowDivider()
                SettingRow(title: "Cookies file", subtitle: cookiesFileCaption) {
                    Button("Choose…") { chooseCookiesFile() }
                        .buttonStyle(SecondaryButtonStyle())
                }
            }
            RowDivider()
            SettingRow(title: "Tool check", subtitle: versionSummary) {
                HStack(spacing: 10) {
                    if let testResult {
                        Text(testResult)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(Color(hex: 0x73C993))
                    }
                    Button("Test tools") { runTest() }
                        .buttonStyle(SecondaryButtonStyle())
                }
            }
        }
    }

    // MARK: - Controls

    private var cookieMenu: some View {
        Menu {
            ForEach(CookieSource.allCases) { source in
                Button {
                    settings.cookieSource = source
                } label: {
                    if settings.cookieSource == source {
                        Label(source.label, systemImage: "checkmark")
                    } else {
                        Text(source.label)
                    }
                }
            }
        } label: {
            HStack(spacing: 7) {
                Text(settings.cookieSource.label)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.92))
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.45))
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.white.opacity(0.06)))
            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color.white.opacity(0.10), lineWidth: 0.8))
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("Cookies source, \(settings.cookieSource.label)")
    }

    private func pathField(text: Binding<String>, placeholder: String) -> some View {
        HStack(spacing: 8) {
            TextField(placeholder, text: text)
                .textFieldStyle(.plain)
                .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.9))
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .frame(width: 220)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.black.opacity(0.26)))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color.white.opacity(0.10), lineWidth: 0.8))
                .help("Leave empty to find the tool automatically, or enter the full path to the tool.")
            if !text.wrappedValue.isEmpty {
                Button("Auto") { text.wrappedValue = "" }
                    .buttonStyle(SecondaryButtonStyle())
                    .help("Clear the custom path and use the automatic lookup")
            }
        }
    }

    // MARK: - Text

    private var versionSummary: String {
        let yt = model.toolStatus.ytDlp.version.map { "yt-dlp \($0)" } ?? "yt-dlp —"
        let ff = model.toolStatus.ffmpeg.version.map { "ffmpeg \($0)" } ?? "ffmpeg —"
        let probe = model.toolStatus.ffprobe.version.map { "ffprobe \($0)" } ?? "ffprobe —"
        return "\(yt) · \(ff) · \(probe)"
    }

    private func toolCaption(for info: ToolInfo) -> String {
        guard let url = info.url else {
            return "Not found. Install it, or enter the full path to the tool."
        }
        let resourcePath = Bundle.main.resourceURL?.path ?? ""
        let bundled = !resourcePath.isEmpty && url.path.hasPrefix(resourcePath)
        let version = info.version.map { "v\($0)" } ?? ""
        if bundled {
            return version.isEmpty ? "Using the bundled copy." : "Using the bundled copy (\(version))."
        }
        return version.isEmpty ? "Using \(url.path)" : "Using \(version) at \(url.path)"
    }

    private var cookiesFileCaption: String {
        let path = settings.cookiesFile
        if path.isEmpty { return "No file selected. Export cookies in Netscape format." }
        return (path as NSString).abbreviatingWithTildeInPath
    }

    // MARK: - Actions

    private func chooseCookiesFile() {
        let panel = NSOpenPanel()
        panel.title = "Choose cookies.txt"
        panel.prompt = "Choose"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            settings.cookiesFile = url.path
        }
    }

    private func runTest() {
        model.refreshTools()
        testResult = "Checking…"
        Task {
            try? await Task.sleep(nanoseconds: 700_000_000)
            let status = model.toolStatus
            if status.isReady {
                testResult = "All tools are working."
            } else if !status.ytDlpFound {
                testResult = "yt-dlp is missing."
            } else if !status.ffmpegFound {
                testResult = "ffmpeg is missing."
            } else {
                testResult = "ffprobe is missing."
            }
        }
    }
}
