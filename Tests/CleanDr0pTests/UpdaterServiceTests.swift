import CleanDr0pCore
import Foundation
import XCTest

final class UpdaterServiceTests: XCTestCase {
    private func makeManifest(
        version: String = "1.0.0",
        buildNumber: String = "5",
        commitSHA: String = "abcdef1234567890abcdef1234567890abcdef12",
        shortSHA: String = "abcdef1"
    ) -> UpdateManifest {
        UpdateManifest(
            version: version,
            buildNumber: buildNumber,
            commitSHA: commitSHA,
            shortSHA: shortSHA,
            publishedAt: "2026-12-21T02:00:00Z",
            releaseNotes: "- Redesign UI\n- Add auto-updater",
            assetName: "CleanDr0p-universal.zip",
            downloadURL: URL(string: "https://github.com/arbonomous/CleanDr0p/releases/download/latest/CleanDr0p-universal.zip")!,
            sha256: "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
            sizeBytes: 2_500_000
        )
    }

    func testManifestJSONDecoding() throws {
        let json = """
        {
          "version": "1.0.0",
          "buildNumber": "12",
          "commitSHA": "1111111222222233333334444444555555566666",
          "shortSHA": "1111111",
          "publishedAt": "2026-12-21T02:15:00Z",
          "releaseNotes": "- Add update popover",
          "assetName": "CleanDr0p-universal.zip",
          "downloadURL": "https://github.com/arbonomous/CleanDr0p/releases/download/latest/CleanDr0p-universal.zip",
          "sha256": "deadbeef",
          "sizeBytes": 1234567
        }
        """.data(using: .utf8)!

        let decoded = try JSONDecoder().decode(UpdateManifest.self, from: json)
        XCTAssertEqual(decoded.version, "1.0.0")
        XCTAssertEqual(decoded.buildNumber, "12")
        XCTAssertEqual(decoded.shortSHA, "1111111")
        XCTAssertEqual(decoded.sizeBytes, 1_234_567)
    }

    func testCompareUpToDateWhenSHAMatches() {
        let manifest = makeManifest()
        let current = BuildInfo(
            version: "1.0.0",
            buildNumber: "5",
            commitSHA: manifest.commitSHA.uppercased(),
            shortSHA: "abcdef1"
        )
        XCTAssertEqual(UpdaterService.compare(current: current, remote: manifest), .upToDate(manifest))
    }

    func testCompareUpdateAvailableWhenRemoteNewer() {
        let manifest = makeManifest(buildNumber: "10", commitSHA: "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb")
        let current = BuildInfo(
            version: "1.0.0",
            buildNumber: "9",
            commitSHA: "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
            shortSHA: "aaaaaaa"
        )
        XCTAssertEqual(UpdaterService.compare(current: current, remote: manifest), .updateAvailable(manifest))
    }

    func testCompareUpdateAvailableWhenSameBuildDifferentSHA() {
        let manifest = makeManifest(buildNumber: "10", commitSHA: "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb")
        let current = BuildInfo(
            version: "1.0.0",
            buildNumber: "10",
            commitSHA: "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
            shortSHA: "aaaaaaa"
        )
        XCTAssertEqual(UpdaterService.compare(current: current, remote: manifest), .updateAvailable(manifest))
    }

    func testCompareLocalAheadWhenCurrentBuildHigher() {
        let manifest = makeManifest(buildNumber: "5", commitSHA: "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb")
        let current = BuildInfo(
            version: "1.0.0",
            buildNumber: "8",
            commitSHA: "cccccccccccccccccccccccccccccccccccccccc",
            shortSHA: "ccccccc"
        )
        XCTAssertEqual(UpdaterService.compare(current: current, remote: manifest), .localAhead(manifest))
    }

    func testCompareDevBuildOffersUpdate() {
        let manifest = makeManifest()
        let current = BuildInfo(
            version: "1.0.0",
            buildNumber: "1",
            commitSHA: "dev",
            shortSHA: "dev"
        )
        XCTAssertEqual(UpdaterService.compare(current: current, remote: manifest), .updateAvailable(manifest))
    }

    func testSHA256HexMatchesKnownDigest() throws {
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("CleanDr0p-sha-test-\(UUID().uuidString).txt")
        try "hello cleandr0p\n".data(using: .utf8)!.write(to: tempURL)
        defer { try? FileManager.default.removeItem(at: tempURL) }

        // printf 'hello cleandr0p\n' | sha256sum
        let expected = "3bd595115545414c39ae9070bcaed3bc4fc81edd9237342f2f2ae4987e5e1201"
        XCTAssertEqual(try UpdaterService.sha256Hex(of: tempURL), expected)
    }

    func testRelaunchSwapScriptQuotesAndValidatesPaths() throws {
        let script = try UpdaterService.buildRelaunchSwapShellScript(
            currentAppPath: "/Applications/Bob's CleanDr0p.app",
            stagedAppPath: "/tmp/staging/CleanDr0p.app",
            stagingDirPath: "/tmp/staging",
            pid: 4242
        )
        XCTAssertTrue(script.contains("PID=4242"))
        XCTAssertTrue(script.contains("'/Applications/Bob'\\''s CleanDr0p.app'"))
        XCTAssertTrue(script.contains("open -- '/Applications/Bob'\\''s CleanDr0p.app'"))

        // Rejects non-.app target.
        XCTAssertThrowsError(
            try UpdaterService.buildRelaunchSwapShellScript(
                currentAppPath: "/Applications/NotAnApp",
                stagedAppPath: "/tmp/staging/CleanDr0p.app",
                stagingDirPath: "/tmp/staging",
                pid: 4242
            )
        )

        // Rejects protected Apple system app path.
        XCTAssertThrowsError(
            try UpdaterService.buildRelaunchSwapShellScript(
                currentAppPath: "/System/Applications/Safari.app",
                stagedAppPath: "/tmp/staging/CleanDr0p.app",
                stagingDirPath: "/tmp/staging",
                pid: 4242
            )
        )

        // Rejects control characters.
        XCTAssertThrowsError(
            try UpdaterService.buildRelaunchSwapShellScript(
                currentAppPath: "/Applications/CleanDr0p\n.app",
                stagedAppPath: "/tmp/staging/CleanDr0p.app",
                stagingDirPath: "/tmp/staging",
                pid: 4242
            )
        )
    }

    func testAllowSelfBundleStillBlocksSystemPaths() throws {
        XCTAssertTrue(
            RemovalService.isProtectedPath(
                URL(fileURLWithPath: "/System/Applications/Safari.app"),
                allowSelfBundle: true
            )
        )
        XCTAssertTrue(
            RemovalService.isProtectedPath(
                URL(fileURLWithPath: "/Applications"),
                allowSelfBundle: true
            )
        )
        XCTAssertFalse(
            RemovalService.isProtectedPath(
                URL(fileURLWithPath: "/Applications/CleanDr0p.app"),
                allowSelfBundle: true
            )
        )

        let script = try UpdaterService.buildRelaunchSwapShellScript(
            currentAppPath: "/Applications/CleanDr0p.app",
            stagedAppPath: "/tmp/staging/CleanDr0p.app",
            stagingDirPath: "/tmp/staging",
            pid: 9999
        )
        XCTAssertTrue(script.contains("sleep 0.25; open -- '/Applications/CleanDr0p.app'"))
    }
}
