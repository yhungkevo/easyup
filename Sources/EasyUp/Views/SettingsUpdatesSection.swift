import AppKit
import SwiftUI

struct SettingsUpdatesSection: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var updates: UpdateService

    var body: some View {
        SettingsSection(title: "Updates", icon: "arrow.triangle.2.circlepath", tint: Color(hex: 0x7CE3B0)) {
            SettingRow(title: "Version", subtitle: statusText) {
                HStack(spacing: 8) {
                    if case .available(let release) = updates.phase {
                        if updates.canInstall {
                            Button("Install update") { updates.install() }
                                .buttonStyle(PrimaryButtonStyle())
                        } else {
                            Button("View release") { NSWorkspace.shared.open(release.pageURL) }
                                .buttonStyle(SecondaryButtonStyle())
                        }
                    }
                    Button(updates.phase == .checking ? "Checking…" : "Check for updates") {
                        updates.check(manual: true)
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    .disabled(updates.isBusy)
                }
            }

            if case .downloading(let release, let progress) = updates.phase {
                RowDivider()
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Text("Downloading easyup! \(release.version)…")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.88))
                        Spacer()
                        Text("\(Int((progress * 100).rounded()))%")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white.opacity(0.75))
                    }
                    ProgressBar(progress: progress, indefinite: progress == 0, colors: [Color(hex: 0x56C8FF), Color(hex: 0x5B7CFF)])
                }
                .padding(.vertical, 10)
            }

            RowDivider()
            SettingRow(
                title: "Check automatically",
                subtitle: "Checks GitHub at 12:00 AM and 12:00 PM every day, and when the app starts. A banner appears in the app when a new version is ready."
            ) {
                ToggleSwitch(isOn: $settings.autoCheckUpdates, tint: Color(hex: 0x2FD98A), label: "Check for updates automatically")
            }
            RowDivider()
            SettingRow(
                title: "Install automatically",
                subtitle: "Installs a new version as soon as it is found, then reopens easyup!. When off, you choose when to install."
            ) {
                ToggleSwitch(isOn: $settings.autoInstallUpdates, tint: Color(hex: 0x2FD98A), label: "Install updates automatically")
            }
            RowDivider()
            SettingRow(
                title: "GitHub repository",
                subtitle: repositoryCaption,
                control: {
                    HStack(spacing: 8) {
                        TextField(defaultRepositoryText, text: $settings.updateRepository)
                            .textFieldStyle(.plain)
                            .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.9))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .frame(width: 220)
                            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.black.opacity(0.28)))
                            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
                            .help("Repository that publishes releases, in owner/repo form. Example: yourname/easyup")
                        if !settings.updateRepository.isEmpty {
                            Button("Default") { settings.updateRepository = "" }
                                .buttonStyle(SecondaryButtonStyle())
                        }
                    }
                }
            )
        }
    }

    private var defaultRepositoryText: String {
        UpdateService.defaultRepository() ?? "owner/repo"
    }

    private var repositoryCaption: String {
        let base: String
        if let typed = UpdateService.parseRepository(settings.updateRepository) {
            base = "Updates come from github.com/\(typed)."
        } else if settings.updateRepository.isEmpty, let builtIn = UpdateService.defaultRepository() {
            base = "Using the built-in repository github.com/\(builtIn)."
        } else if !settings.updateRepository.isEmpty {
            base = "The repository must look like owner/repo. Example: yourname/easyup."
        } else {
            base = "Enter the GitHub repository that publishes easyup! releases (owner/repo). Example: yourname/easyup."
        }
        if let last = updates.lastChecked {
            return base + " Last checked \(Self.timeFormatter.string(from: last))."
        }
        return base
    }

    private var statusText: String {
        let current = updates.currentVersion
        switch updates.phase {
        case .idle:
            return "You have easyup! \(current)."
        case .checking:
            return "Checking GitHub for a new version…"
        case .upToDate:
            return "easyup! \(current) is the newest version."
        case .available(let release):
            return "easyup! \(release.version) is available. You have \(current)."
        case .downloading(let release, let progress):
            return "Downloading easyup! \(release.version)… \(Int((progress * 100).rounded()))%"
        case .installing(let release):
            return "Installing easyup! \(release.version)…"
        case .relaunching(let release):
            return "easyup! will close and reopen with version \(release.version)."
        case .failed(let message):
            return message
        }
    }

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        return formatter
    }()
}
