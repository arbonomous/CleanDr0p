import CleanDr0pCore
import Foundation
import XCTest

final class ScannerMatchingTests: XCTestCase {
    func testExtractVendorTokenFiltersGenericTokens() {
        XCTAssertEqual(ScannerService.extractVendorToken(from: "com.acme.CoolEditor"), "acme")
        XCTAssertEqual(ScannerService.extractVendorToken(from: "org.blenderfoundation.blender"), "blenderfoundation")

        XCTAssertNil(ScannerService.extractVendorToken(from: "com.app.Thing"))
        XCTAssertNil(ScannerService.extractVendorToken(from: "com.apple.Safari"))
        XCTAssertNil(ScannerService.extractVendorToken(from: "com.mac.Utility"))
        XCTAssertNil(ScannerService.extractVendorToken(from: "com.helper.Agent"))
        XCTAssertNil(ScannerService.extractVendorToken(from: "com.io.Short"))
        XCTAssertNil(ScannerService.extractVendorToken(from: "invalid"))
    }

    func testParseAppMetadataReadsInfoPlist() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("CleanDr0pMetaTest-\(UUID().uuidString)", isDirectory: true)
        let contentsDir = tempRoot
            .appendingPathComponent("DemoApp.app", isDirectory: true)
            .appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: contentsDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let plist: [String: Any] = [
            "CFBundleIdentifier": "com.nebula.DemoApp",
            "CFBundleName": "DemoApp",
            "CFBundleDisplayName": "Demo App",
            "CFBundleExecutable": "DemoApp",
            "CFBundleShortVersionString": "2.4.1"
        ]
        let plistData = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try plistData.write(to: contentsDir.appendingPathComponent("Info.plist"))

        let appURL = tempRoot.appendingPathComponent("DemoApp.app", isDirectory: true)
        let metadata = ScannerService.parseAppMetadata(at: appURL)

        XCTAssertEqual(metadata.bundleIdentifier, "com.nebula.DemoApp")
        XCTAssertEqual(metadata.bundleName, "DemoApp")
        XCTAssertEqual(metadata.displayName, "Demo App")
        XCTAssertEqual(metadata.executableName, "DemoApp")
        XCTAssertEqual(metadata.shortVersion, "2.4.1")
        XCTAssertEqual(metadata.vendorToken, "nebula")
    }

    func testBundleIDAndNameMatchingAvoidsFalsePositives() {
        let metadata = AppMetadata(
            bundleIdentifier: "com.nebula.NovaEditor",
            bundleName: "NovaEditor",
            displayName: "Nova Editor",
            executableName: "NovaEditor",
            shortVersion: "1.0",
            vendorToken: "nebula"
        )
        let profile = ScannerService.makeMatchProfile(
            metadata: metadata,
            appURL: URL(fileURLWithPath: "/Applications/Nova Editor.app")
        )

        // Expected bundle ID matches
        XCTAssertNotNil(ScannerService.matchReason(forEntryName: "com.nebula.NovaEditor", profile: profile, allowNameMatch: false))
        XCTAssertNotNil(ScannerService.matchReason(forEntryName: "com.nebula.NovaEditor.plist", profile: profile, allowNameMatch: false))
        XCTAssertNotNil(ScannerService.matchReason(forEntryName: "com.nebula.NovaEditor.savedState", profile: profile, allowNameMatch: false))
        XCTAssertNotNil(ScannerService.matchReason(forEntryName: "com.nebula.NovaEditor.binarycookies", profile: profile, allowNameMatch: false))
        XCTAssertNotNil(ScannerService.matchReason(forEntryName: "com.nebula.NovaEditor.ABC123DEF4.plist", profile: profile, allowNameMatch: false))
        XCTAssertNotNil(ScannerService.matchReason(forEntryName: "group.com.nebula.NovaEditor.shared", profile: profile, allowNameMatch: false))
        XCTAssertNotNil(ScannerService.matchReason(forEntryName: "9BNSXJN65R.com.nebula.NovaEditor", profile: profile, allowNameMatch: false))

        // Expected name matches
        XCTAssertNotNil(ScannerService.matchReason(forEntryName: "Nova Editor", profile: profile, allowNameMatch: true))
        XCTAssertNotNil(ScannerService.matchReason(forEntryName: "NovaEditor", profile: profile, allowNameMatch: true))
        XCTAssertNotNil(ScannerService.matchReason(forEntryName: "NovaEditor.log", profile: profile, allowNameMatch: true))

        // Non-matches
        XCTAssertNil(ScannerService.matchReason(forEntryName: "com.nebula.NovaEditorPro", profile: profile, allowNameMatch: true))
        XCTAssertNil(ScannerService.matchReason(forEntryName: "com.nebula.NovaEditor2.plist", profile: profile, allowNameMatch: false))
        XCTAssertNil(ScannerService.matchReason(forEntryName: "Nova Editor", profile: profile, allowNameMatch: false))
    }

    func testFolderNameEligibilityRules() {
        let rejected = ["build", "dist", "src", "temp", "downloads", "documents", "desktop", "app", "test", "logs"]
        for name in rejected {
            XCTAssertFalse(
                ScannerService.isEligibleFolderNameForLeftoverScan(name),
                "Expected generic/short folder name to be rejected: \(name)"
            )
        }

        let accepted = ["ObsidianVault", "MyUniqueProject", "KinetixStudio", "PixelForgeData"]
        for name in accepted {
            XCTAssertTrue(
                ScannerService.isEligibleFolderNameForLeftoverScan(name),
                "Expected unique folder name to be accepted: \(name)"
            )
        }
    }
}
