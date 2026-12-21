import CleanDr0pCore
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        ZStack {
            VisualEffectBackground(material: .hudWindow, blendingMode: .behindWindow, state: .active)
                .ignoresSafeArea()

            Color.black.opacity(0.24)
                .background(.ultraThinMaterial)
                .ignoresSafeArea()

            WindowConfigurator()
                .frame(width: 0, height: 0)

            VStack(spacing: 0) {
                headerBar

                Divider()
                    .background(Color.white.opacity(0.08))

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
                .animation(.easeInOut(duration: 0.18), value: stateAnimationKey)
            }
        }
        .preferredColorScheme(.dark)
        .frame(minWidth: 460, idealWidth: 480, maxWidth: 640, minHeight: 540, idealHeight: 560, maxHeight: 860)
        .onDrop(of: [.fileURL], isTargeted: $viewModel.isTargetedForDrop) { providers in
            FileDropHelper.handleDrop(providers: providers) { urls in
                viewModel.handleDroppedURLs(urls)
            }
        }
    }

    private var headerBar: some View {
        HStack(spacing: 10) {
            // Leave breathing room for standard macOS traffic light buttons.
            Spacer()
                .frame(width: 68)

            HStack(spacing: 7) {
                Image(systemName: "sparkles")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.cyan)

                Text("CleanDr0p")
                    .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.95))
            }

            Spacer()

            if case .review = viewModel.screenState {
                Button("New Scan") {
                    viewModel.resetToDropZone()
                }
                .buttonStyle(.borderless)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.65))
                .help("Cancel current review and return to Drop Zone")
            } else {
                Text("v1.0")
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.45))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(Color.white.opacity(0.08))
                    )
            }
        }
        .padding(.trailing, 16)
        .frame(height: 40)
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

    var body: some View {
        VStack(spacing: 16) {
            ProgressView()
                .controlSize(.large)
                .tint(.cyan)

            VStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.92))
                    .multilineTextAlignment(.center)

                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(Color.white.opacity(0.55))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 320)
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
