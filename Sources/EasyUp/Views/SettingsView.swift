import SwiftUI

// MARK: - Shared settings parts

struct SettingsSection<Content: View>: View {
    let title: String
    let icon: String
    let tint: Color
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(tint.opacity(0.9))
                Text(title.uppercased())
                    .font(.system(size: 10.5, weight: .semibold))
                    .tracking(0.9)
                    .foregroundStyle(Color.white.opacity(0.42))
            }
            .padding(.horizontal, 4)

            VStack(spacing: 0) {
                content()
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(cornerRadius: 12)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct SettingRow<Control: View>: View {
    let title: String
    var subtitle: String? = nil
    @ViewBuilder var control: () -> Control

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.92))
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 11.5))
                        .foregroundStyle(Color.white.opacity(0.44))
                        .fixedSize(horizontal: false, vertical: true)
                        .lineSpacing(1.5)
                }
            }
            Spacer(minLength: 16)
            control()
        }
        .padding(.vertical, 11)
    }
}

struct RowDivider: View {
    var body: some View {
        Rectangle()
            .fill(Color.white.opacity(0.06))
            .frame(height: 1)
    }
}

// MARK: - Settings screen

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.easyTheme) private var theme

    @State private var showResetConfirm = false

    var body: some View {
        ScrollView(.vertical) {
            VStack(spacing: 20) {
                appearanceSection
                generalSection
                videoSection
                SettingsToolsSection()
                SettingsUpdatesSection()
                footer
            }
            .padding(.horizontal, 28)
            .padding(.top, 4)
            .padding(.bottom, 32)
            .frame(maxWidth: 860)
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

    // MARK: Appearance

    private var appearanceSection: some View {
        SettingsSection(title: "Appearance", icon: "paintpalette", tint: theme.accent) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Window background")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.92))
                        Text("Lower lets more of your desktop show through the glass. 100% is solid.")
                            .font(.system(size: 11.5))
                            .foregroundStyle(Color.white.opacity(0.44))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 16)
                    Text("\(Int((settings.windowOpacity * 100).rounded()))%")
                        .font(.system(size: 12.5, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(Color.white.opacity(0.82))
                }
                HStack(spacing: 10) {
                    Image(systemName: "circle.lefthalf.filled")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.35))
                    Slider(value: $settings.windowOpacity, in: 0.35...1.0)
                        .tint(theme.accent)
                    Image(systemName: "circle.fill")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.65))
                }
                HStack(spacing: 8) {
                    Text("Presets")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Color.white.opacity(0.44))
                    presetButton("Clear", value: 0.55)
                    presetButton("Glass", value: 0.78)
                    presetButton("Solid", value: 1.0)
                    Spacer()
                }
            }
            .padding(.vertical, 12)
            RowDivider()
            SettingRow(title: "Color mood", subtitle: "The gold or platinum light behind the glass.") {
                GlassSegmented(
                    options: BackdropTheme.allCases.map { SegmentOption(value: $0, label: $0.label) },
                    selection: $settings.backdropTheme
                )
            }
            RowDivider()
            HStack(spacing: 14) {
                BackdropPreview(theme: settings.backdropTheme, opacity: settings.windowOpacity)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Live preview")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.90))
                    Text("Shows how the window glass looks over a desktop.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Color.white.opacity(0.44))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
            }
            .padding(.vertical, 12)
        }
    }

    private func presetButton(_ title: String, value: Double) -> some View {
        let selected = abs(settings.windowOpacity - value) < 0.02
        return Button(title) {
            settings.windowOpacity = value
        }
        .buttonStyle(PresetButtonStyle(selected: selected, tint: theme.accent))
    }

    // MARK: General

    private var generalSection: some View {
        SettingsSection(title: "General", icon: "slider.horizontal.3", tint: theme.accent) {
            SettingRow(title: "Download folder", subtitle: "Finished files are saved here.") {
                HStack(spacing: 8) {
                    Text(model.folderDisplay)
                        .font(.system(size: 12, weight: .regular))
                        .foregroundStyle(Color.white.opacity(0.72))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: 200, alignment: .trailing)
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
                    tint: Luxury.gold,
                    label: "Copy & Download"
                )
            }
            RowDivider()
            SettingRow(title: "Play a sound when a download finishes") {
                ToggleSwitch(isOn: $settings.playSoundOnComplete, tint: Luxury.gold, label: "Completion sound")
            }
        }
    }

    // MARK: Video

    private var videoSection: some View {
        SettingsSection(title: "Video", icon: "film", tint: theme.accent) {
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
                ToggleSwitch(isOn: $settings.autoRemux, tint: Luxury.gold, label: "Auto-fix videos")
            }
            RowDivider()
            SettingRow(title: "Embed thumbnail", subtitle: "Uses the video cover as the file icon in Finder.") {
                ToggleSwitch(isOn: $settings.embedThumbnail, tint: Luxury.gold, label: "Embed thumbnail")
            }
            RowDivider()
            SettingRow(title: "Embed metadata", subtitle: "Writes title, uploader and date into the MP4.") {
                ToggleSwitch(isOn: $settings.embedMetadata, tint: Luxury.gold, label: "Embed metadata")
            }
            RowDivider()
            SettingRow(title: "Save .info.json", subtitle: "Writes a JSON file with all details next to the video.") {
                ToggleSwitch(isOn: $settings.saveInfoJSON, tint: Luxury.gold, label: "Save info JSON")
            }
            RowDivider()
            SettingRow(title: "Download playlists", subtitle: "When off, only the video in the link is downloaded.") {
                ToggleSwitch(isOn: $settings.allowPlaylists, tint: Luxury.gold, label: "Download playlists")
            }
            RowDivider()
            SettingRow(title: "At the same time", subtitle: "How many downloads can run together (1–4).") {
                HStack(spacing: 8) {
                    IconButton(systemName: "minus", help: "Fewer downloads at once", size: 26) {
                        settings.maxConcurrent = max(1, settings.maxConcurrent - 1)
                    }
                    Text("\(settings.maxConcurrent)")
                        .font(.system(size: 13, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(Color.white.opacity(0.88))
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
                        .font(.system(size: 11.5, weight: .regular, design: .monospaced))
                        .foregroundStyle(Color.white.opacity(0.90))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .frame(width: 220)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.black.opacity(0.26)))
                        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color.white.opacity(0.10), lineWidth: 0.8))
                    Button("Reset") { settings.filenameTemplate = AppSettings.defaultTemplate }
                        .buttonStyle(SecondaryButtonStyle())
                }
            }
        }
    }

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
    }

    // MARK: Footer

    private var footer: some View {
        HStack {
            Button("Reset all settings") { showResetConfirm = true }
                .buttonStyle(SecondaryButtonStyle())
            Spacer()
            Text("easyup! \(appVersion) · yt-dlp powered · made for macOS")
                .font(.system(size: 11))
                .foregroundStyle(Color.white.opacity(0.32))
        }
        .padding(.horizontal, 4)
    }
}

