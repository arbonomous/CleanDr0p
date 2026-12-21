import CleanDr0pCore
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        ZStack {
            VisualEffectBackground(material: .hudWindow, blendingMode: .behindWindow, state: .active)
                .ignoresSafeArea()

            LinearGradient(
                colors: [
                    ObsidianTheme.canvasTop.opacity(0.84),
                    ObsidianTheme.canvasBottom.opacity(0.92)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            // Reactive top radial ambient spotlight (Raycast-inspired Obsidian Glass).
            RadialGradient(
                colors: [
                    ObsidianTheme.cyan.opacity(viewModel.isTargetedForDrop ? 0.28 : 0.11),
                    ObsidianTheme.teal.opacity(viewModel.isTargetedForDrop ? 0.12 : 0.03),
                    Color.clear
                ],
                center: .top,
                startRadius: 12,
                endRadius: viewModel.isTargetedForDrop ? 380 : 300
            )
            .ignoresSafeArea()
            .animation(.spring(response: 0.35, dampingFraction: 0.8), value: viewModel.isTargetedForDrop)

            WindowConfigurator()
                .frame(width: 0, height: 0)

            VStack(spacing: 0) {
                headerBar

                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [Color.clear, Color.white.opacity(0.11), Color.clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(height: 0.75)

                ZStack {
                    switch viewModel.screenState {
                    case .dropZone:
                        DropZoneView(viewModel: viewModel)
                            .transition(.opacity)
                    case .scanning(let targetName):
                        ProgressStateView(
                            title: "Scanning \(targetName)…",
                            subtitle: "Checking app bundle and macOS Library directories for leftovers."
                        )
                        .transition(.opacity)
                    case .review(let result):
                        ReviewView(viewModel: viewModel, result: result)
                            .transition(.opacity)
                    case .removing(let targetName, let mode):
                        ProgressStateView(
                            title: mode == .moveToTrash
                                ? "Moving \(targetName) to Trash…"
                                : "Deleting \(targetName)…",
                            subtitle: mode == .moveToTrash
                                ? "Safely transferring selected items to the Trash."
                                : "Permanently removing selected items from disk."
                        )
                        .transition(.opacity)
                    case .summary(let summary):
                        SummaryView(viewModel: viewModel, summary: summary)
                            .transition(.opacity)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .animation(.easeInOut(duration: 0.2), value: stateAnimationKey)
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            viewModel.isTargetedForDrop ? ObsidianTheme.cyan.opacity(0.55) : Color.white.opacity(0.14),
                            Color.white.opacity(0.04)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.75
                )
                .allowsHitTesting(false)
                .ignoresSafeArea()
        )
        .preferredColorScheme(.dark)
        .frame(minWidth: 460, idealWidth: 488, maxWidth: 640, minHeight: 540, idealHeight: 580, maxHeight: 860)
        .onDrop(of: [.fileURL], isTargeted: $viewModel.isTargetedForDrop) { providers in
            FileDropHelper.handleDrop(providers: providers) { urls in
                viewModel.handleDroppedURLs(urls)
            }
        }
        .task {
            viewModel.performLaunchUpdateCheckIfNeeded()
        }
    }

    private var headerBar: some View {
        HStack(spacing: 10) {
            // Clear macOS window traffic lights.
            Spacer()
                .frame(width: 68)

            HStack(spacing: 7) {
                CleanDropMark(size: 13)

                Text("CleanDr0p")
                    .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(ObsidianTheme.textPrimary)
            }

            Spacer()

            HStack(spacing: 7) {
                if case .review = viewModel.screenState {
                    Button {
                        viewModel.resetToDropZone()
                    } label: {
                        Text("New Scan")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(ObsidianTheme.textSecondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                Capsule()
                                    .fill(Color.white.opacity(0.06))
                                    .overlay(
                                        Capsule()
                                            .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.7)
                                    )
                            )
                    }
                    .buttonStyle(.plain)
                    .help("Cancel current review and return to Drop Zone")
                }

                updatePillButton
                    .popover(isPresented: $viewModel.showUpdatePopover, arrowEdge: .bottom) {
                        UpdatePopoverView(viewModel: viewModel)
                    }
            }
        }
        .padding(.trailing, 14)
        .frame(height: 44)
    }

    private var updatePillButton: some View {
        let hasUpdate = viewModel.updateStatus.hasAvailableUpdate

        return Button {
            viewModel.handleUpdateButtonClick()
        } label: {
            HStack(spacing: 5) {
                switch viewModel.updateStatus {
                case .checking, .verifying, .installing:
                    ProgressView()
                        .controlSize(.mini)
                        .tint(ObsidianTheme.cyan)
                    Text("Checking")
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(ObsidianTheme.textSecondary)

                case .downloading(_, let progress):
                    ProgressView()
                        .controlSize(.mini)
                        .tint(ObsidianTheme.cyan)
                    Text("\(Int((min(1.0, max(0.0, progress)) * 100).rounded()))%")
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(ObsidianTheme.cyan)
                        .monospacedDigit()

                case .available:
                    Circle()
                        .fill(ObsidianTheme.cyanBright)
                        .frame(width: 6, height: 6)
                        .shadow(color: ObsidianTheme.cyan, radius: 4)
                    Text("Update")
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(ObsidianTheme.cyanBright)

                case .upToDate, .localAhead:
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(ObsidianTheme.emerald.opacity(0.88))
                    Text("v\(viewModel.currentBuildInfo.version)")
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(ObsidianTheme.textSecondary)

                case .failed:
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 9.5))
                        .foregroundStyle(ObsidianTheme.amber)
                    Text("Update")
                        .font(.system(size: 10.5, weight: .medium, design: .rounded))
                        .foregroundStyle(ObsidianTheme.amber)

                case .idle:
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(ObsidianTheme.textSecondary)
                    Text("Update")
                        .font(.system(size: 10.5, weight: .medium, design: .rounded))
                        .foregroundStyle(ObsidianTheme.textSecondary)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 4.5)
            .background(
                Capsule()
                    .fill(hasUpdate ? ObsidianTheme.cyan.opacity(0.18) : Color.white.opacity(0.06))
                    .overlay(
                        Capsule()
                            .strokeBorder(
                                hasUpdate ? ObsidianTheme.cyan.opacity(0.65) : Color.white.opacity(0.11),
                                lineWidth: hasUpdate ? 1.0 : 0.75
                            )
                    )
            )
            .shadow(color: hasUpdate ? ObsidianTheme.cyan.opacity(0.28) : Color.clear, radius: 8)
        }
        .buttonStyle(.plain)
        .help("Check for updates on GitHub (⌘U)")
    }

    private var stateAnimationKey: String {
        switch viewModel.screenState {
        case .dropZone: return "dropZone"
        case .scanning(let name): return "scanning-\(name)"
        case .review(let result): return "review-\(result.id.uuidString)"
        case .removing(let name, let mode): return "removing-\(name)-\(mode.rawValue)"
        case .summary(let summary): return "summary-\(summary.removedCount)-\(summary.usedAdminPrivileges)"
        }
    }
}

private struct ProgressStateView: View {
    let title: String
    let subtitle: String
    @State private var isSpinning: Bool = false

    var body: some View {
        VStack(spacing: 22) {
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.07), lineWidth: 2)
                    .frame(width: 78, height: 78)

                Circle()
                    .trim(from: 0.0, to: 0.34)
                    .stroke(
                        AngularGradient(
                            colors: [Color.clear, ObsidianTheme.cyan, ObsidianTheme.cyanBright],
                            center: .center
                        ),
                        style: StrokeStyle(lineWidth: 2.5, lineCap: .round)
                    )
                    .frame(width: 78, height: 78)
                    .rotationEffect(.degrees(isSpinning ? 360 : 0))

                CleanDropMark(size: 24)
            }
            .onAppear {
                withAnimation(.linear(duration: 1.35).repeatForever(autoreverses: false)) {
                    isSpinning = true
                }
            }

            VStack(spacing: 7) {
                Text(title)
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(ObsidianTheme.textPrimary)
                    .multilineTextAlignment(.center)

                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(ObsidianTheme.textSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 300)
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
