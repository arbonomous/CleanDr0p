import SwiftUI

struct DropZoneView: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        VStack(spacing: 18) {
            if let errorMessage = viewModel.bannerError {
                errorBanner(errorMessage)
            }

            Spacer(minLength: 4)

            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(
                        viewModel.isTargetedForDrop
                            ? Color.cyan.opacity(0.12)
                            : Color.white.opacity(0.035)
                    )

                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(
                        viewModel.isTargetedForDrop
                            ? Color.cyan.opacity(0.9)
                            : Color.white.opacity(0.18),
                        style: StrokeStyle(
                            lineWidth: viewModel.isTargetedForDrop ? 2.5 : 1.5,
                            dash: viewModel.isTargetedForDrop ? [] : [8, 6]
                        )
                    )

                VStack(spacing: 18) {
                    ZStack {
                        Circle()
                            .fill(
                                viewModel.isTargetedForDrop
                                    ? Color.cyan.opacity(0.24)
                                    : Color.white.opacity(0.08)
                            )
                            .frame(width: 78, height: 78)

                        Image(systemName: viewModel.isTargetedForDrop ? "arrow.down.circle.fill" : "arrow.down.doc.fill")
                            .font(.system(size: 34, weight: .medium))
                            .foregroundStyle(
                                viewModel.isTargetedForDrop
                                    ? Color.cyan
                                    : Color.white.opacity(0.88)
                            )
                    }
                    .scaleEffect(viewModel.isTargetedForDrop ? 1.08 : 1.0)

                    VStack(spacing: 7) {
                        Text(viewModel.isTargetedForDrop ? "Release to Scan" : "Drop an App or Folder")
                            .font(.system(size: 19, weight: .semibold, design: .rounded))
                            .foregroundStyle(Color.white.opacity(0.95))

                        Text("Drag any .app bundle or folder here to discover and cleanly remove its leftover files.")
                            .font(.system(size: 12.5))
                            .foregroundStyle(Color.white.opacity(0.6))
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 280)
                    }

                    Button {
                        viewModel.openBrowsePanel()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "folder.badge.plus")
                                .font(.system(size: 12, weight: .medium))
                            Text("Browse…")
                                .font(.system(size: 12.5, weight: .medium))
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.regular)
                    .tint(Color.white.opacity(0.9))
                }
                .padding(28)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .scaleEffect(viewModel.isTargetedForDrop ? 0.99 : 1.0)
            .animation(.easeOut(duration: 0.16), value: viewModel.isTargetedForDrop)

            Spacer(minLength: 4)

            HStack(spacing: 8) {
                Image(systemName: "shield.lefthalf.filled")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.cyan.opacity(0.8))

                Text("System files protected • Moves to Trash by default")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.white.opacity(0.5))
            }
            .padding(.bottom, 6)
        }
        .padding(.horizontal, 22)
        .padding(.top, 18)
        .padding(.bottom, 16)
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 13))
                .foregroundStyle(Color.orange)
                .padding(.top, 1)

            Text(message)
                .font(.system(size: 11.5))
                .foregroundStyle(Color.white.opacity(0.9))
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
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.orange.opacity(0.14))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.orange.opacity(0.35), lineWidth: 1)
                )
        )
    }
}