/// Compact preset button used in Appearance.
struct PresetButtonStyle: ButtonStyle {
    let selected: Bool
    let tint: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11.5, weight: selected ? .semibold : .medium))
            .foregroundStyle(selected ? Color.white.opacity(0.94) : Color.white.opacity(0.60))
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(selected ? tint.opacity(0.16) : Color.white.opacity(configuration.isPressed ? 0.10 : 0.045))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(selected ? tint.opacity(0.45) : Color.white.opacity(0.09), lineWidth: 0.8)
            )
            .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .animation(.easeOut(duration: 0.10), value: configuration.isPressed)
    }
}

/// Small live look at the window glass over a desktop.
struct BackdropPreview: View {
    let theme: BackdropTheme
    let opacity: Double

    var body: some View {
        let palette = BackdropPalette.palette(for: theme)
        ZStack {
            LinearGradient(
                colors: [Color(hex: 0x27364A), Color(hex: 0x4A5568), Color(hex: 0x2F3A34)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            LinearGradient(colors: palette.base, startPoint: .top, endPoint: .bottom)
                .opacity(opacity)
            RadialGradient(
                colors: [palette.orbs[0].opacity(0.45), .clear],
                center: .topTrailing,
                startRadius: 0,
                endRadius: 70
            )
            .opacity(0.5 + 0.5 * (1 - opacity))
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(Color(hex: 0x0E0E11, opacity: 0.78))
                .frame(width: 46, height: 18)
                .overlay(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.6)
                )
        }
        .frame(width: 112, height: 70)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.14), lineWidth: 0.8))
    }
}
