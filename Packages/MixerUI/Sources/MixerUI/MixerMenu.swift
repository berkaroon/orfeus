import AppKit
import MixerModel
import SwiftUI

/// The contents of Orfeus's menu-bar mixer popover styled in Sentor's Swiss Sage design language.
@MainActor
public struct MixerMenu: View {
    private let model: MixerModel
    @Environment(\.colorScheme) private var colorScheme
    @State private var lastNonZeroVolumes: [String: Double] = [:]

    /// Creates the menu around the application's shared model.
    public init(model: MixerModel) {
        self.model = model
    }

    private var palette: OrfeusPalette {
        OrfeusPalette(mode: colorScheme == .dark ? .oledDark : .sageLight)
    }

    private var adjustedCount: Int {
        model.sources.filter { model.volume(for: $0) < 0.995 }.count
    }

    public var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                sectionHeader
                    .padding(.bottom, 6)

                Rectangle()
                    .fill(palette.borderWarm)
                    .frame(height: 1)
            }
            .padding(.horizontal, 14)
            .padding(.top, 10)

            // Main app mixer list
            Group {
                if model.sources.isEmpty {
                    emptyState
                        .padding(.horizontal, 14)
                        .padding(.vertical, 14)
                } else if model.sources.count > 4 {
                    ScrollView {
                        appRows
                            .padding(.horizontal, 14)
                    }
                    .frame(height: 240)
                } else {
                    appRows
                        .padding(.horizontal, 14)
                }
            }

            if let issue = model.issue {
                recoveryBanner(issue)
                    .padding(.horizontal, 14)
                    .padding(.top, 8)
                    .padding(.bottom, 4)
            }

            // Footer bar
            Rectangle()
                .fill(palette.borderWarm)
                .frame(height: 1)
                .padding(.top, 2)

            footerBar
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
        }
        .frame(width: 296)
        .background(palette.canvasCream)
        .task {
            model.launchAtLogin.refresh()
            await model.refresh()
        }
    }

    // MARK: - App Rows

    private var sectionHeader: some View {
        HStack {
            Text("APPLICATIONS", bundle: .module)
                .font(OrfeusTypography.font(size: 10, weight: .bold))
                .tracking(1.0)
                .foregroundColor(palette.textSubtle)
            Spacer()
            Text("LEVEL", bundle: .module)
                .font(OrfeusTypography.font(size: 10, weight: .bold))
                .tracking(1.0)
                .foregroundColor(palette.textSubtle)
        }
    }

    private var appRows: some View {
        VStack(spacing: 0) {
            ForEach(Array(model.sources.enumerated()), id: \.element.id) { index, source in
                appRow(for: source)
                if index < model.sources.count - 1 {
                    Rectangle()
                        .fill(palette.borderWarm)
                        .frame(height: 1)
                }
            }
        }
    }

    private func appRow(for source: ActiveSource) -> some View {
        let currentVolume = model.volume(for: source)
        let percent = Int((currentVolume * 100).rounded())
        let isMuted = percent == 0
        let isAdjusted = percent < 100

        return VStack(spacing: 5) {
            HStack(spacing: 8) {
                applicationIcon(for: source)
                    .frame(width: 20, height: 20)
                    .accessibilityHidden(true)

                HStack(spacing: 5) {
                    Text(verbatim: source.name)
                        .font(OrfeusTypography.font(size: 12.5, weight: .bold))
                        .foregroundColor(palette.textCharcoal)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .help(source.name)

                    if source.isActiveAudio {
                        Rectangle()
                            .fill(palette.sageAccent)
                            .frame(width: 5, height: 5)
                            .accessibilityHidden(true)
                    }

                    if isMuted {
                        Text("MUTE", bundle: .module)
                            .font(OrfeusTypography.font(size: 8.5, weight: .bold))
                            .tracking(0.6)
                            .foregroundColor(palette.muteFg)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1.5)
                            .background(palette.muteBg)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Text(verbatim: "\(percent)%")
                    .font(OrfeusTypography.mono(size: 11, weight: isAdjusted ? .semibold : .regular))
                    .foregroundColor(isAdjusted ? palette.textCharcoal : palette.textMuted)
                    .monospacedDigit()
                    .frame(width: 36, alignment: .trailing)

                Button {
                    toggleMute(for: source, currentVolume: currentVolume)
                } label: {
                    Image(systemName: isMuted ? "speaker.slash.fill" : "speaker.wave.2")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(isMuted ? palette.sageAccentFg : palette.textMuted)
                        .frame(width: 22, height: 20)
                        .background(isMuted ? palette.sageAccent : Color.clear)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(isMuted ? "Unmute" : "Mute", bundle: .module))
            }

            SwissVolumeSlider(
                value: Binding(
                    get: { model.volume(for: source) },
                    set: { newValue in
                        if newValue > 0.01 {
                            lastNonZeroVolumes[source.id] = newValue
                        }
                        model.setVolume(newValue, for: source)
                    }
                ),
                palette: palette,
                label: source.name,
                isMuted: isMuted
            )
        }
        .padding(.vertical, 8)
    }

    private func toggleMute(for source: ActiveSource, currentVolume: Double) {
        if currentVolume > 0.005 {
            lastNonZeroVolumes[source.id] = currentVolume
            model.setVolume(0, for: source)
        } else {
            let restored = lastNonZeroVolumes[source.id] ?? 1.0
            model.setVolume(max(0.1, restored), for: source)
        }
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: 5) {
            Image(systemName: "speaker.wave.2")
                .font(.system(size: 17, weight: .regular))
                .foregroundColor(palette.textMuted)
                .accessibilityHidden(true)
            Text("No active audio", bundle: .module)
                .font(OrfeusTypography.font(size: 12.5, weight: .bold))
                .foregroundColor(palette.textCharcoal)
            Text("Play audio in an app to adjust its volume here.", bundle: .module)
                .font(OrfeusTypography.font(size: 11))
                .foregroundColor(palette.textMuted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .padding(.horizontal, 6)
    }

    // MARK: - Recovery Notice

    private func recoveryBanner(_ issue: MixerModel.Issue) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            switch issue {
            case .captureUnavailable:
                Text("Audio access is unavailable. Check System Audio Recording in Privacy & Security, then move the slider again.", bundle: .module)
                    .font(OrfeusTypography.font(size: 12))
                    .foregroundColor(palette.alertFg)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 8) {
                    Button {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                            NSWorkspace.shared.open(url)
                        }
                    } label: {
                        Text("Open System Settings", bundle: .module)
                            .font(OrfeusTypography.font(size: 11.5, weight: .bold))
                            .foregroundColor(palette.sageAccentFg)
                            .padding(.horizontal, 11)
                            .frame(height: 26)
                            .background(palette.sageAccent)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(Text("Opens audio recording permissions.", bundle: .module))

                    dismissButton
                }
            case .unsupportedRoute:
                Text("This output device can’t be adjusted separately. The app is playing at its normal volume.", bundle: .module)
                    .font(OrfeusTypography.font(size: 12))
                    .foregroundColor(palette.alertFg)
                    .fixedSize(horizontal: false, vertical: true)
                dismissButton
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(palette.alertBg)
        .overlay(
            Rectangle()
                .stroke(palette.alertFg.opacity(0.45), lineWidth: 1)
        )
    }

    private var dismissButton: some View {
        Button {
            model.dismissIssue()
        } label: {
            Text("Dismiss", bundle: .module)
                .font(OrfeusTypography.font(size: 11.5, weight: .bold))
                .foregroundColor(palette.textCharcoal)
                .padding(.horizontal, 10)
                .frame(height: 26)
                .background(palette.cardIvory)
                .overlay(
                    Rectangle()
                        .stroke(palette.gridStrong, lineWidth: 1)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(Text("Closes this notice.", bundle: .module))
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: 8) {
            Button {
                if model.launchAtLogin.requiresApproval {
                    model.launchAtLogin.openLoginItemsSettings()
                } else {
                    model.launchAtLogin.setEnabled(!model.launchAtLogin.isEnabled)
                }
            } label: {
                HStack(spacing: 6) {
                    ZStack {
                        Rectangle()
                            .fill(model.launchAtLogin.isEnabled ? palette.sageAccent : Color.clear)
                            .frame(width: 12, height: 12)
                            .overlay(
                                Rectangle()
                                    .stroke(
                                        model.launchAtLogin.isEnabled ? palette.sageAccent : palette.borderWarm,
                                        lineWidth: 1
                                    )
                            )
                        if model.launchAtLogin.isEnabled {
                            Image(systemName: "checkmark")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundColor(palette.sageAccentFg)
                        }
                    }

                    Text(
                        model.launchAtLogin.requiresApproval ? "Approve in Login Items" : "Launch at Login",
                        bundle: .module
                    )
                    .font(OrfeusTypography.font(size: 11, weight: .regular))
                    .foregroundColor(palette.textMuted)
                    .lineLimit(1)
                }
                .frame(height: 22)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Launch at Login", bundle: .module))
            .accessibilityValue(Text(model.launchAtLogin.isEnabled ? "On" : "Off", bundle: .module))

            Spacer()

            if adjustedCount > 0 {
                Button {
                    model.resetAll()
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(palette.textMuted)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Reset All", bundle: .module))
                .help(Text("Reset All", bundle: .module))
            }

            Button {
                NSApplication.shared.terminate(nil)
            } label: {
                Image(systemName: "power")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(palette.textMuted)
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .keyboardShortcut("q", modifiers: .command)
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Quit Orfeus", bundle: .module))
            .accessibilityHint(Text("Closes the mixer and restores normal app volume.", bundle: .module))
            .help(Text("Quit Orfeus", bundle: .module))
        }
    }

    // MARK: - App Icon Helper

    @ViewBuilder
    private func applicationIcon(for source: ActiveSource) -> some View {
        let app = NSRunningApplication(processIdentifier: source.applicationPID)
        if let icon = app?.icon {
            Image(nsImage: icon)
                .resizable()
                .scaledToFit()
        } else if let url = app?.bundleURL {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                .resizable()
                .scaledToFit()
        } else {
            Image(systemName: "app")
                .foregroundColor(palette.textMuted)
        }
    }
}
