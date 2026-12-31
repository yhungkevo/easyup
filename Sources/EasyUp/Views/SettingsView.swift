import SwiftUI

// MARK: - Shared settings parts

struct SettingsSection<Content: View>: View {
    let title: String
    let icon: String
    let tint: Color
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(tint)
                Text(title.uppercased())
                    .font(.system(size: 11, weight: .bold))
                    .tracking(1.2)
                    .foregroundStyle(.white.opacity(0.55))
            }
            .padding(.horizontal, 18)
            .padding(.top, 16)
            .padding(.bottom, 6)

            VStack(spacing: 0) {
                content()
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 10)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: 22)
    }
}

struct SettingRow<Control: View>: View {
    let title: String
    var subtitle: String? = nil
    @ViewBuilder var control: () -> Control

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.94))
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.white.opacity(0.48))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 12)
            control()
        }
        .padding(.vertical, 10)
    }
}

struct RowDivider: View {
    var body: some View {
        Rectangle()
            .fill(Color.white.opacity(0.07))
            .frame(height: 1)
    }
}

// MARK: - Settings screen

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var settings: AppSettings

    @State private var showResetConfirm = false

    var body: some View {
        ScrollView(.vertical) {
            VStack(spacing: 16) {
                generalSection
                videoSection
                SettingsToolsSection()
                SettingsUpdatesSection()
                footer
            }
            .padding(.horizontal, 28)
            .padding(.top, 8)
            .padding(.bottom, 28)
            .frame(maxWidth: 980)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .confirmationDialog("Reset every setting to the default?", isPresented: $showResetConfirm) {
            Button("Reset all settings", role: .destructive) { settings.resetToDefaults() }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("Your downloads and files are not touched.")
        }
    }

    // MARK: General

    private var generalSection: some View {
        SettingsSection(title: "General", icon: "slider.horizontal.3", tint: Color(hex: 0x7DB9FF)) {
            SettingRow(title: "Download folder", subtitle: "Finished files are saved here.") {
                HStack(spacing: 8) {
                    Text(model.folderDisplay)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.8))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: 220, alignment: .trailing)
                    Button("Choose…") { model.chooseFolder() }
                        .buttonStyle(SecondaryButtonStyle())
                    IconButton(systemName: "folder", help: "Show in Finder", size: 28) {
                        model.revealDownloadFolder()
                    }
                }
            }
            RowDivider()
            SettingRow(
                title: "Copy & Download",
                subtitle: "Start a download as soon as a video link is copied. Only new copies trigger a download."
            ) {
                ToggleSwitch(
                    isOn: $settings.autoDownloadFromClipboard,
                    tint: Color(hex: 0x2FD98A),
                    label: "Copy & Download"
                )
            }
            RowDivider()
            SettingRow(title: "Play a sound when a download finishes") {
                ToggleSwitch(isOn: $settings.playSoundOnComplete, label: "Completion sound")
            }
        }
    }

    // MARK: Video

    private var videoSection: some View {
        SettingsSection(title: "Video", icon: "film.fill", tint: Color(hex: 0xC39BFF)) {
            SettingRow(
                title: "Quality",
                subtitle: "Best chooses the highest MP4-friendly quality. The other options cap the video height."
            ) {
                GlassSegmented(
                    options: VideoQuality.allCases.map { SegmentOption(value: $0, label: $0.shortLabel) },
                    selection: $settings.quality
                )
            }
            RowDivider()
            SettingRow(
                title: "Auto-fix videos",
                subtitle: "After each download, makes the file a compatible MP4 automatically. Remuxes when possible and converts only when needed, including HDR to SDR."
            ) {
                ToggleSwitch(isOn: $settings.autoRemux, tint: Color(hex: 0x2FD98A), label: "Auto-fix videos")
            }
            RowDivider()
            SettingRow(title: "Embed thumbnail", subtitle: "Uses the video cover as the file icon in Finder.") {
                ToggleSwitch(isOn: $settings.embedThumbnail, label: "Embed thumbnail")
            }
            RowDivider()
            SettingRow(title: "Embed metadata", subtitle: "Writes title, uploader and date into the MP4.") {
                ToggleSwitch(isOn: $settings.embedMetadata, label: "Embed metadata")
            }
            RowDivider()
            SettingRow(title: "Save .info.json", subtitle: "Writes a JSON file with all details next to the video.") {
                ToggleSwitch(isOn: $settings.saveInfoJSON, label: "Save info JSON")
            }
            RowDivider()
            SettingRow(title: "Download playlists", subtitle: "When off, only the video in the link is downloaded.") {
                ToggleSwitch(isOn: $settings.allowPlaylists, label: "Download playlists")
            }
            RowDivider()
            SettingRow(title: "At the same time", subtitle: "How many downloads can run together (1–4).") {
                HStack(spacing: 8) {
                    IconButton(systemName: "minus", help: "Fewer downloads at once", size: 26) {
                        settings.maxConcurrent = max(1, settings.maxConcurrent - 1)
                    }
                    Text("\(settings.maxConcurrent)")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.9))
                        .frame(minWidth: 16)
                    IconButton(systemName: "plus", help: "More downloads at once", size: 26) {
                        settings.maxConcurrent = min(4, settings.maxConcurrent + 1)
                    }
                }
            }
            RowDivider()
            SettingRow(
                title: "File name",
                subtitle: "yt-dlp template. Use %(title)s and keep %(ext)s. Do not use slashes."
            ) {
                HStack(spacing: 8) {
                    TextField(AppSettings.defaultTemplate, text: $settings.filenameTemplate)
                        .textFieldStyle(.plain)
                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.92))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .frame(width: 230)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.black.opacity(0.28)))
                        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
                    Button("Reset") { settings.filenameTemplate = AppSettings.defaultTemplate }
                        .buttonStyle(SecondaryButtonStyle())
                }
            }
        }
    }

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "2.0.0"
    }

    // MARK: Footer

    private var footer: some View {
        HStack {
            Button("Reset all settings") { showResetConfirm = true }
                .buttonStyle(SecondaryButtonStyle())
            Spacer()
            Text("easyup! \(appVersion) · yt-dlp powered · made for macOS")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.35))
        }
        .padding(.horizontal, 6)
    }
}
