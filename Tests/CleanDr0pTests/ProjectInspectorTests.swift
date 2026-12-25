import CleanDr0pCore
import Foundation
import XCTest

final class ProjectInspectorTests: XCTestCase {
    private func makeTempDir(_ prefix: String) throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(prefix)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func testInspectProjectReadsAllManifests() throws {
        let project = try makeTempDir("AuroraApp")
        defer { try? FileManager.default.removeItem(at: project) }

        // package.json
        try #"{"name": "@acme/aurora-web"}"#
            .data(using: .utf8)!
            .write(to: project.appendingPathComponent("package.json"))

        // Package.swift
        try #"// swift-tools-version: 5.9\nlet package = Package(name: "AuroraKit")"#
            .data(using: .utf8)!
            .write(to: project.appendingPathComponent("Package.swift"))

        // pyproject.toml
        try "[project]\nname = \"aurora-py\"\n"
            .data(using: .utf8)!
            .write(to: project.appendingPathComponent("pyproject.toml"))

        // Cargo.toml
        try "[package]\nname = \"aurora-rs\"\n"
            .data(using: .utf8)!
            .write(to: project.appendingPathComponent("Cargo.toml"))

        // .git/config
        let gitDir = project.appendingPathComponent(".git", isDirectory: true)
        try FileManager.default.createDirectory(at: gitDir, withIntermediateDirectories: true)
        try "[remote \"origin\"]\n\turl = https://github.com/acme/aurora-origin.git\n"
            .data(using: .utf8)!
            .write(to: gitDir.appendingPathComponent("config"))

        // *.xcodeproj/project.pbxproj
        let xcodeproj = project.appendingPathComponent("AuroraMac.xcodeproj", isDirectory: true)
        try FileManager.default.createDirectory(at: xcodeproj, withIntermediateDirectories: true)
        try "PRODUCT_BUNDLE_IDENTIFIER = com.acme.AuroraMac;\nPRODUCT_BUNDLE_IDENTIFIER = $(INVALID_VAR);\n"
            .data(using: .utf8)!
            .write(to: xcodeproj.appendingPathComponent("project.pbxproj"))

        let metadata = ProjectInspector.inspectProject(at: project)

        XCTAssertTrue(metadata.projectNames.contains("aurora-web"))
        XCTAssertTrue(metadata.projectNames.contains("aurorakit"))
        XCTAssertTrue(metadata.projectNames.contains("aurora-py"))
        XCTAssertTrue(metadata.projectNames.contains("aurora-rs"))
        XCTAssertTrue(metadata.projectNames.contains("aurora-origin"))
        XCTAssertTrue(metadata.projectNames.contains("auroramac"))
        XCTAssertEqual(metadata.bundleIdentifiers, ["com.acme.AuroraMac"])
        XCTAssertEqual(metadata.detectedEcosystems, ["Git", "Node", "Python", "Rust", "Swift", "Xcode"])
    }

    func testScanDevToolReferencesFindsPathVerifiedAndDotfileLinks() throws {
        let fm = FileManager.default
        let fakeHome = try makeTempDir("FakeHome")
        defer { try? fm.removeItem(at: fakeHome) }

        let targetProject = fakeHome
            .appendingPathComponent("Developer", isDirectory: true)
            .appendingPathComponent("My Cool App", isDirectory: true)
        try fm.createDirectory(at: targetProject, withIntermediateDirectories: true)

        // 1. Xcode DerivedData (matching WorkspacePath) + unrelated DerivedData
        let derivedRoot = fakeHome.appendingPathComponent("Library/Developer/Xcode/DerivedData", isDirectory: true)
        let matchingDerived = derivedRoot.appendingPathComponent("MyCoolApp-abcdef", isDirectory: true)
        let otherDerived = derivedRoot.appendingPathComponent("OtherApp-123456", isDirectory: true)
        try fm.createDirectory(at: matchingDerived, withIntermediateDirectories: true)
        try fm.createDirectory(at: otherDerived, withIntermediateDirectories: true)

        let matchPlist = try PropertyListSerialization.data(
            fromPropertyList: ["WorkspacePath": targetProject.appendingPathComponent("MyCoolApp.xcodeproj").path],
            format: .xml,
            options: 0
        )
        try matchPlist.write(to: matchingDerived.appendingPathComponent("info.plist"))

        let otherPlist = try PropertyListSerialization.data(
            fromPropertyList: ["WorkspacePath": fakeHome.appendingPathComponent("Developer/OtherApp/OtherApp.xcodeproj").path],
            format: .xml,
            options: 0
        )
        try otherPlist.write(to: otherDerived.appendingPathComponent("info.plist"))

        // 2. Cursor workspaceStorage (with percent-encoded space URI)
        let cursorHash = fakeHome.appendingPathComponent("Library/Application Support/Cursor/User/workspaceStorage/deadbeef1234", isDirectory: true)
        try fm.createDirectory(at: cursorHash, withIntermediateDirectories: true)
        let encodedURI = targetProject.absoluteString
        try #"{"folder": "\#(encodedURI)"}"#
            .data(using: .utf8)!
            .write(to: cursorHash.appendingPathComponent("workspace.json"))

        // 3. Claude Code (~/.claude/projects/<encoded-path>)
        let encodedClaude = targetProject.path
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: " ", with: "-")
        let claudeDir = fakeHome.appendingPathComponent(".claude/projects/\(encodedClaude)", isDirectory: true)
        try fm.createDirectory(at: claudeDir, withIntermediateDirectories: true)

