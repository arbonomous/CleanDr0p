import AppKit
import CleanDr0pCore
import Foundation
import SwiftUI

enum AppScreenState {
    case dropZone
    case scanning(targetName: String, phase: String)
    case review(ScanResult)
    case removing(targetName: String, mode: RemovalMode)
    case summary(RemovalSummary)
}

enum UpdateStatus: Equatable {
    case idle
    case checking
    case upToDate(UpdateManifest?)
    case localAhead(UpdateManifest)
    case available(UpdateManifest)
    case downloading(manifest: UpdateManifest, progress: Double)
    case verifying(UpdateManifest)
    case installing(UpdateManifest)
    case failed(String)

    var manifest: UpdateManifest? {
        switch self {
        case .upToDate(let m): return m
        case .localAhead(let m), .available(let m), .downloading(let m, _), .verifying(let m), .installing(let m):
            return m
        case .idle, .checking, .failed:
            return nil
        }
    }

    var isBusy: Bool {
        switch self {
        case .checking, .downloading, .verifying, .installing:
            return true
        case .idle, .upToDate, .localAhead, .available, .failed:
            return false
        }
    }

    var hasAvailableUpdate: Bool {
        if case .available = self { return true }
        return false
    }
}

@MainActor
final class AppViewModel: ObservableObject {
    static let shared = AppViewModel()

    @Published var screenState: AppScreenState = .dropZone
    @Published var isTargetedForDrop: Bool = false
    @Published var bannerError: String?
    @Published var statusNotice: String?
    @Published var autoQuitBeforeRemoving: Bool = true
    @Published var isQuittingApp: Bool = false
    @Published var isRunningAdminRemoval: Bool = false
    @Published var showPermanentDeleteConfirmation: Bool = false

    @Published var updateStatus: UpdateStatus = .idle
    @Published var showUpdatePopover: Bool = false
    let currentBuildInfo: BuildInfo = BuildInfo.current()

    private var activeTask: Task<Void, Never>?
    private var updateTask: Task<Void, Never>?
    private var didRunLaunchUpdateCheck: Bool = false

    init() {}

    var currentScanResult: ScanResult? {
        if case .review(let result) = screenState {
            return result
        }
        return nil
    }

    func handleDroppedURLs(_ urls: [URL]) {
        let fileURLs = urls.filter { $0.isFileURL }
        guard !fileURLs.isEmpty else {
            bannerError = "Please drop a valid application (.app), folder, or file."
            return
        }
        scan(urls: fileURLs)
    }

    func openBrowsePanel() {
        let panel = NSOpenPanel()
        panel.title = "Choose Apps, Folders, or Files to Clean"
        panel.prompt = "Scan"
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.treatsFilePackagesAsDirectories = false
        panel.allowsMultipleSelection = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)

