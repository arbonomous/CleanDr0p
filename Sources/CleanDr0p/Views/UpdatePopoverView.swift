import CleanDr0pCore
import SwiftUI

struct UpdatePopoverView: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            statusHeader

            versionComparisonRow

            if let manifest = viewModel.updateStatus.manifest,
               !manifest.releaseNotes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                releaseNotesCard(manifest.releaseNotes)
            }

            if case .downloading(let manifest, let progress) = viewModel.updateStatus {
                downloadProgressSection(manifest: manifest, progress: progress)
            } else if case .verifying = viewModel.updateStatus {
                busyStageRow("Verifying SHA-256 checksum & unpacking…")
            } else if case .installing = viewModel.updateStatus {
                busyStageRow("Swapping bundle & relaunching CleanDr0p…")
            } else if case .failed(let message) = viewModel.updateStatus {
                errorBox(message)
            }

            Divider()
                .background(ObsidianTheme.hairline)

            actionFooter
        }
        .padding(16)
        .frame(width: 312)
        .background(
            ZStack {
                LinearGradient(
                    colors: [ObsidianTheme.canvasTop.opacity(0.96), ObsidianTheme.canvasBottom.opacity(0.98)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                RadialGradient(
                    colors: [
                        accentColor.opacity(0.18),
                        Color.clear
                    ],
                    center: .topLeading,
                    startRadius: 10,
                    endRadius: 220
                )
            }
        )
        .preferredColorScheme(.dark)
    }

    // MARK: - Sections

    private var statusHeader: some View {
        HStack(spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(accentColor.opacity(0.16))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(accentColor.opacity(0.35), lineWidth: 0.9)
                    )
                    .frame(width: 34, height: 34)

                if case .checking = viewModel.updateStatus {
                    ProgressView()
                        .controlSize(.small)
                        .tint(ObsidianTheme.cyan)
                } else {
                    Image(systemName: statusSymbol)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(accentColor)
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(statusTitle)
                    .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(ObsidianTheme.textPrimary)

                Text(statusSubtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(ObsidianTheme.textSecondary)
                    .lineLimit(2)
            }

            Spacer(minLength: 0)
        }
    }

    private var versionComparisonRow: some View {
        HStack(spacing: 8) {
            versionPill(
                label: "Installed",
                value: "v\(viewModel.currentBuildInfo.version) • \(viewModel.currentBuildInfo.shortSHA)",
                tint: Color.white
            )

            if let manifest = viewModel.updateStatus.manifest {
                Image(systemName: "arrow.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(ObsidianTheme.textTertiary)

                versionPill(
                    label: "Latest",
                    value: "v\(manifest.version) • \(manifest.shortSHA)",
                    tint: viewModel.updateStatus.hasAvailableUpdate ? ObsidianTheme.cyan : ObsidianTheme.emerald
                )
            }

            Spacer(minLength: 0)
        }
    }

    private func versionPill(label: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label.uppercased())
                .font(.system(size: 8.5, weight: .bold))
                .tracking(0.6)
                .foregroundStyle(ObsidianTheme.textTertiary)

            Text(value)
                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(tint == .white ? ObsidianTheme.textPrimary : tint)
                .lineLimit(1)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(tint.opacity(tint == .white ? 0.06 : 0.12))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(tint.opacity(tint == .white ? 0.10 : 0.28), lineWidth: 0.8)
                )
        )
    }

    private func releaseNotesCard(_ notes: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("WHAT'S CHANGED")
                    .font(.system(size: 9, weight: .bold))
                    .tracking(0.7)
                    .foregroundStyle(ObsidianTheme.textTertiary)

                Spacer()

                if let manifest = viewModel.updateStatus.manifest {
                    Text("\(formattedDate(manifest.publishedAt)) • \(manifest.formattedSize)")
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(ObsidianTheme.textTertiary)
                }
            }

            ScrollView {
                Text(notes)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.78))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxHeight: 92)
        }
        .padding(10)
        .obsidianCard(cornerRadius: 10, tintOpacity: 0.04)
    }

    private func downloadProgressSection(manifest: UpdateManifest, progress: Double) -> some View {
        let clamped = min(1.0, max(0.0, progress))
        let percent = Int((clamped * 100).rounded())

        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Downloading \(manifest.assetName)…")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(ObsidianTheme.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)

                Spacer()

                Text("\(percent)%")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(ObsidianTheme.cyan)
                    .monospacedDigit()
            }

            ProgressView(value: clamped)
                .progressViewStyle(.linear)
                .tint(ObsidianTheme.cyan)
        }
        .padding(10)
        .obsidianCard(cornerRadius: 10, tint: ObsidianTheme.cyan, tintOpacity: 0.06, highlighted: true)
    }

    private func busyStageRow(_ text: String) -> some View {
        HStack(spacing: 8) {
            ProgressView()
                .controlSize(.small)
                .tint(ObsidianTheme.cyan)
            Text(text)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(ObsidianTheme.textSecondary)
            Spacer()
        }
        .padding(10)
        .obsidianCard(cornerRadius: 10, tint: ObsidianTheme.cyan, tintOpacity: 0.05, highlighted: true)
    }

    private func errorBox(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11.5))
                .foregroundStyle(ObsidianTheme.amber)
                .padding(.top, 1)

            Text(message)
                .font(.system(size: 11))
                .foregroundStyle(Color.white.opacity(0.86))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(10)
        .obsidianCard(cornerRadius: 10, tint: ObsidianTheme.amber, tintOpacity: 0.12)
    }

    private var actionFooter: some View {
        HStack(spacing: 8) {
            Button {
                viewModel.openReleasesPage()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.up.right.square")
                        .font(.system(size: 10.5))
                    Text("GitHub")
                        .font(.system(size: 11.5, weight: .medium))
                }
                .foregroundStyle(ObsidianTheme.textSecondary)
            }
            .buttonStyle(.borderless)

            Spacer()

            switch viewModel.updateStatus {
            case .available:
                Button {
                    viewModel.installAvailableUpdate()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.down.circle.fill")
                            .font(.system(size: 11.5))
                        Text("Install & Relaunch")
                            .font(.system(size: 11.5, weight: .semibold))
                    }
                    .foregroundStyle(Color.black.opacity(0.9))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(ObsidianTheme.primaryButtonGradient)
                    )
                }
                .buttonStyle(.plain)

            case .checking, .downloading, .verifying, .installing:
                Button("Working…") {}
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(true)

            case .idle, .upToDate, .localAhead, .failed:
                Button {
                    viewModel.checkForUpdates(silent: false)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text("Check Again")
                            .font(.system(size: 11.5, weight: .medium))
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
    }

    // MARK: - Helpers

    private var accentColor: Color {
        switch viewModel.updateStatus {
        case .available, .downloading, .verifying, .installing, .checking:
            return ObsidianTheme.cyan
        case .upToDate, .localAhead:
            return ObsidianTheme.emerald
        case .failed:
            return ObsidianTheme.amber
        case .idle:
            return Color.white
        }
    }

    private var statusSymbol: String {
        switch viewModel.updateStatus {
        case .available: return "arrow.down.circle.fill"
        case .downloading: return "arrow.down.to.line"
        case .verifying: return "checkmark.shield.fill"
        case .installing: return "arrow.triangle.2.circlepath"
        case .upToDate, .localAhead: return "checkmark.circle.fill"
        case .failed: return "exclamationmark.triangle.fill"
        case .idle, .checking: return "arrow.clockwise"
        }
    }

    private var statusTitle: String {
        switch viewModel.updateStatus {
        case .idle: return "Software Updates"
        case .checking: return "Checking GitHub…"
        case .upToDate: return "You're Up to Date"
        case .localAhead: return "Local Build Ahead"
        case .available: return "Update Available"
        case .downloading: return "Downloading Update"
        case .verifying: return "Verifying Update"
        case .installing: return "Installing Update"
        case .failed: return "Update Check Failed"
        }
    }

    private var statusSubtitle: String {
        switch viewModel.updateStatus {
        case .idle:
            return "Pulls universal builds straight from arbonomous/CleanDr0p."
        case .checking:
            return "Fetching latest release manifest…"
        case .upToDate:
            return "Running the latest build published on GitHub."
        case .localAhead:
            return "This local build is newer than the latest published release."
        case .available:
            return "Ready to download, verify SHA-256, swap, and relaunch."
        case .downloading:
            return "Streaming universal app archive from GitHub Releases."
        case .verifying:
            return "Checking archive signature and bundle integrity."
        case .installing:
            return "CleanDr0p will reopen automatically in a moment."
        case .failed:
            return "Try again or inspect the release status on GitHub."
        }
    }

    private func formattedDate(_ isoString: String) -> String {
        let parser = ISO8601DateFormatter()
        guard let date = parser.date(from: isoString) else {
            return String(isoString.prefix(10))
        }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}