        // 4. XDG config + exact dotfile + related dotfile
        let xdgConfig = fakeHome.appendingPathComponent(".config/mycoolapp", isDirectory: true)
        let exactDotfile = fakeHome.appendingPathComponent(".mycoolapp", isDirectory: true)
        let relatedDotfile = fakeHome.appendingPathComponent(".mycoolapp-cache", isDirectory: true)
        try fm.createDirectory(at: xdgConfig, withIntermediateDirectories: true)
        try fm.createDirectory(at: exactDotfile, withIntermediateDirectories: true)
        try fm.createDirectory(at: relatedDotfile, withIntermediateDirectories: true)

        // 5. Python virtualenv (.project exact match + Poetry naming)
        let venvExact = fakeHome.appendingPathComponent(".virtualenvs/custom-env", isDirectory: true)
        let poetryVenv = fakeHome.appendingPathComponent("Library/Caches/pypoetry/virtualenvs/mycoolapp-AbCd1234-py3.11", isDirectory: true)
        try fm.createDirectory(at: venvExact, withIntermediateDirectories: true)
        try fm.createDirectory(at: poetryVenv, withIntermediateDirectories: true)
        try targetProject.path.data(using: .utf8)!.write(to: venvExact.appendingPathComponent(".project"))

        let outcome = ProjectInspector.scanDevToolReferences(
            for: [targetProject],
            projectNames: ["mycoolapp"],
            bundleIdentifiers: [],
            homeDirectory: fakeHome.path,
            fileManager: fm
        )

        let matchedPaths = Set(outcome.matches.map { $0.url.standardizedFileURL.path })
        XCTAssertTrue(matchedPaths.contains(matchingDerived.standardizedFileURL.path))
        XCTAssertFalse(matchedPaths.contains(otherDerived.standardizedFileURL.path))
        XCTAssertTrue(matchedPaths.contains(cursorHash.standardizedFileURL.path))
        XCTAssertTrue(matchedPaths.contains(claudeDir.standardizedFileURL.path))
        XCTAssertTrue(matchedPaths.contains(xdgConfig.standardizedFileURL.path))
        XCTAssertTrue(matchedPaths.contains(exactDotfile.standardizedFileURL.path))
        XCTAssertTrue(matchedPaths.contains(relatedDotfile.standardizedFileURL.path))
        XCTAssertTrue(matchedPaths.contains(venvExact.standardizedFileURL.path))
        XCTAssertTrue(matchedPaths.contains(poetryVenv.standardizedFileURL.path))

        // Verify confidence tiers
        let byPath = Dictionary(uniqueKeysWithValues: outcome.matches.map { ($0.url.standardizedFileURL.path, $0) })
        XCTAssertEqual(byPath[matchingDerived.standardizedFileURL.path]?.confidence, .high)
        XCTAssertEqual(byPath[cursorHash.standardizedFileURL.path]?.confidence, .high)
        XCTAssertEqual(byPath[claudeDir.standardizedFileURL.path]?.confidence, .high)
        XCTAssertEqual(byPath[xdgConfig.standardizedFileURL.path]?.confidence, .high)
        XCTAssertEqual(byPath[exactDotfile.standardizedFileURL.path]?.confidence, .high)
        XCTAssertEqual(byPath[relatedDotfile.standardizedFileURL.path]?.confidence, .possible)
        XCTAssertEqual(byPath[venvExact.standardizedFileURL.path]?.confidence, .high)
        XCTAssertEqual(byPath[poetryVenv.standardizedFileURL.path]?.confidence, .high)
    }
}
