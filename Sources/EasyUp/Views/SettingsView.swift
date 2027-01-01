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
                appearanceSection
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

    // MARK: Appearance

    private var appearanceSection: some View {
        SettingsSection(title: "Appearance", icon: "paintpalette.fill", tint: Color(hex: 0xFF7CB2)) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Window background")
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(.white.opacity(0.94))
                        Text("Lower lets more of your desktop show through the glass. 100% is solid.")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.white.opacity(0.48))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 12)
                    Text("\(Int((settings.windowOpacity * 100).rounded()))%")
                        .font(.system(size: 12.5, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.92))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Color.white.opacity(0.09)))
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
                }
                HStack(spacing: 10) {
                    Image(systemName: "circle.lefthalf.filled")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.45))
                    Slider(value: $settings.windowOpacity, in: 0.3...1.0)
                        .tint(settings.themePalette.accent)
                    Image(systemName: "circle.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.75))
                }
                HStack(spacing: 8) {
                    Text("PRESETS")
                        .font(.system(size: 9.5, weight: .bold))
                        .tracking(1.0)
                        .foregroundStyle(.white.opacity(0.36))
                    presetButton("Clear", value: 0.5)
                    presetButton("Glass", value: 0.82)
                    presetButton("Solid", value: 1.0)
                    Spacer()
                }
            }
            .padding(.vertical, 12)
            RowDivider()
            SettingRow(title: "Color mood", subtitle: "The colors that glow behind the glass.") {
                GlassSegmented(
                    options: BackdropTheme.allCases.map { SegmentOption(value: $0, label: $0.label) },
                    selection: $settings.backdropTheme
                )
            }
            RowDivider()
            HStack(spacing: 14) {
                BackdropPreview(theme: settings.backdropTheme, opacity: settings.windowOpacity)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Live preview")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.9))
                    Text("Shows how the window glass looks over a colorful desktop.")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.45))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
            }
            .padding(.vertical, 10)
        }
    }

    private func presetButton(_ title: String, value: Double) -> some View {
        let selected = abs(settings.windowOpacity - value) < 0.02
        return Button(title) {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.72)) { settings.windowOpacity = value }
        }
        .buttonStyle(SecondaryButtonStyle())
        .overlay {
            if selected {
                Capsule().strokeBorder(settings.themePalette.accent.opacity(0.85), lineWidth: 1)
            }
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
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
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

/// Small live look at the window glass over a colorful desktop.
struct BackdropPreview: View {
    let theme: BackdropTheme
    let opacity: Double

    var body: some View {
        let palette = BackdropPalette.palette(for: theme)
        ZStack {
            LinearGradient(
                colors: [Color(hex: 0x3567D6), Color(hex: 0xD66A8E), Color(hex: 0x3FB58A)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            LinearGradient(colors: palette.base, startPoint: .topLeading, endPoint: .bottomTrailing)
                .opacity(opacity)
            GeometryReader { geo in
                ZStack(alignment: .topLeading) {
                    Circle()
                        .fill(RadialGradient(colors: [palette.orbs[0].opacity(0.7), .clear], center: .center, startRadius: 0, endRadius: 44))
                        .frame(width: 90, height: 90)
                        .offset(x: -26, y: -22)
                    Circle()
                        .fill(RadialGradient(colors: [palette.orbs[1].opacity(0.6), .clear], center: .center, startRadius: 0, endRadius: 40))
                        .frame(width: 86, height: 86)
                        .offset(x: geo.size.width - 58, y: geo.size.height - 56)
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
                .opacity(0.5 + 0.4 * (1 - opacity))
            }
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(.ultraThinMaterial)
                .frame(width: 58, height: 22)
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.white.opacity(0.32), lineWidth: 0.8))
        }
        .frame(width: 112, height: 70)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(
            LinearGradient(
                colors: [Color.white.opacity(0.45), Color.white.opacity(0.1)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ), lineWidth: 1
        ))
        .shadow(color: .black.opacity(0.3), radius: 10, x: 0, y: 5)
    }
}
