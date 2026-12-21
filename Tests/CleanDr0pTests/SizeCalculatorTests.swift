import CleanDr0pCore
import Foundation
import XCTest

final class SizeCalculatorTests: XCTestCase {
    func testDirectorySizeDoesNotFollowExternalSymlinks() throws {
        let fileManager = FileManager.default
        let tempRoot = fileManager.temporaryDirectory
            .appendingPathComponent("CleanDr0pSizeTest-\(UUID().uuidString)", isDirectory: true)
        let targetDir = tempRoot.appendingPathComponent("target", isDirectory: true)
        let externalDir = tempRoot.appendingPathComponent("external", isDirectory: true)

        try fileManager.createDirectory(at: targetDir, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: externalDir, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: tempRoot) }

        // Write a small file inside targetDir (8 KB).
        let smallFile = targetDir.appendingPathComponent("small.bin")
        try Data(repeating: 0xAA, count: 8 * 1024).write(to: smallFile)

        // Write a much larger file outside targetDir (2 MB).
        let largeExternalFile = externalDir.appendingPathComponent("large.bin")
        try Data(repeating: 0xBB, count: 2 * 1024 * 1024).write(to: largeExternalFile)

        // Create symlink inside targetDir pointing outside to externalDir.
        let symlinkURL = targetDir.appendingPathComponent("external-link")
        try fileManager.createSymbolicLink(at: symlinkURL, withDestinationURL: externalDir)

        XCTAssertTrue(SizeCalculator.isSymbolicLink(at: symlinkURL))

        let calculatedSize = SizeCalculator.calculateSizeSync(of: targetDir)
        XCTAssertGreaterThan(calculatedSize, 0)
        // Must stay far below the 2 MB external directory size.
        XCTAssertLessThan(calculatedSize, 512 * 1024)
    }

    func testSingleSymlinkReturnsOnlyLinkSize() throws {
        let fileManager = FileManager.default
        let tempRoot = fileManager.temporaryDirectory
            .appendingPathComponent("CleanDr0pSymlinkTest-\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: tempRoot) }

        let largeFile = tempRoot.appendingPathComponent("large.bin")
        try Data(repeating: 0xCC, count: 1024 * 1024).write(to: largeFile)

        let symlinkURL = tempRoot.appendingPathComponent("link.bin")
        try fileManager.createSymbolicLink(at: symlinkURL, withDestinationURL: largeFile)

        let linkSize = SizeCalculator.calculateSizeSync(of: symlinkURL)
        XCTAssertLessThan(linkSize, 4096)
    }
}
