import CleanDr0pCore
import SwiftUI

struct SummaryView: View {
    @ObservedObject var viewModel: AppViewModel
    let summary: RemovalSummary

    private var statusAccent: Color {
        summary.hasFailures ? ObsidianTheme.amber : ObsidianTheme.emerald
    }

    var body: some View {
        ZStack {
            RadialGradient(
                colors: [
                    statusAccent.opacity(0.18),
                    Color.clear
                ],
                center: UnitPoint(x: 0.5, y: 0.22),
                startRadius: 8,
                endRadius: 240
            )
            .allowsHitTesting(false)

            VStack(spacing: 18) {
                Spacer(minLength: 8)

                VStack(spacing: 13) {
                    ZStack {
                        Circle()
                            .stroke(statusAccent.opacity(0.28), lineWidth: 1)
                            .frame(width: 96, height: 96)

                        Circle()
                            .fill(statusAccent.opacity(0.16))
                            .overlay(
                                Circle()
                                    .strokeBorder(statusAccent.opacity(0.45), lineWidth: 1.1)
                            )
                            .frame(width: 72, height: 72)
                            .shadow(color: statusAccent.opacity(0.32), radius: 16)

                        Image(systemName: summary.hasFailures ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                            .font(.system(size: 36, weight: .semibold))
                            .foregroundStyle(statusAccent)
                    }

                    Text(headlineText)
                        .font(.system(size: 19, weight: .bold, design: .rounded))
                        .foregroundStyle(ObsidianTheme.textPrimary)
                        .multilineTextAlignment(.center)

                    HStack(spacing: 8) {
                        statusPill(
                            text: summary.mode.displayTitle,
                            color: summary.mode == .moveToTrash ? ObsidianTheme.cyan : ObsidianTheme.crimson
                        )

                        if summary.usedAdminPrivileges {
                            statusPill(text: "Admin Authorized", color: ObsidianTheme.amber)
                        }
                    }
                }

                if summary.hasFailures {
                    ScrollView {
                        VStack(spacing: 12) {
                            if !summary.permissionBlockedItems.isEmpty {
                                permissionFallbackCard
                            }
                            if !summary.failedItems.isEmpty {
                                failuresReportCard
                            }
                        }
                        .padding(.horizontal, 2)
                    }
                    .frame(maxHeight: 240)
                } else {
                    Text("Removed \(summary.targetName) and all selected leftover items cleanly.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(ObsidianTheme.textSecondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 320)
                }

                Spacer(minLength: 8)

                VStack(spacing: 10) {
                    Button {
                        viewModel.resetToDropZone()
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.system(size: 12, weight: .bold))
                            Text("Clean Another Item")
                                .font(.system(size: 13, weight: .semibold))
                        }
                        .foregroundStyle(Color.black.opacity(0.9))
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(ObsidianTheme.primaryButtonGradient)
                        )
                        .shadow(color: ObsidianTheme.cyan.opacity(0.28), radius: 10, y: 3)
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.defaultAction)

                    Text("Or drop another .app or folder directly onto this window")
                        .font(.system(size: 11))
                        .foregroundStyle(ObsidianTheme.textTertiary)
                }
                .padding(.bottom, 8)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 18)
        }
    }

    private var headlineText: String {
        let itemWord = summary.removedCount == 1 ? "item" : "items"
        return "Removed \(summary.removedCount) \(itemWord) • Freed \(summary.formattedFreedSize)"
    }

    private func statusPill(text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
            .foregroundStyle(color)
            .padding(.horizontal, 9)
            .padding(.vertical, 3.5)
            .background(
                Capsule()
                    .fill(color.opacity(0.14))
                    .overlay(
                        Capsule()
                            .strokeBorder(color.opacity(0.32), lineWidth: 0.8)
                    )
            )
    }

    private var permissionFallbackCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 12.5))
                    .foregroundStyle(ObsidianTheme.amber)

                Text("\(summary.permissionBlockedItems.count) item\(summary.permissionBlockedItems.count == 1 ? "" : "s") need administrator privileges")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(ObsidianTheme.textPrimary)

                Spacer()
            }

            VStack(alignment: .leading, spacing: 4) {
                ForEach(summary.permissionBlockedItems) { item in
                    Text(item.displayPath)
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(ObsidianTheme.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(item.url.path)
                }
            }

            HStack {
                Spacer()
                Button {
                    viewModel.retryPermissionBlockedWithAdmin()
                } label: {
                    HStack(spacing: 6) {
                        if viewModel.isRunningAdminRemoval {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Image(systemName: "lock.open.fill")
                                .font(.system(size: 11))
                        }
                        Text(
                            viewModel.isRunningAdminRemoval
                                ? "Removing…"
                                : "Remove with Admin Privileges…"
                        )
                        .font(.system(size: 11.5, weight: .semibold))
                    }
                    .foregroundStyle(Color.black.opacity(0.9))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5.5)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(ObsidianTheme.amber)
                    )
                }
                .buttonStyle(.plain)
                .disabled(viewModel.isRunningAdminRemoval)
            }
        }
        .padding(12)
        .obsidianCard(cornerRadius: 12, tint: ObsidianTheme.amber, tintOpacity: 0.14)
    }

    private var failuresReportCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(ObsidianTheme.crimson)

                Text("Skipped or locked items (\(summary.failedItems.count))")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(ObsidianTheme.textPrimary)

                Spacer()
            }

            ForEach(summary.failedItems) { failure in
                VStack(alignment: .leading, spacing: 2) {
                    Text(failure.item.displayPath)
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(Color.white.opacity(0.78))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(failure.item.url.path)

                    Text(failure.reason)
                        .font(.system(size: 10))
                        .foregroundStyle(ObsidianTheme.crimson.opacity(0.9))
                }
            }
        }
        .padding(12)
        .obsidianCard(cornerRadius: 12, tint: ObsidianTheme.crimson, tintOpacity: 0.12)
    }
}
