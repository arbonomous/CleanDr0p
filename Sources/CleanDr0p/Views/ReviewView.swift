import CleanDr0pCore
import SwiftUI

struct ReviewView: View {
    @ObservedObject var viewModel: AppViewModel
    let result: ScanResult

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 10) {
                targetHeaderCard

                if result.isRunning {
                    runningProcessBanner
                }

                if let notice = viewModel.statusNotice {
                    noticeBanner(notice)
                }

                if result.inaccessibleDirectoryCount > 0 {
                    fullDiskAccessHint
                }

                selectionToolbar
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 8)

            Divider()
                .background(Color.white.opacity(0.08))

            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(result.groupedItems, id: \.category) { group in
                        categorySection(category: group.category, items: group.items)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }

            Divider()
                .background(Color.white.opacity(0.1))

            actionBar
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
        }
        .alert(
            "Delete \(result.selectedItems.count) Item\(result.selectedItems.count == 1 ? "" : "s") Permanently?",
            isPresented: $viewModel.showPermanentDeleteConfirmation
        ) {
            Button("Cancel", role: .cancel) {}
            Button("Delete Permanently", role: .destructive) {
                viewModel.performRemoval(mode: .deletePermanently)
            }
        } message: {
            Text("This will immediately erase \(result.selectedItems.count) item\(result.selectedItems.count == 1 ? "" : "s") (\(result.formattedSelectedSize)) without moving them to the Trash. This action cannot be undone.")
        }
    }

    // MARK: - Header & Banners

    private var targetHeaderCard: some View {
        HStack(spacing: 12) {
            Image(nsImage: viewModel.appIcon(for: result.targetURL))
                .resizable()
                .interpolation(.high)
                .frame(width: 48, height: 48)
                .shadow(color: Color.black.opacity(0.35), radius: 4, y: 2)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(result.displayName)
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.95))
                        .lineLimit(1)
                        .truncationMode(.middle)

                    if let version = result.metadata?.shortVersion {
                        Text("v\(version)")
                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(Color.white.opacity(0.55))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .fill(Color.white.opacity(0.08))
                            )
                    }
                }

                if let bundleID = result.metadata?.bundleIdentifier {
                    Text(bundleID)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Color.white.opacity(0.55))
                        .lineLimit(1)
                        .truncationMode(.middle)
                } else {
                    Text(result.targetURL.path)
                        .font(.system(size: 11))
                        .foregroundStyle(Color.white.opacity(0.55))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 2) {
                Text(result.formattedSelectedSize)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.cyan)
                    .monospacedDigit()

                Text("of \(result.formattedTotalSize)")
                    .font(.system(size: 10.5))
                    .foregroundStyle(Color.white.opacity(0.45))
                    .monospacedDigit()
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.white.opacity(0.055))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.09), lineWidth: 1)
                )
        )
    }

    private var runningProcessBanner: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 12.5))
                    .foregroundStyle(Color.orange)

                Text("\(result.displayName) is currently running")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.95))

                Spacer()

                if viewModel.isQuittingApp {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Button("Quit App") {
                        viewModel.quitRunningApps(force: false)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .tint(.orange)

                    Button("Force") {
                        viewModel.quitRunningApps(force: true)
                    }
                    .buttonStyle(.borderless)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.orange.opacity(0.9))
                    .help("Force terminate running process immediately")
                }
            }

            Toggle(isOn: $viewModel.autoQuitBeforeRemoving) {
                Text("Quit automatically before removing")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.white.opacity(0.72))
            }
            .toggleStyle(.checkbox)
            .controlSize(.small)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.orange.opacity(0.12))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.orange.opacity(0.32), lineWidth: 1)
                )
        )
    }

    private func noticeBanner(_ text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "info.circle.fill")
                .font(.system(size: 12))
                .foregroundStyle(Color.yellow)
            Text(text)
                .font(.system(size: 11))
                .foregroundStyle(Color.white.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.yellow.opacity(0.1))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color.yellow.opacity(0.25), lineWidth: 1)
                )
        )
    }

    private var fullDiskAccessHint: some View {
        HStack(spacing: 8) {
            Image(systemName: "lock.fill")
                .font(.system(size: 10.5))
                .foregroundStyle(Color.white.opacity(0.55))

            Text("\(result.inaccessibleDirectoryCount) protected folder\(result.inaccessibleDirectoryCount == 1 ? "" : "s") skipped (no permission).")
                .font(.system(size: 10.5))
                .foregroundStyle(Color.white.opacity(0.58))

            Spacer()

            Button("Full Disk Access…") {
                viewModel.openFullDiskAccessSettings()
            }
            .buttonStyle(.borderless)
            .font(.system(size: 10.5, weight: .medium))
            .foregroundStyle(Color.cyan)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.white.opacity(0.04))
        )
    }

    private var selectionToolbar: some View {
        HStack(spacing: 8) {
            Text("\(result.selectedItems.count) of \(result.items.count) selected")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.62))
                .monospacedDigit()

            Spacer()

            Button("Select All") {
                viewModel.selectAll()
            }
            .buttonStyle(.borderless)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(result.allSelected ? Color.white.opacity(0.3) : Color.cyan)
            .disabled(result.allSelected)

            Text("•")
                .font(.system(size: 10))
                .foregroundStyle(Color.white.opacity(0.25))

            Button("Deselect All") {
                viewModel.deselectAll()
            }
            .buttonStyle(.borderless)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(result.noneSelected ? Color.white.opacity(0.3) : Color.white.opacity(0.7))
            .disabled(result.noneSelected)
        }
        .padding(.horizontal, 2)
    }

    // MARK: - Grouped Checklist

    private func categorySection(category: LeftoverCategory, items: [LeftoverItem]) -> some View {
        let groupSize = items.reduce(Int64(0)) { $0 + $1.sizeBytes }
        let formattedGroupSize = ByteCountFormatter.string(fromByteCount: groupSize, countStyle: .file)
        let badgeColor = color(for: category)

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: category.symbolName)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(badgeColor)

                Text(category.rawValue)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.85))

                Text("\(items.count)")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.5))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Color.white.opacity(0.08))
                    )

                Spacer()

                Text(formattedGroupSize)
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.48))
                    .monospacedDigit()
            }
            .padding(.horizontal, 4)

            VStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    itemRow(item, badgeColor: badgeColor)

                    if index < items.count - 1 {
                        Divider()
                            .background(Color.white.opacity(0.06))
                            .padding(.leading, 34)
                    }
                }
            }
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.white.opacity(0.045))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.07), lineWidth: 1)
                    )
            )
        }
    }

    private func itemRow(_ item: LeftoverItem, badgeColor: Color) -> some View {
        HStack(alignment: .center, spacing: 10) {
            Button {
                viewModel.toggleSelection(for: item.id)
            } label: {
                Image(systemName: item.isSelected ? "checkmark.square.fill" : "square")
                    .font(.system(size: 15))
                    .foregroundStyle(item.isSelected ? Color.cyan : Color.white.opacity(0.32))
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(item.displayName)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(item.isSelected ? Color.white.opacity(0.93) : Color.white.opacity(0.48))
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Text(item.category.rawValue)
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(badgeColor.opacity(item.isSelected ? 0.95 : 0.5))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(badgeColor.opacity(item.isSelected ? 0.16 : 0.08))
                        )

                    if item.requiresAdminLikely {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 9.5))
                            .foregroundStyle(Color.orange.opacity(0.85))
                            .help("May require administrator privileges to remove")
                    }
                }

                Text(item.displayPath)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(item.isSelected ? 0.48 : 0.28))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(item.url.path)
            }

            Spacer(minLength: 6)

            Text(item.formattedSize)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(item.isSelected ? Color.white.opacity(0.75) : Color.white.opacity(0.35))
                .monospacedDigit()

            Button {
                viewModel.revealInFinder(item.url)
            } label: {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.45))
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Reveal in Finder")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .onTapGesture {
            viewModel.toggleSelection(for: item.id)
        }
    }

    // MARK: - Action Bar

    private var actionBar: some View {
        HStack(spacing: 10) {
            Button("Cancel") {
                viewModel.resetToDropZone()
            }
            .keyboardShortcut(.cancelAction)
            .buttonStyle(.bordered)
            .controlSize(.regular)

            Spacer()

            Button {
                viewModel.showPermanentDeleteConfirmation = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "trash.slash.fill")
                        .font(.system(size: 11))
                    Text("Delete Permanently")
                }
            }
            .buttonStyle(.bordered)
            .tint(.red)
            .controlSize(.regular)
            .disabled(result.noneSelected || viewModel.isQuittingApp)

            Button {
                viewModel.performRemoval(mode: .moveToTrash)
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "trash.fill")
                        .font(.system(size: 11))
                    Text("Move to Trash")
                }
            }
            .keyboardShortcut(.defaultAction)
            .buttonStyle(.borderedProminent)
            .tint(.cyan)
            .controlSize(.regular)
            .disabled(result.noneSelected || viewModel.isQuittingApp)
        }
    }

    // MARK: - Category Badge Colors

    private func color(for category: LeftoverCategory) -> Color {
        switch category {
        case .app: return .cyan
        case .folder, .file: return .blue
        case .applicationSupport: return .indigo
        case .caches, .systemCaches: return .orange
        case .preferences: return .purple
        case .containers, .groupContainers: return .teal
        case .savedState: return .mint
        case .webKit, .cookies: return .pink
        case .logs: return .gray
        case .launchAgents, .launchDaemons: return .red
        case .helperTools: return .yellow
        case .scripts: return .green
        }
    }
}
