import CleanDr0pCore
import SwiftUI

struct ReviewView: View {
    @ObservedObject var viewModel: AppViewModel
    let result: ScanResult
    @State private var hoveredItemID: UUID?
    @State private var isRelatedExpanded: Bool = false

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
                    ForEach(result.groupedHighConfidenceItems, id: \.category) { group in
                        categorySection(category: group.category, items: group.items)
                    }

                    if result.totalPossibleItemsCount > 0 {
                        possiblyRelatedSection
                            .padding(.top, 4)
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

                if result.isMultiTarget {
                    Image(systemName: "square.stack.fill")
                        .font(.system(size: 24, weight: .medium))
                        .foregroundStyle(ObsidianTheme.accentGradient)
                        .shadow(color: ObsidianTheme.cyan.opacity(0.35), radius: 6, y: 2)
                } else {
                    Image(nsImage: viewModel.appIcon(for: result.targetURL))
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 44, height: 44)
                        .shadow(color: Color.black.opacity(0.45), radius: 5, y: 2)
                }
            }

            VStack(alignment: .leading, spacing: 3.5) {
                HStack(spacing: 6) {
                    Text(result.displayName)
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .foregroundStyle(ObsidianTheme.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    if let version = result.metadata?.shortVersion, !result.isMultiTarget {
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

                if result.isMultiTarget {
                    let names = result.targetURLs.prefix(3).map { $0.lastPathComponent }.joined(separator: ", ")
                    let suffix = result.targetURLs.count > 3 ? " +\(result.targetURLs.count - 3) more" : ""
                    Text(names + suffix)
                        .font(.system(size: 10.5))
                        .foregroundStyle(ObsidianTheme.textTertiary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                } else if let bundleID = result.metadata?.bundleIdentifier {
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

                if !result.projectEcosystems.isEmpty {
                    HStack(spacing: 4) {
                        ForEach(result.projectEcosystems.prefix(5), id: \.self) { ecosystem in
                            Text(ecosystem)
                                .font(.system(size: 9, weight: .semibold, design: .rounded))
                                .foregroundStyle(ObsidianTheme.cyanBright.opacity(0.9))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(
                                    Capsule()
                                        .fill(ObsidianTheme.cyan.opacity(0.14))
                                        .overlay(
                                            Capsule()
                                                .strokeBorder(ObsidianTheme.cyan.opacity(0.28), lineWidth: 0.6)
                                        )
                                )
                        }
                    }
                    .padding(.top, 1)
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

                Text(result.isMultiTarget ? "One or more selected apps are running" : "\(result.displayName) is currently running")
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
        let highCount = result.highConfidenceItems.count
        let highSelected = result.highConfidenceItems.filter { $0.isSelected }.count

        return HStack(spacing: 8) {
            Text("Matched & Linked • \(highSelected)/\(highCount) selected")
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
            .foregroundStyle(result.noneHighConfidenceSelected ? Color.white.opacity(0.28) : ObsidianTheme.textSecondary)
            .disabled(result.noneHighConfidenceSelected)
        }
        .padding(.horizontal, 2)
    }

    // MARK: - Grouped High-Confidence Checklist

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
                    itemRow(item, badgeColor: badgeColor, isPossibleSection: false)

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

    // MARK: - Collapsible Possibly Related Section

    private var possiblyRelatedSection: some View {
        let visibleItems = result.visiblePossibleItems
        let selectedVisibleCount = visibleItems.filter { $0.isSelected }.count

        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                Button {
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                        isRelatedExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: isRelatedExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(ObsidianTheme.amber)
                            .frame(width: 12)

                        Text("Possibly Related")
                            .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(ObsidianTheme.textPrimary)

                        Text("\(visibleItems.count)")
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(ObsidianTheme.amber)
                            .padding(.horizontal, 5.5)
                            .padding(.vertical, 1)
                            .background(
                                Capsule()
                                    .fill(ObsidianTheme.amber.opacity(0.16))
                            )
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Spacer()

                if result.hasTemporalPossibleItems {
                    temporalWindowSwitcher
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 8)
            .obsidianCard(cornerRadius: 10, tint: ObsidianTheme.amber, tintOpacity: 0.08)

            if isRelatedExpanded {
                VStack(spacing: 0) {
                    HStack(spacing: 8) {
                        Text(selectedVisibleCount > 0
                             ? "\(selectedVisibleCount) related selected"
                             : "Unchecked by default — review before removing")
                            .font(.system(size: 10.2, weight: .medium))
                            .foregroundStyle(selectedVisibleCount > 0 ? ObsidianTheme.amber : ObsidianTheme.textTertiary)

                        Spacer()

                        if !visibleItems.isEmpty {
                            Button("Select All") {
                                viewModel.selectAllVisiblePossible()
                            }
                            .buttonStyle(.borderless)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(result.allVisiblePossibleSelected ? Color.white.opacity(0.28) : ObsidianTheme.amber)
                            .disabled(result.allVisiblePossibleSelected)

                            Text("•")
                                .font(.system(size: 9))
                                .foregroundStyle(Color.white.opacity(0.2))

                            Button("Clear") {
                                viewModel.deselectAllVisiblePossible()
                            }
                            .buttonStyle(.borderless)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(result.noneVisiblePossibleSelected ? Color.white.opacity(0.28) : ObsidianTheme.textSecondary)
                            .disabled(result.noneVisiblePossibleSelected)
                        }
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)

                    Rectangle()
                        .fill(Color.white.opacity(0.06))
                        .frame(height: 0.7)

                    if visibleItems.isEmpty {
                        emptyInWindowNotice
                    } else {
                        ForEach(Array(visibleItems.enumerated()), id: \.element.id) { index, item in
                            itemRow(item, badgeColor: color(for: item.category), isPossibleSection: true)

                            if index < visibleItems.count - 1 {
                                Rectangle()
                                    .fill(Color.white.opacity(0.055))
                                    .frame(height: 0.7)
                                    .padding(.leading, 38)
                            }
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                .obsidianCard(cornerRadius: 11, tint: ObsidianTheme.amber, tintOpacity: 0.04)
            }
        }
    }

    private var temporalWindowSwitcher: some View {
        HStack(spacing: 2) {
            ForEach(TemporalWindow.allCases) { window in
                let isActive = result.temporalWindow == window
                let count = result.possibleItemCount(for: window)

                Button {
                    viewModel.setTemporalWindow(window)
                } label: {
                    Text(count > 0 ? "\(window.label) \(count)" : window.label)
                        .font(.system(size: 9.5, weight: isActive ? .bold : .medium, design: .monospaced))
                        .foregroundStyle(isActive ? Color.black.opacity(0.9) : ObsidianTheme.textSecondary)
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 3)
                        .background(
                            Capsule()
                                .fill(isActive ? ObsidianTheme.amber : Color.clear)
                        )
                }
                .buttonStyle(.plain)
                .help("Show items created within \(window.label) of the dropped item")
            }
        }
        .padding(2)
        .background(
            Capsule()
                .fill(Color.black.opacity(0.32))
                .overlay(
                    Capsule()
                        .strokeBorder(Color.white.opacity(0.1), lineWidth: 0.6)
                )
        )
    }

    private var emptyInWindowNotice: some View {
        let oneHourCount = result.possibleItemCount(for: .oneHour)
        let dayCount = result.possibleItemCount(for: .twentyFourHours)

        return HStack(spacing: 8) {
            Image(systemName: "clock.fill")
                .font(.system(size: 11))
                .foregroundStyle(ObsidianTheme.textTertiary)

            Text("No matches within \(result.temporalWindow.label).")
                .font(.system(size: 11))
                .foregroundStyle(ObsidianTheme.textSecondary)

            Spacer()

            if result.temporalWindow == .fifteenMinutes && oneHourCount > 0 {
                Button("Widen to ±1h (\(oneHourCount))") {
                    viewModel.setTemporalWindow(.oneHour)
                }
                .buttonStyle(.borderless)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(ObsidianTheme.amber)
            } else if result.temporalWindow != .twentyFourHours && dayCount > 0 {
                Button("Widen to ±24h (\(dayCount))") {
                    viewModel.setTemporalWindow(.twentyFourHours)
                }
                .buttonStyle(.borderless)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(ObsidianTheme.amber)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 12)
    }

    // MARK: - Item Row

    private func itemRow(_ item: LeftoverItem, badgeColor: Color, isPossibleSection: Bool) -> some View {
        let isHovered = hoveredItemID == item.id
        let checkGradient = isPossibleSection
            ? LinearGradient(colors: [ObsidianTheme.amber, Color(red: 0.92, green: 0.55, blue: 0.14)], startPoint: .top, endPoint: .bottom)
            : ObsidianTheme.primaryButtonGradient
        let checkBorderColor = isPossibleSection ? ObsidianTheme.amber.opacity(0.75) : ObsidianTheme.cyanBright.opacity(0.6)

        return HStack(alignment: .center, spacing: 10) {
            Button {
                viewModel.toggleSelection(for: item.id)
            } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(
                            item.isSelected
                                ? AnyShapeStyle(checkGradient)
                                : AnyShapeStyle(Color.white.opacity(0.04))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .strokeBorder(
                                    item.isSelected ? checkBorderColor : Color.white.opacity(0.24),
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
                HStack(spacing: 5) {
                    Text(item.displayName)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(item.isSelected ? ObsidianTheme.textPrimary : (isPossibleSection ? ObsidianTheme.textSecondary : ObsidianTheme.textTertiary))
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Text(isPossibleSection ? item.matchReason : item.category.rawValue)
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(badgeColor.opacity(item.isSelected ? 0.95 : 0.65))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(badgeColor.opacity(item.isSelected ? 0.16 : 0.09))
                        )
                        .lineLimit(1)

                    if let deltaText = item.formattedCreationDelta {
                        Text(deltaText)
                            .font(.system(size: 8.8, weight: .semibold, design: .monospaced))
                            .foregroundStyle(ObsidianTheme.amber.opacity(item.isSelected ? 0.95 : 0.78))
                            .padding(.horizontal, 4.5)
                            .padding(.vertical, 1.5)
                            .background(
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .fill(ObsidianTheme.amber.opacity(0.12))
                            )
                            .lineLimit(1)
                    }

                    if item.requiresAdminLikely {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 9.5))
                            .foregroundStyle(ObsidianTheme.amber.opacity(0.9))
                            .help("May require administrator privileges to remove")
                    }
                }

                Text(item.displayPath)
                    .font(.system(size: 10.2, design: .monospaced))
                    .foregroundStyle(item.isSelected ? ObsidianTheme.textTertiary : Color.white.opacity(0.28))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help("\(item.matchReason) — \(item.url.path)")
            }

            Spacer(minLength: 6)

            Text(item.formattedSize)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(item.isSelected ? Color.white.opacity(0.78) : Color.white.opacity(0.38))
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
        case .developerData: return Color(red: 0.30, green: 0.72, blue: 1.0)
        case .editorState: return Color(red: 0.54, green: 0.58, blue: 1.0)
        case .agentState: return Color(red: 0.96, green: 0.56, blue: 0.36)
        case .dotfiles: return Color(red: 0.68, green: 0.76, blue: 0.86)
        case .symlinks: return Color(red: 0.28, green: 0.90, blue: 0.78)
        case .relatedFiles: return Color(red: 0.82, green: 0.64, blue: 1.0)
        case .timeCorrelated: return ObsidianTheme.amber
        }
    }
}
