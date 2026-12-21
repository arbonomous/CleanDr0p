import CleanDr0pCore
import SwiftUI

struct ReviewView: View {
    @ObservedObject var viewModel: AppViewModel
    let result: ScanResult
    @State private var hoveredItemID: UUID?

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

            Rectangle()
                .fill(ObsidianTheme.hairline)
                .frame(height: 0.75)

            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(result.groupedItems, id: \.category) { group in
                        categorySection(category: group.category, items: group.items)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }

            Rectangle()
                .fill(ObsidianTheme.hairline)
                .frame(height: 0.75)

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
        HStack(spacing: 13) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.white.opacity(0.06))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.75)
                    )
                    .frame(width: 54, height: 54)

                Image(nsImage: viewModel.appIcon(for: result.targetURL))
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 44, height: 44)
                    .shadow(color: Color.black.opacity(0.45), radius: 5, y: 2)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(result.displayName)
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .foregroundStyle(ObsidianTheme.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    if let version = result.metadata?.shortVersion {
                        Text("v\(version)")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(ObsidianTheme.textSecondary)
                            .padding(.horizontal, 5.5)
                            .padding(.vertical, 1.5)
                            .background(
                                RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                    .fill(Color.white.opacity(0.08))
                            )
                    }
                }

                if let bundleID = result.metadata?.bundleIdentifier {
                    Text(bundleID)
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(ObsidianTheme.textTertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                } else {
                    Text(result.targetURL.path)
                        .font(.system(size: 10.5))
                        .foregroundStyle(ObsidianTheme.textTertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 2) {
                Text(result.formattedSelectedSize)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(ObsidianTheme.cyanBright)
                    .shadow(color: ObsidianTheme.cyan.opacity(0.35), radius: 6)
                    .monospacedDigit()

                Text("of \(result.formattedTotalSize)")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(ObsidianTheme.textTertiary)
                    .monospacedDigit()
            }
        }
        .padding(12)
        .obsidianCard(cornerRadius: 14, tintOpacity: 0.06)
    }

    private var runningProcessBanner: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 12.5))
                    .foregroundStyle(ObsidianTheme.amber)

                Text("\(result.displayName) is currently running")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(ObsidianTheme.textPrimary)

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
                    .tint(ObsidianTheme.amber)

                    Button("Force") {
                        viewModel.quitRunningApps(force: true)
                    }
                    .buttonStyle(.borderless)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(ObsidianTheme.amber.opacity(0.9))
                    .help("Force terminate running process immediately")
                }
            }

            Toggle(isOn: $viewModel.autoQuitBeforeRemoving) {
                Text("Quit automatically before removing")
                    .font(.system(size: 11))
                    .foregroundStyle(ObsidianTheme.textSecondary)
            }
            .toggleStyle(.checkbox)
            .controlSize(.small)
        }
        .padding(11)
        .obsidianCard(cornerRadius: 11, tint: ObsidianTheme.amber, tintOpacity: 0.14)
    }

    private func noticeBanner(_ text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "info.circle.fill")
                .font(.system(size: 12))
                .foregroundStyle(ObsidianTheme.amber)
            Text(text)
                .font(.system(size: 11))
                .foregroundStyle(Color.white.opacity(0.88))
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
        }
        .padding(9)
        .obsidianCard(cornerRadius: 9, tint: ObsidianTheme.amber, tintOpacity: 0.1)
    }

    private var fullDiskAccessHint: some View {
        HStack(spacing: 8) {
            Image(systemName: "lock.fill")
                .font(.system(size: 10))
                .foregroundStyle(ObsidianTheme.textTertiary)

            Text("\(result.inaccessibleDirectoryCount) protected folder\(result.inaccessibleDirectoryCount == 1 ? "" : "s") skipped (no permission).")
                .font(.system(size: 10.5))
                .foregroundStyle(ObsidianTheme.textSecondary)

            Spacer()

            Button("Full Disk Access…") {
                viewModel.openFullDiskAccessSettings()
            }
            .buttonStyle(.borderless)
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(ObsidianTheme.cyan)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6.5)
        .obsidianCard(cornerRadius: 8, tintOpacity: 0.03)
    }

    private var selectionToolbar: some View {
        HStack(spacing: 8) {
            Text("\(result.selectedItems.count) of \(result.items.count) selected")
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(ObsidianTheme.textSecondary)
                .monospacedDigit()

            Spacer()

            Button("Select All") {
                viewModel.selectAll()
            }
            .buttonStyle(.borderless)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(result.allSelected ? Color.white.opacity(0.28) : ObsidianTheme.cyan)
            .disabled(result.allSelected)

            Text("•")
                .font(.system(size: 10))
                .foregroundStyle(Color.white.opacity(0.2))

            Button("Deselect All") {
                viewModel.deselectAll()
            }
            .buttonStyle(.borderless)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(result.noneSelected ? Color.white.opacity(0.28) : ObsidianTheme.textSecondary)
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
            HStack(spacing: 7) {
                Circle()
                    .fill(badgeColor)
                    .frame(width: 6.5, height: 6.5)
                    .shadow(color: badgeColor.opacity(0.75), radius: 3)

                Text(category.rawValue)
                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.88))

                Text("\(items.count)")
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(ObsidianTheme.textSecondary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(
                        Capsule()
                            .fill(Color.white.opacity(0.08))
                    )

                Spacer()

                Text(formattedGroupSize)
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(ObsidianTheme.textTertiary)
                    .monospacedDigit()
            }
            .padding(.horizontal, 4)

            VStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    itemRow(item, badgeColor: badgeColor)

                    if index < items.count - 1 {
                        Rectangle()
                            .fill(Color.white.opacity(0.055))
                            .frame(height: 0.7)
                            .padding(.leading, 38)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            .obsidianCard(cornerRadius: 11, tintOpacity: 0.045)
        }
    }

    private func itemRow(_ item: LeftoverItem, badgeColor: Color) -> some View {
        let isHovered = hoveredItemID == item.id

        return HStack(alignment: .center, spacing: 10) {
            Button {
                viewModel.toggleSelection(for: item.id)
            } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(
                            item.isSelected
                                ? AnyShapeStyle(ObsidianTheme.primaryButtonGradient)
                                : AnyShapeStyle(Color.white.opacity(0.04))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .strokeBorder(
                                    item.isSelected ? ObsidianTheme.cyanBright.opacity(0.6) : Color.white.opacity(0.24),
                                    lineWidth: 0.9
                                )
                        )
                        .frame(width: 16, height: 16)

                    if item.isSelected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(Color.black.opacity(0.88))
                    }
                }
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 2.5) {
                HStack(spacing: 6) {
                    Text(item.displayName)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(item.isSelected ? ObsidianTheme.textPrimary : ObsidianTheme.textTertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Text(item.category.rawValue)
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(badgeColor.opacity(item.isSelected ? 0.95 : 0.48))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(badgeColor.opacity(item.isSelected ? 0.16 : 0.07))
                        )

                    if item.requiresAdminLikely {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 9.5))
                            .foregroundStyle(ObsidianTheme.amber.opacity(0.9))
                            .help("May require administrator privileges to remove")
                    }
                }

                Text(item.displayPath)
                    .font(.system(size: 10.2, design: .monospaced))
                    .foregroundStyle(item.isSelected ? ObsidianTheme.textTertiary : Color.white.opacity(0.24))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(item.url.path)
            }

            Spacer(minLength: 6)

            Text(item.formattedSize)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(item.isSelected ? Color.white.opacity(0.78) : Color.white.opacity(0.32))
                .monospacedDigit()

            Button {
                viewModel.revealInFinder(item.url)
            } label: {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(isHovered ? ObsidianTheme.cyan : Color.white.opacity(0.35))
                    .frame(width: 22, height: 22)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(isHovered ? Color.white.opacity(0.08) : Color.clear)
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .opacity(isHovered ? 1.0 : 0.52)
            .help("Reveal in Finder")
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8.5)
        .background(isHovered ? Color.white.opacity(0.045) : Color.clear)
        .contentShape(Rectangle())
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                if hovering {
                    hoveredItemID = item.id
                } else if hoveredItemID == item.id {
                    hoveredItemID = nil
                }
            }
        }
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
                        .font(.system(size: 12, weight: .medium))
                }
                .foregroundStyle(result.noneSelected ? Color.white.opacity(0.3) : ObsidianTheme.crimson)
                .padding(.horizontal, 12)
                .padding(.vertical, 6.5)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(ObsidianTheme.crimson.opacity(result.noneSelected ? 0.04 : 0.12))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(
                                    ObsidianTheme.crimson.opacity(result.noneSelected ? 0.14 : 0.34),
                                    lineWidth: 0.85
                                )
                        )
                )
            }
            .buttonStyle(.plain)
            .disabled(result.noneSelected || viewModel.isQuittingApp)

            Button {
                viewModel.performRemoval(mode: .moveToTrash)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "trash.fill")
                        .font(.system(size: 11))
                    Text("Move to Trash")
                        .font(.system(size: 12, weight: .semibold))
                }
                .foregroundStyle(result.noneSelected ? Color.white.opacity(0.45) : Color.black.opacity(0.9))
                .padding(.horizontal, 14)
                .padding(.vertical, 6.5)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(
                            result.noneSelected
                                ? AnyShapeStyle(Color.white.opacity(0.1))
                                : AnyShapeStyle(ObsidianTheme.primaryButtonGradient)
                        )
                )
                .shadow(
                    color: result.noneSelected ? Color.clear : ObsidianTheme.cyan.opacity(0.28),
                    radius: 8,
                    y: 2
                )
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.defaultAction)
            .disabled(result.noneSelected || viewModel.isQuittingApp)
        }
    }

    // MARK: - Category Badge Colors

    private func color(for category: LeftoverCategory) -> Color {
        switch category {
        case .app: return ObsidianTheme.cyan
        case .folder, .file: return Color(red: 0.35, green: 0.65, blue: 1.0)
        case .applicationSupport: return Color(red: 0.56, green: 0.50, blue: 1.0)
        case .caches, .systemCaches: return ObsidianTheme.amber
        case .preferences: return Color(red: 0.78, green: 0.48, blue: 1.0)
        case .containers, .groupContainers: return Color(red: 0.22, green: 0.84, blue: 0.76)
        case .savedState: return ObsidianTheme.emerald
        case .webKit, .cookies: return Color(red: 0.98, green: 0.42, blue: 0.68)
        case .logs: return Color.white.opacity(0.55)
        case .launchAgents, .launchDaemons: return ObsidianTheme.crimson
        case .helperTools: return Color(red: 0.96, green: 0.84, blue: 0.28)
        case .scripts: return Color(red: 0.42, green: 0.92, blue: 0.48)
        }
    }
}