        if panel.runModal() == .OK, !panel.urls.isEmpty {
            scan(urls: panel.urls)
        }
    }

    func scan(url: URL) {
        scan(urls: [url])
    }

    func scan(urls: [URL]) {
        guard !urls.isEmpty else { return }

        activeTask?.cancel()
        bannerError = nil
        statusNotice = nil
        showPermanentDeleteConfirmation = false

        let targetName: String
        if urls.count == 1, let first = urls.first {
            let ext = first.pathExtension.lowercased()
            if ext == "app" {
                targetName = first.deletingPathExtension().lastPathComponent
            } else {
                targetName = first.lastPathComponent
            }
        } else {
            targetName = "\(urls.count) Items"
        }

        screenState = .scanning(targetName: targetName, phase: ScanPhase.inspectingTargets.rawValue)

        activeTask = Task { [weak self] in
            do {
                let result = try await ScannerService.scan(urls: urls) { phase in
                    Task { @MainActor [weak self] in
                        guard let self = self,
                              case .scanning(let activeName, _) = self.screenState else {
                            return
                        }
                        self.screenState = .scanning(targetName: activeName, phase: phase.rawValue)
                    }
                }
                guard !Task.isCancelled else { return }
                self?.screenState = .review(result)
            } catch ScanError.cancelled {
                self?.screenState = .dropZone
            } catch {
                self?.screenState = .dropZone
                self?.bannerError = error.localizedDescription
            }
        }
    }

    func toggleSelection(for itemID: UUID) {
        guard case .review(var result) = screenState else { return }
        guard let index = result.items.firstIndex(where: { $0.id == itemID }) else { return }
        result.items[index].isSelected.toggle()
        screenState = .review(result)
    }

    /// Selects all High-Confidence items without altering Possibly Related selections.
    func selectAll() {
        guard case .review(var result) = screenState else { return }
        for index in result.items.indices where result.items[index].confidence == .high {
            result.items[index].isSelected = true
        }
        screenState = .review(result)
    }

    /// Deselects all High-Confidence items without altering Possibly Related selections.
    func deselectAll() {
        guard case .review(var result) = screenState else { return }
        for index in result.items.indices where result.items[index].confidence == .high {
            result.items[index].isSelected = false
        }
        screenState = .review(result)
    }

    func selectAllVisiblePossible() {
        guard case .review(var result) = screenState else { return }
        let visibleIDs = Set(result.visiblePossibleItems.map { $0.id })
        for index in result.items.indices where visibleIDs.contains(result.items[index].id) {
            result.items[index].isSelected = true
        }
        screenState = .review(result)
    }

    func deselectAllVisiblePossible() {
        guard case .review(var result) = screenState else { return }
        for index in result.items.indices where result.items[index].confidence == .possible {
            result.items[index].isSelected = false
        }
        screenState = .review(result)
    }

    func setTemporalWindow(_ window: TemporalWindow) {
        guard case .review(var result) = screenState else { return }
        result.temporalWindow = window
        // Automatically deselect any temporal-only item that falls outside the newly narrowed window.
        for index in result.items.indices {
            let item = result.items[index]
            if item.isTemporalOnly {
                let delta = abs(item.creationDeltaSeconds ?? .infinity)
                if delta > window.seconds {
                    result.items[index].isSelected = false
                }
            }
        }
        screenState = .review(result)
    }

    func quitRunningApps(force: Bool = false) {
        guard case .review(let result) = screenState, !result.runningApps.isEmpty else { return }
        isQuittingApp = true
        statusNotice = nil

        let appsToQuit = result.runningApps
        Task { [weak self] in
            let remaining = await ScannerService.terminateRunningApps(appsToQuit, force: force)
            guard let self = self else { return }
            self.isQuittingApp = false

            guard case .review(var latest) = self.screenState else { return }
            latest.runningApps = remaining
            self.screenState = .review(latest)

            if !remaining.isEmpty {
                let names = remaining.map { $0.localizedName }.joined(separator: ", ")
                self.statusNotice = force
                    ? "Could not terminate: \(names). Please quit it manually."
                    : "\(names) is still running. Save your work or click Force Quit."
            } else {
                self.statusNotice = nil
            }
        }
    }

    func refreshRunningApps() {
        guard case .review(var result) = screenState, result.targetKind == .application else { return }
        result.runningApps = ScannerService.findRunningApps(
            for: result.targetURL,
            bundleIdentifier: result.metadata?.bundleIdentifier
        )
        screenState = .review(result)
    }

    func performRemoval(mode: RemovalMode) {
        guard case .review(let result) = screenState else { return }
        let itemsToRemove = result.selectedItems
        guard !itemsToRemove.isEmpty else { return }

        showPermanentDeleteConfirmation = false
        bannerError = nil
        statusNotice = nil

        let displayName = result.displayName
        activeTask?.cancel()
        activeTask = Task { [weak self] in
            guard let self = self else { return }

            if result.isRunning && self.autoQuitBeforeRemoving {
                self.isQuittingApp = true
                let remaining = await ScannerService.terminateRunningApps(result.runningApps, force: false)
                self.isQuittingApp = false

                if !remaining.isEmpty {
                    var updated = result
                    updated.runningApps = remaining
                    self.screenState = .review(updated)
                    let names = remaining.map { $0.localizedName }.joined(separator: ", ")
                    self.statusNotice = "\(names) did not quit automatically. Save your work or use Force Quit before removing."
                    return
                }
            }

            self.screenState = .removing(targetName: displayName, mode: mode)
            let summary = await RemovalService.remove(
                items: itemsToRemove,
                targetName: displayName,
                mode: mode
            )
            self.screenState = .summary(summary)
        }
    }

    func retryPermissionBlockedWithAdmin() {
        guard case .summary(let currentSummary) = screenState,
              !currentSummary.permissionBlockedItems.isEmpty,
              !isRunningAdminRemoval else {
            return
        }

        isRunningAdminRemoval = true
        let itemsToRetry = currentSummary.permissionBlockedItems

        Task { [weak self] in
            guard let self = self else { return }
            let outcome = await RemovalService.removeWithAdminPrivileges(
                items: itemsToRetry,
                mode: currentSummary.mode
            )
            self.isRunningAdminRemoval = false

            if outcome.userCancelled {
                return
            }

            let removedIDs = Set(outcome.removed.map { $0.id })
            let newlyFreed = outcome.removed.reduce(Int64(0)) { $0 + $1.sizeBytes }
            let stillBlocked = currentSummary.permissionBlockedItems.filter { !removedIDs.contains($0.id) }
            let nonPermissionNewFailures = outcome.remainingFailures.filter { !$0.isPermissionError }
            let remainingPermissionIDs = Set(outcome.remainingFailures.filter { $0.isPermissionError }.map { $0.item.id })
            let updatedPermissionBlocked = stillBlocked.filter { remainingPermissionIDs.contains($0.id) }

            let updatedSummary = RemovalSummary(
                targetName: currentSummary.targetName,
                mode: currentSummary.mode,
                removedItems: currentSummary.removedItems + outcome.removed,
                freedBytes: currentSummary.freedBytes + newlyFreed,
                permissionBlockedItems: updatedPermissionBlocked,
                failedItems: currentSummary.failedItems + nonPermissionNewFailures,
                usedAdminPrivileges: currentSummary.usedAdminPrivileges || !outcome.removed.isEmpty
            )
            self.screenState = .summary(updatedSummary)
        }
    }

    func revealInFinder(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func openFullDiskAccessSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") else {
            return
        }
        NSWorkspace.shared.open(url)
    }

    func resetToDropZone() {
        activeTask?.cancel()
        activeTask = nil
        bannerError = nil
        statusNotice = nil
        isTargetedForDrop = false
        showPermanentDeleteConfirmation = false
        screenState = .dropZone
    }

    func dismissBannerError() {
        bannerError = nil
    }

    func appIcon(for url: URL) -> NSImage {
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        icon.size = NSSize(width: 64, height: 64)
        return icon
    }

    // MARK: - Auto-Updater

    func performLaunchUpdateCheckIfNeeded() {
        guard !didRunLaunchUpdateCheck else { return }
        didRunLaunchUpdateCheck = true
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_400_000_000)
            guard !Task.isCancelled else { return }
            self?.checkForUpdates(silent: true)
        }
    }

    func handleUpdateButtonClick() {
        showUpdatePopover.toggle()
        if showUpdatePopover {
            switch updateStatus {
            case .idle, .failed:
                checkForUpdates(silent: false)
            default:
                break
            }
        }
    }

    func checkForUpdates(silent: Bool = false) {
        guard !updateStatus.isBusy else { return }
        updateTask?.cancel()

        if !silent {
            updateStatus = .checking
        }

        let current = currentBuildInfo
        updateTask = Task { [weak self] in
            do {
                let manifest = try await UpdaterService.fetchManifest()
                guard !Task.isCancelled else { return }
                let comparison = UpdaterService.compare(current: current, remote: manifest)
                switch comparison {
                case .updateAvailable(let remote):
                    self?.updateStatus = .available(remote)
                case .upToDate(let remote):
                    self?.updateStatus = .upToDate(remote)
                case .localAhead(let remote):
                    self?.updateStatus = .localAhead(remote)
                }
            } catch {
                guard !Task.isCancelled else { return }
                if silent {
                    self?.updateStatus = .idle
                } else {
                    self?.updateStatus = .failed(error.localizedDescription)
                }
            }
        }
    }

    func installAvailableUpdate() {
        guard case .available(let manifest) = updateStatus else { return }
        updateTask?.cancel()
        updateStatus = .downloading(manifest: manifest, progress: 0.0)

        updateTask = Task { [weak self] in
            do {
                let staged = try await UpdaterService.stageAndVerifyUpdate(
                    manifest: manifest,
                    onStageChange: { [weak self] stage in
                        if stage == "verifying" {
                            Task { @MainActor in
                                self?.updateStatus = .verifying(manifest)
                            }
                        }
                    },
                    onProgress: { [weak self] fraction in
                        Task { @MainActor in
                            guard let self = self, case .downloading = self.updateStatus else { return }
                            self.updateStatus = .downloading(manifest: manifest, progress: fraction)
                        }
                    }
                )

                guard !Task.isCancelled, let self = self else { return }
                self.updateStatus = .installing(manifest)

                try await UpdaterService.installAndRelaunch(
                    stagedAppURL: staged.stagedAppURL,
                    stagingDir: staged.stagingDir
                )

                // Give the detached relaunch watcher a brief moment to spawn cleanly.
                try? await Task.sleep(nanoseconds: 250_000_000)
                NSApp.terminate(nil)
            } catch {
                guard !Task.isCancelled else { return }
                if case UpdateError.userCancelledAdminAuth = error {
                    self?.updateStatus = .available(manifest)
                } else {
                    self?.updateStatus = .failed(error.localizedDescription)
                }
            }
        }
    }

    func openReleasesPage() {
        NSWorkspace.shared.open(UpdaterService.releasesPageURL)
    }
}
