import CleanDr0pCore
import SwiftUI

struct SummaryView: View {
    @ObservedObject var viewModel: AppViewModel
    let summary: RemovalSummary

    var body: some View {
        VStack(spacing: 16) {
            Spacer(minLength: 8)

            VStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(summary.hasFailures ? Color.orange.opacity(0.18) : Color.green.opacity(0.18))
                        .frame(width: 72, height: 72)

                    Image(systemName: summary.hasFailures ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                        .font(.system(size: 38))
                        .foregroundStyle(summary.hasFailures ? Color.orange : Color.green)
                }

                Text(headlineText)
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.96))
                    .multilineTextAlignment(.center)

                HStack(spacing: 8) {
                    Text(summary.mode.displayTitle)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(summary.mode == .moveToTrash ? Color.cyan : Color.red.opacity(0.9))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(
                                    summary.mode == .moveToTrash
                                        ? Color.cyan.opacity(0.16)
                                        : Color.red.opacity(0.16)
                                )
                        )

                    if summary.usedAdminPrivileges {
                        Text("Admin Authorized")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Color.orange)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(Color.orange.opacity(0.15))
                            )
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
                    .foregroundStyle(Color.white.opacity(0.6))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 320)
            }

            Spacer(minLength: 8)

            VStack(spacing: 10) {
                Button {
                    viewModel.resetToDropZone()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 12, weight: .semibold))
                        Text("Clean Another Item")
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 6)
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .tint(.cyan)
                .controlSize(.large)

                Text("Or drop another .app or folder directly onto this window")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.white.opacity(0.42))
            }
            .padding(.bottom, 8)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 18)
    }

    private var headlineText: String {
        let itemWord = summary.removedCount == 1 ? "item" : "items"
        return "Removed \(summary.removedCount) \(itemWord) • Freed \(summary.formattedFreedSize)"
    }

    private var permissionFallbackCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 12.5))
                    .foregroundStyle(Color.orange)

                Text("\(summary.permissionBlockedItems.count) item\(summary.permissionBlockedItems.count == 1 ? "" : "s") need administrator privileges")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.92))

                Spacer()
            }

            VStack(alignment: .leading, spacing: 5) {
                ForEach(summary.permissionBlockedItems) { item in
                    Text(item.displayPath)
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(Color.white.opacity(0.65))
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
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)
                .controlSize(.small)
                .disabled(viewModel.isRunningAdminRemoval)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color.orange.opacity(0.12))
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(Color.orange.opacity(0.32), lineWidth: 1)
                )
        )
    }

    private var failuresReportCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.red.opacity(0.9))

                Text("Skipped or locked items (\(summary.failedItems.count))")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.9))

                Spacer()
            }

            ForEach(summary.failedItems) { failure in
                VStack(alignment: .leading, spacing: 2) {
                    Text(failure.item.displayPath)
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(Color.white.opacity(0.75))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(failure.item.url.path)

                    Text(failure.reason)
                        .font(.system(size: 10))
                        .foregroundStyle(Color.red.opacity(0.85))
                }
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color.red.opacity(0.1))
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(Color.red.opacity(0.28), lineWidth: 1)
                )
        )
    }
}
