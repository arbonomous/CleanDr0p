import SwiftUI

struct DropZoneView: View {
    @ObservedObject var viewModel: AppViewModel
    @State private var isBreathing: Bool = false
    @State private var isHoveringBrowse: Bool = false

    var body: some View {
        VStack(spacing: 16) {
            if let errorMessage = viewModel.bannerError {
                errorBanner(errorMessage)
            }

            ZStack {
                dropChamberBackground

                VStack(spacing: 24) {
                    heroEmblem

                    VStack(spacing: 8) {
                        Text(viewModel.isTargetedForDrop ? "Release to Scan" : "Drop an App or Folder")
                            .font(.system(size: 21, weight: .semibold, design: .rounded))
                            .foregroundStyle(
                                viewModel.isTargetedForDrop
                                    ? ObsidianTheme.cyanBright
                                    : ObsidianTheme.textPrimary
                            )

                        Text("Drag any .app bundle, project folder, or files here to uncover linked caches, dev data, and leftovers.")
                            .font(.system(size: 12.5))
                            .foregroundStyle(ObsidianTheme.textSecondary)
                            .multilineTextAlignment(.center)
                            .lineSpacing(2)
                            .frame(maxWidth: 300)
                    }

                    Button {
                        viewModel.openBrowsePanel()
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "folder.badge.plus")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(ObsidianTheme.cyan)
                            Text("Browse…")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(ObsidianTheme.textPrimary)
                            KeycapBadge(text: "⌘O")
                        }
                        .padding(.horizontal, 15)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color.white.opacity(isHoveringBrowse ? 0.12 : 0.065))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .strokeBorder(
                                            LinearGradient(
                                                colors: [
                                                    Color.white.opacity(isHoveringBrowse ? 0.28 : 0.18),
                                                    Color.white.opacity(0.06)
                                                ],
                                                startPoint: .top,
                                                endPoint: .bottom
                                            ),
                                            lineWidth: 0.9
                                        )
                                )
                        )
                    }
                    .buttonStyle(.plain)
                    .onHover { hovering in
                        withAnimation(.easeOut(duration: 0.15)) {
                            isHoveringBrowse = hovering
                        }
                    }
                }
                .padding(28)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .scaleEffect(viewModel.isTargetedForDrop ? 0.988 : 1.0)
            .animation(.spring(response: 0.3, dampingFraction: 0.72), value: viewModel.isTargetedForDrop)

            HStack(spacing: 8) {
                Image(systemName: "shield.lefthalf.filled")
                    .font(.system(size: 11))
                    .foregroundStyle(ObsidianTheme.cyan.opacity(0.85))

                Text("System files protected • Moves to Trash by default")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(ObsidianTheme.textTertiary)
            }
            .padding(.bottom, 4)
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .padding(.bottom, 14)
        .onAppear {
            withAnimation(.easeInOut(duration: 2.8).repeatForever(autoreverses: true)) {
                isBreathing = true
            }
        }
    }

    private var dropChamberBackground: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        let targeted = viewModel.isTargetedForDrop

        return ZStack {
            shape.fill(
                LinearGradient(
                    colors: [
                        targeted ? ObsidianTheme.cyan.opacity(0.11) : Color.white.opacity(0.045),
                        Color.black.opacity(targeted ? 0.24 : 0.34)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )

            // Inner specular radial spotlight centered on the droplet hero.
            shape.fill(
                RadialGradient(
                    colors: [
                        ObsidianTheme.cyan.opacity(targeted ? 0.22 : 0.08),
                        Color.clear
                    ],
                    center: .center,
                    startRadius: 8,
                    endRadius: targeted ? 220 : 170
                )
            )

            if targeted {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [ObsidianTheme.cyanBright, ObsidianTheme.cyan, ObsidianTheme.teal],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 2
                )
            } else {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.20), Color.white.opacity(0.06)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    style: StrokeStyle(lineWidth: 1.1, dash: [7, 6])
                )
            }
        }
        .shadow(
            color: targeted ? ObsidianTheme.cyan.opacity(0.24) : Color.black.opacity(0.35),
            radius: targeted ? 20 : 12,
            y: 6
        )
    }

    private var heroEmblem: some View {
        let targeted = viewModel.isTargetedForDrop

        return ZStack {
            // Outer radar ring
            Circle()
                .stroke(
                    ObsidianTheme.cyan.opacity(targeted ? 0.34 : (isBreathing ? 0.14 : 0.06)),
                    lineWidth: 1
                )
                .frame(width: 152, height: 152)
                .scaleEffect(targeted ? 1.12 : (isBreathing ? 1.04 : 0.96))

            // Middle halo ring
            Circle()
                .stroke(
                    ObsidianTheme.cyan.opacity(targeted ? 0.52 : (isBreathing ? 0.24 : 0.11)),
                    lineWidth: 1.15
                )
                .frame(width: 118, height: 118)
                .scaleEffect(targeted ? 1.09 : (isBreathing ? 1.03 : 0.97))

            // Inner glowing glass disc
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            ObsidianTheme.cyan.opacity(targeted ? 0.34 : 0.16),
                            ObsidianTheme.teal.opacity(0.05)
                        ],
                        center: .center,
                        startRadius: 6,
                        endRadius: 50
                    )
                )
                .overlay(
                    Circle()
                        .strokeBorder(
                            LinearGradient(
                                colors: [
                                    targeted ? ObsidianTheme.cyanBright.opacity(0.85) : Color.white.opacity(0.22),
                                    ObsidianTheme.cyan.opacity(targeted ? 0.35 : 0.08)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 1.1
                        )
                )
                .frame(width: 86, height: 86)
                .shadow(
                    color: ObsidianTheme.cyan.opacity(targeted ? 0.45 : 0.18),
                    radius: targeted ? 22 : 12
                )

            // Custom vector CleanDr0p droplet emblem
            ZStack {
                DropletShape()
                    .fill(ObsidianTheme.accentGradient)
                    .frame(width: 38, height: 46)
                    .shadow(
                        color: ObsidianTheme.cyan.opacity(targeted ? 0.72 : 0.42),
                        radius: targeted ? 14 : 9,
                        y: targeted ? 2 : 3
                    )

                Capsule()
                    .fill(Color.white.opacity(0.45))
                    .frame(width: 5.5, height: 13)
                    .rotationEffect(.degrees(18))
                    .offset(x: -5.5, y: 4)

                Image(systemName: "arrow.down")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Color.black.opacity(0.55))
                    .offset(y: 6)
                    .opacity(targeted ? 1.0 : 0.0)
            }
            .scaleEffect(targeted ? 1.14 : (isBreathing ? 1.02 : 0.99))
            .offset(y: targeted ? -4 : (isBreathing ? -2 : 2))
        }
        .animation(.spring(response: 0.32, dampingFraction: 0.68), value: targeted)
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 13))
                .foregroundStyle(ObsidianTheme.amber)
                .padding(.top, 1)

            Text(message)
                .font(.system(size: 11.5))
                .foregroundStyle(Color.white.opacity(0.92))
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 4)

            Button {
                viewModel.dismissBannerError()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.55))
            }
            .buttonStyle(.plain)
            .help("Dismiss")
        }
        .padding(11)
        .obsidianCard(cornerRadius: 11, tint: ObsidianTheme.amber, tintOpacity: 0.14)
    }
}
