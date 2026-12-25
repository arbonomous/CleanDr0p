import CleanDr0pCore
import Foundation
import XCTest

final class SafetyGuardrailsTests: XCTestCase {
    private let mockHome = "/Users/tester"

    func testProtectedSystemPathsAreBlocked() {
        let blockedPaths = [
            "/",
            "/System",
            "/System/Applications/Safari.app",
            "/System/Library/CoreServices/Finder.app",
            "/usr",
            "/usr/local/bin",
            "/bin",
            "/sbin",
            "/Library/Apple",
            "/Library/Apple/System",
            "/Applications",
            "/Library",
            "/Library/Application Support",
            "/Library/Caches",
            "/Library/Preferences",
            "/Library/LaunchAgents",
            "/Library/LaunchDaemons",
            "/Library/Logs",
            "/Library/PrivilegedHelperTools",
            "/Users",
            "/Volumes",
            "/private/var",
            "/private/var/folders",
            "/var/folders",
            "/etc",
            "/private/etc",
            "/dev"
        ]

        for path in blockedPaths {
            XCTAssertTrue(
                RemovalService.isProtectedPath(URL(fileURLWithPath: path), homeDirectory: mockHome),
                "Expected protected path to be blocked: \(path)"
            )
        }
    }

    func testProtectedHomePathsAreBlocked() {
        let blockedPaths = [
            mockHome,
            "\(mockHome)/Library",
            "\(mockHome)/Library/Application Support",
            "\(mockHome)/Library/Caches",
            "\(mockHome)/Library/Preferences",
            "\(mockHome)/Library/Preferences/ByHost",
            "\(mockHome)/Library/Saved Application State",
            "\(mockHome)/Library/Logs",
            "\(mockHome)/Library/Containers",
            "\(mockHome)/Library/Group Containers",
            "\(mockHome)/Library/HTTPStorages",
            "\(mockHome)/Library/WebKit",
            "\(mockHome)/Library/Cookies",
            "\(mockHome)/Library/LaunchAgents",
            "\(mockHome)/Library/Application Scripts",
            "\(mockHome)/Desktop",
            "\(mockHome)/Documents",
            "\(mockHome)/Downloads",
            "\(mockHome)/Pictures",
            "\(mockHome)/Movies",
            "\(mockHome)/Music",
            "\(mockHome)/Public",
            "\(mockHome)/.ssh",
            "\(mockHome)/.ssh/id_ed25519",
            "\(mockHome)/.gnupg",
            "\(mockHome)/.aws",
            "\(mockHome)/.kube",
            "\(mockHome)/.zshrc",
            "\(mockHome)/.gitconfig",
            "\(mockHome)/.config",
            "\(mockHome)/.cache",
            "\(mockHome)/.local/share",
            "\(mockHome)/.claude/projects",
            "\(mockHome)/Library/Keychains",
            "\(mockHome)/Library/Mail",
            "\(mockHome)/Library/Messages",
            "\(mockHome)/Library/Safari",
            "\(mockHome)/Library/Developer/Xcode/DerivedData",
            "\(mockHome)/Library/Developer/Xcode/Archives"
        ]

        for path in blockedPaths {
            XCTAssertTrue(
                RemovalService.isProtectedPath(URL(fileURLWithPath: path), homeDirectory: mockHome),
                "Expected protected home path to be blocked: \(path)"
            )
        }
    }

    func testValidAppAndLeftoverChildrenAreAllowed() {
        let allowedPaths = [
            "/Applications/MyCoolApp.app",
            "\(mockHome)/Library/Caches/com.example.MyCoolApp",
            "\(mockHome)/Library/Application Support/MyCoolApp",
            "\(mockHome)/Library/Preferences/com.example.MyCoolApp.plist",
            "/Library/LaunchDaemons/com.example.MyCoolApp.helper.plist",
            "\(mockHome)/Downloads/MyDisposableFolder",
            "\(mockHome)/.config/myproject",
            "\(mockHome)/Library/Developer/Xcode/DerivedData/MyApp-abc123"
        ]

        for path in allowedPaths {
            XCTAssertFalse(
                RemovalService.isProtectedPath(URL(fileURLWithPath: path), homeDirectory: mockHome),
                "Expected valid path to be allowed: \(path)"
            )
        }
    }

    func testPosixSingleQuotingEscapesShellInjectionPayloads() {
        let payload = "/Library/Application Support/Bob's App; rm -rf / $(whoami) `id`"
        let quoted = RemovalService.posixSingleQuoted(payload)
        XCTAssertEqual(
            quoted,
            "'/Library/Application Support/Bob'\\''s App; rm -rf / $(whoami) `id`'"
        )
    }

    func testAppleScriptEscapingHandlesBackslashesAndQuotes() {
        let script = #"rm -rf -- '/tmp/a\b"c'"#
        let escaped = RemovalService.appleScriptEscaped(script)
        XCTAssertEqual(escaped, #"rm -rf -- '/tmp/a\\b\"c'"#)
    }

    func testPrivilegedCommandRejectsProtectedAndControlCharPaths() {
        XCTAssertThrowsError(
            try RemovalService.buildPrivilegedRemovalShellCommand(
                for: [URL(fileURLWithPath: "/System/Library")],
                mode: .deletePermanently,
                trashDirectory: "\(mockHome)/.Trash",
                uid: 501,
                gid: 20,
                homeDirectory: mockHome
            )
        )

        XCTAssertThrowsError(
            try RemovalService.buildPrivilegedRemovalShellCommand(
                for: [URL(fileURLWithPath: "/Library/Caches/com.example.bad\nname")],
                mode: .deletePermanently,
                trashDirectory: "\(mockHome)/.Trash",
                uid: 501,
                gid: 20,
                homeDirectory: mockHome
            )
        )
    }

    func testPrivilegedCommandBuildsLaunchctlBootoutForDaemon() throws {
        let daemonURL = URL(fileURLWithPath: "/Library/LaunchDaemons/com.example.helper.plist")
        let cmd = try RemovalService.buildPrivilegedRemovalShellCommand(
            for: [daemonURL],
            mode: .deletePermanently,
            trashDirectory: "\(mockHome)/.Trash",
            uid: 501,
            gid: 20,
            homeDirectory: mockHome
        )

        XCTAssertTrue(cmd.contains("launchctl bootout system '/Library/LaunchDaemons/com.example.helper.plist'"))
        XCTAssertTrue(cmd.contains("rm -rf -- '/Library/LaunchDaemons/com.example.helper.plist'"))
    }
}
