import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard !urls.isEmpty else { return }
        Task { @MainActor in
            AppViewModel.shared.handleDroppedURLs(urls)
        }
    }
}

@main
struct CleanDr0pApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Window("CleanDr0p", id: "main") {
            ContentView(viewModel: AppViewModel.shared)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .defaultSize(width: 480, height: 560)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Open App or Folder…") {
                    Task { @MainActor in
                        AppViewModel.shared.openBrowsePanel()
                    }
                }
                .keyboardShortcut("o", modifiers: .command)
            }
            CommandGroup(after: .appInfo) {
                Button("Check for Updates…") {
                    Task { @MainActor in
                        AppViewModel.shared.showUpdatePopover = true
                        AppViewModel.shared.checkForUpdates(silent: false)
                    }
                }
                .keyboardShortcut("u", modifiers: .command)
            }
        }
    }
}
