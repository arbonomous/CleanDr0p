import CleanDr0pCore
import Foundation
import XCTest

final class DeepDiscoveryTests: XCTestCase {
    private func makeTempDir(_ prefix: String) throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(prefix)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func testNoiseExclusionsBlockPersonalStoresAndInternals() {
        let home = "/Users/tester"
        let excluded = [
            "\(home)/Library/Keychains/login.keychain-db",
            "\(home)/Library/Mail/V10",
            "\(home)/Library/Messages/chat.db",
            "\(home)/Library/Safari/History.db",
            "\(home)/Library/Group Containers/group.com.apple.notes",
            "\(home)/Library/Caches/com.apple.Safari",
            "\(home)/Developer/MyApp/node_modules/lodash",
            "\(home)/Developer/MyApp/.git/objects",
            "\(home)/.ssh/id_ed25519"
        ]

        for path in excluded {
            XCTAssertTrue(
                DeepDiscoveryService.isExcludedFromHeuristicDiscovery(
                    URL(fileURLWithPath: path),
                    homeDirectory: home
                ),
                "Expected heuristic discovery to exclude: \(path)"
            )
        }

        let allowed = [
            "\(home)/Downloads/MyApp-Installer.dmg",
            "\(home)/Developer/MyApp-Companion",
            "\(home)/Library/Caches/MyAppCache",
            "\(home)/.config/myapp"
        ]

        for path in allowed {
            XCTAssertFalse(
                DeepDiscoveryService.isExcludedFromHeuristicDiscovery(
                    URL(fileURLWithPath: path),
                    homeDirectory: home
                ),
                "Expected heuristic discovery to allow: \(path)"
            )
        }
    }

    func testSiblingFuzzyMatchingFindsDelimitedRelatedItemsOnly() throws {
        let fm = FileManager.default
        let fakeHome = try makeTempDir("SiblingHome")
        defer { try? fm.removeItem(at: fakeHome) }

        let parent = fakeHome.appendingPathComponent("Projects", isDirectory: true)
        let target = parent.appendingPathComponent("NebulaApp", isDirectory: true)
        let backup = parent.appendingPathComponent("NebulaApp-backup", isDirectory: true)
        let assets = parent.appendingPathComponent("NebulaApp_assets", isDirectory: true)
        let unrelated = parent.appendingPathComponent("TotallyDifferent", isDirectory: true)

        for dir in [target, backup, assets, unrelated] {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }

        let matches = DeepDiscoveryService.scanSiblingAndFuzzyMatches(
            for: [target],
            tokens: ["nebulaapp"],
            homeDirectory: fakeHome.path,
            includeSpotlight: false,
            fileManager: fm
        )
        let paths = Set(matches.map { $0.url.standardizedFileURL.path })

        XCTAssertTrue(paths.contains(backup.standardizedFileURL.path))
        XCTAssertTrue(paths.contains(assets.standardizedFileURL.path))
        XCTAssertFalse(paths.contains(unrelated.standardizedFileURL.path))
        XCTAssertFalse(paths.contains(target.standardizedFileURL.path))
        XCTAssertTrue(matches.allSatisfy { $0.confidence == .possible })
    }

    func testIncomingSymlinkDiscoveryIgnoresOutgoingSymlinks() throws {
        let fm = FileManager.default
        let fakeHome = try makeTempDir("SymlinkHome")
        defer { try? fm.removeItem(at: fakeHome) }

        let projects = fakeHome.appendingPathComponent("Projects", isDirectory: true)
        let desktop = fakeHome.appendingPathComponent("Desktop", isDirectory: true)
        let target = projects.appendingPathComponent("Solaris", isDirectory: true)
        let external = fakeHome.appendingPathComponent("SharedAssets", isDirectory: true)
        for dir in [projects, desktop, target, external] {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }

        // Incoming symlink pointing TO target
        let incomingLink = desktop.appendingPathComponent("Solaris-Link")
        try fm.createSymbolicLink(at: incomingLink, withDestinationURL: target)

        // Outgoing symlink INSIDE target pointing OUT to external (must NOT be returned)
        let outgoingLink = target.appendingPathComponent("assets-link")
        try fm.createSymbolicLink(at: outgoingLink, withDestinationURL: external)

        let matches = DeepDiscoveryService.scanIncomingSymlinks(
            for: [target],
            homeDirectory: fakeHome.path,
            fileManager: fm
        )
        let paths = Set(matches.map { $0.url.standardizedFileURL.path })

        XCTAssertEqual(paths, [incomingLink.standardizedFileURL.path])
        XCTAssertFalse(paths.contains(external.standardizedFileURL.path))
        XCTAssertFalse(paths.contains(outgoingLink.standardizedFileURL.path))
        XCTAssertEqual(matches.first?.category, .symlinks)
        XCTAssertEqual(matches.first?.confidence, .possible)
    }

    func testTemporalWindowFilteringAndDeltaFormatting() {
        let target = URL(fileURLWithPath: "/Users/tester/Projects/Alpha")
        let primaryItem = LeftoverItem(
            url: target,
            category: .folder,
            sizeBytes: 1000,
            isSelected: true,
            isPrimaryTarget: true,
            matchReason: "Dropped item",
            confidence: .high
        )
        let nearItem = LeftoverItem(
            url: URL(fileURLWithPath: "/Users/tester/Downloads/Alpha-setup.dmg"),
            category: .timeCorrelated,
            sizeBytes: 2000,
            isSelected: false,
            matchReason: "Created nearby",
            confidence: .possible,
            creationDeltaSeconds: 240,
            isTemporalOnly: true
        )
        let midItem = LeftoverItem(
            url: URL(fileURLWithPath: "/Users/tester/Downloads/companion-tool.zip"),
            category: .timeCorrelated,
            sizeBytes: 3000,
            isSelected: false,
            matchReason: "Created nearby",
            confidence: .possible,
            creationDeltaSeconds: -2700,
            isTemporalOnly: true
        )
        let dayItem = LeftoverItem(
            url: URL(fileURLWithPath: "/Users/tester/Desktop/notes.txt"),
            category: .timeCorrelated,
            sizeBytes: 500,
            isSelected: false,
            matchReason: "Created nearby",
            confidence: .possible,
            creationDeltaSeconds: 18_000,
            isTemporalOnly: true
        )
        let heuristicItem = LeftoverItem(
            url: URL(fileURLWithPath: "/Users/tester/Projects/Alpha-backup"),
            category: .relatedFiles,
            sizeBytes: 4000,
            isSelected: false,
            matchReason: "Related sibling name",
            confidence: .possible
        )

        var result = ScanResult(
            targetURL: target,
            targetURLs: [target, URL(fileURLWithPath: "/Users/tester/Projects/Beta")],
            targetKind: .folder,
            displayName: "2 Items",
            items: [primaryItem, nearItem, midItem, dayItem, heuristicItem],
            temporalWindow: .fifteenMinutes
        )

        XCTAssertTrue(result.isMultiTarget)
        XCTAssertEqual(nearItem.formattedCreationDelta, "Created +4m")
        XCTAssertEqual(midItem.formattedCreationDelta, "Created -45m")
        XCTAssertEqual(dayItem.formattedCreationDelta, "Created +5h")

        // ±15m includes heuristic + nearItem only
        XCTAssertEqual(result.possibleItemCount(for: .fifteenMinutes), 2)
        XCTAssertEqual(result.selectedSizeBytes, 1000)

        // ±1h adds midItem
        result.temporalWindow = .oneHour
        XCTAssertEqual(result.possibleItemCount(for: .oneHour), 3)

        // ±24h adds dayItem
        result.temporalWindow = .twentyFourHours
        XCTAssertEqual(result.possibleItemCount(for: .twentyFourHours), 4)
    }

    func testScanTemporalMatchesFindsCreatedSiblingsAndRespectsMaxResults() throws {
        let fm = FileManager.default
        let fakeHome = try makeTempDir("TemporalHome")
        defer { try? fm.removeItem(at: fakeHome) }

        let downloads = fakeHome.appendingPathComponent("Downloads", isDirectory: true)
        try fm.createDirectory(at: downloads, withIntermediateDirectories: true)

        let target = downloads.appendingPathComponent("AnchorApp", isDirectory: true)
        let companion = downloads.appendingPathComponent("CompanionFile.txt")
        try fm.createDirectory(at: target, withIntermediateDirectories: true)
        try "hello".data(using: .utf8)!.write(to: companion)

        guard let targetDate = DeepDiscoveryService.creationDate(of: target, fileManager: fm) else {
            XCTFail("Expected creation date on target directory")
            return
        }

        let outcome = DeepDiscoveryService.scanTemporalMatches(
            for: [(url: target, creationDate: targetDate)],
            homeDirectory: fakeHome.path,
            includeSpotlight: false,
            maxResults: 50,
            fileManager: fm
        )

        let paths = Set(outcome.matches.map { $0.url.standardizedFileURL.path })
        XCTAssertTrue(paths.contains(companion.standardizedFileURL.path))
        XCTAssertFalse(paths.contains(target.standardizedFileURL.path))
        XCTAssertTrue(outcome.matches.allSatisfy { $0.isTemporalOnly && $0.confidence == .possible })
    }
}
