import CryptoKit
import Darwin
import Foundation

public struct BuildInfo: Equatable, Sendable {
    public let version: String
    public let buildNumber: String
    public let commitSHA: String
    public let shortSHA: String
    public let buildDate: String?

    public init(
        version: String,
        buildNumber: String,
        commitSHA: String,
        shortSHA: String,
        buildDate: String? = nil
    ) {
        self.version = version
        self.buildNumber = buildNumber
        self.commitSHA = commitSHA
        self.shortSHA = shortSHA
        self.buildDate = buildDate
    }

    public var isDevelopmentBuild: Bool {
        let trimmed = commitSHA.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return trimmed.isEmpty || trimmed == "dev"
    }

    public static func current(bundle: Bundle = .main) -> BuildInfo {
        let info = bundle.infoDictionary ?? [:]
        let version = (info["CFBundleShortVersionString"] as? String) ?? "1.0.0"
        let buildNumber = (info["CFBundleVersion"] as? String) ?? "1"
        let commitSHA = ((info["CleanDr0pCommitSHA"] as? String) ?? "dev")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let rawShortSHA = ((info["CleanDr0pShortSHA"] as? String) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let shortSHA: String
        if !rawShortSHA.isEmpty {
            shortSHA = rawShortSHA
        } else if commitSHA == "dev" || commitSHA.isEmpty {
            shortSHA = "dev"
        } else {
            shortSHA = String(commitSHA.prefix(7))
        }
        let rawDate = (info["CleanDr0pBuildDate"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let buildDate = (rawDate?.isEmpty == false) ? rawDate : nil

        return BuildInfo(
            version: version,
            buildNumber: buildNumber,
            commitSHA: commitSHA.isEmpty ? "dev" : commitSHA,
            shortSHA: shortSHA,
            buildDate: buildDate
        )
    }
}

public struct UpdateManifest: Codable, Equatable, Sendable {
    public let version: String
    public let buildNumber: String
    public let commitSHA: String
    public let shortSHA: String
    public let publishedAt: String
    public let releaseNotes: String
    public let assetName: String
    public let downloadURL: URL
    public let sha256: String
    public let sizeBytes: Int64

    public init(
        version: String,
        buildNumber: String,
        commitSHA: String,
        shortSHA: String,
        publishedAt: String,
        releaseNotes: String,
        assetName: String,
        downloadURL: URL,
        sha256: String,
        sizeBytes: Int64
    ) {
        self.version = version
        self.buildNumber = buildNumber
        self.commitSHA = commitSHA
        self.shortSHA = shortSHA
        self.publishedAt = publishedAt
        self.releaseNotes = releaseNotes
        self.assetName = assetName
        self.downloadURL = downloadURL
        self.sha256 = sha256
        self.sizeBytes = sizeBytes
    }

    public var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: sizeBytes, countStyle: .file)
    }
}

public enum UpdateComparison: Equatable, Sendable {
    case updateAvailable(UpdateManifest)
    case upToDate(UpdateManifest)
    case localAhead(UpdateManifest)
}

public enum UpdateError: LocalizedError, Equatable, Sendable {
    case invalidResponse(Int)
    case noReleasePublished
    case notRunningFromAppBundle
    case checksumMismatch(expected: String, actual: String)
    case extractionFailed(String)
    case invalidDownloadedBundle(String)
    case installFailed(String)
    case userCancelledAdminAuth

    public var errorDescription: String? {
        switch self {
        case .invalidResponse(let code):
            return "GitHub returned an unexpected HTTP status (\(code))."
        case .noReleasePublished:
            return "No prebuilt release has been published on GitHub yet."
        case .notRunningFromAppBundle:
            return "Auto-update requires running CleanDr0p from its .app bundle."
        case .checksumMismatch(let expected, let actual):
            return "Download integrity check failed (expected \(expected.prefix(12))…, got \(actual.prefix(12))…)."
        case .extractionFailed(let detail):
            return "Failed to unpack the update archive: \(detail)"
        case .invalidDownloadedBundle(let detail):
            return "The downloaded app bundle is invalid: \(detail)"
        case .installFailed(let detail):
            return "Failed to install the update: \(detail)"
        case .userCancelledAdminAuth:
            return "Administrator authorization was cancelled."
        }
    }
}

public enum UpdaterService {
    public static let defaultManifestURL = URL(
        string: "https://github.com/arbonomous/CleanDr0p/releases/download/latest/update-manifest.json"
    )!

    public static let releasesPageURL = URL(
        string: "https://github.com/arbonomous/CleanDr0p/releases/tag/latest"
    )!

    public static let expectedBundleIdentifier = "com.cleandr0p.app"

    // MARK: - Comparison & Manifest Fetching

    public static func compare(current: BuildInfo, remote: UpdateManifest) -> UpdateComparison {
        if current.isDevelopmentBuild {
            return remote.commitSHA.isEmpty ? .upToDate(remote) : .updateAvailable(remote)
        }

        if current.commitSHA.lowercased() == remote.commitSHA.lowercased() {
            return .upToDate(remote)
        }

        if let currentBuild = Int(current.buildNumber), let remoteBuild = Int(remote.buildNumber) {
            if remoteBuild > currentBuild {
                return .updateAvailable(remote)
            }
            if remoteBuild < currentBuild {
                return .localAhead(remote)
            }
            // Same numeric build number but different SHA — treat as available update.
            return .updateAvailable(remote)
        }

        return .updateAvailable(remote)
    }

    public static func fetchManifest(from url: URL = defaultManifestURL) async throws -> UpdateManifest {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue("CleanDr0p-Updater/1.0", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw UpdateError.invalidResponse(-1)
        }
        if http.statusCode == 404 {
            throw UpdateError.noReleasePublished
        }
        guard (200...299).contains(http.statusCode) else {
            throw UpdateError.invalidResponse(http.statusCode)
        }

        return try JSONDecoder().decode(UpdateManifest.self, from: data)
    }

    // MARK: - Checksum & Download

    public static func sha256Hex(of fileURL: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: fileURL)
        defer { try? handle.close() }

        var hasher = SHA256()
        while true {
            guard let chunk = try handle.read(upToCount: 65_536), !chunk.isEmpty else {
                break
            }
            hasher.update(data: chunk)
        }

        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    public static func downloadArchive(
        from manifest: UpdateManifest,
        destinationURL: URL,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws {
        var request = URLRequest(url: manifest.downloadURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 120)
        request.setValue("CleanDr0p-Updater/1.0", forHTTPHeaderField: "User-Agent")

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let delegate = ArchiveDownloadDelegate(
                destinationURL: destinationURL,
                fallbackExpectedBytes: manifest.sizeBytes,
                onProgress: onProgress,
                continuation: continuation
            )
            let config = URLSessionConfiguration.ephemeral
            config.requestCachePolicy = .reloadIgnoringLocalCacheData
            config.timeoutIntervalForRequest = 30
            config.timeoutIntervalForResource = 180
            let session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
            let task = session.downloadTask(with: request)
            task.resume()
        }
    }

    // MARK: - Stage, Verify & Install

    public static func stageAndVerifyUpdate(
        manifest: UpdateManifest,
        onStageChange: @escaping @Sendable (String) -> Void,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> (stagedAppURL: URL, stagingDir: URL) {
        let fileManager = FileManager.default
        let stagingDir = fileManager.temporaryDirectory
            .appendingPathComponent("CleanDr0p-Update-\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(at: stagingDir, withIntermediateDirectories: true)

        do {
            let safeAssetName = URL(fileURLWithPath: manifest.assetName).lastPathComponent
            let archiveName = safeAssetName.isEmpty ? "CleanDr0p-universal.zip" : safeAssetName
            let archiveURL = stagingDir.appendingPathComponent(archiveName, isDirectory: false)
            let extractedDir = stagingDir.appendingPathComponent("extracted", isDirectory: true)
            try fileManager.createDirectory(at: extractedDir, withIntermediateDirectories: true)

            onProgress(0.0)
            try await downloadArchive(from: manifest, destinationURL: archiveURL, onProgress: onProgress)

            onStageChange("verifying")
            let actualSHA = try await Task.detached(priority: .userInitiated) {
                try sha256Hex(of: archiveURL)
            }.value

            let expectedSHA = manifest.sha256.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard actualSHA == expectedSHA else {
                throw UpdateError.checksumMismatch(expected: expectedSHA, actual: actualSHA)
            }

            try await Task.detached(priority: .userInitiated) {
                let dittoResult = try runProcess(
                    executable: "/usr/bin/ditto",
                    arguments: ["-x", "-k", archiveURL.path, extractedDir.path]
                )
                guard dittoResult.exitCode == 0 else {
                    throw UpdateError.extractionFailed(
                        dittoResult.stderr.isEmpty ? "ditto exited with code \(dittoResult.exitCode)." : dittoResult.stderr
                    )
                }
            }.value

            let stagedAppURL = extractedDir.appendingPathComponent("CleanDr0p.app", isDirectory: true)
            guard fileManager.fileExists(atPath: stagedAppURL.path) else {
                throw UpdateError.invalidDownloadedBundle("CleanDr0p.app was not found inside the archive.")
            }

            let executableURL = stagedAppURL
                .appendingPathComponent("Contents", isDirectory: true)
                .appendingPathComponent("MacOS", isDirectory: true)
                .appendingPathComponent("CleanDr0p", isDirectory: false)
            guard fileManager.fileExists(atPath: executableURL.path) else {
                throw UpdateError.invalidDownloadedBundle("CleanDr0p executable is missing.")
            }

            let infoPlistURL = stagedAppURL
                .appendingPathComponent("Contents", isDirectory: true)
                .appendingPathComponent("Info.plist", isDirectory: false)
            guard let plistData = try? Data(contentsOf: infoPlistURL),
                  let plist = try? PropertyListSerialization.propertyList(from: plistData, options: [], format: nil) as? [String: Any],
                  let bundleID = plist["CFBundleIdentifier"] as? String,
                  bundleID == expectedBundleIdentifier else {
                throw UpdateError.invalidDownloadedBundle("Bundle identifier does not match \(expectedBundleIdentifier).")
            }

            // Strip quarantine attribute best-effort so macOS relaunches seamlessly.
            _ = try? runProcess(
                executable: "/usr/bin/xattr",
                arguments: ["-dr", "com.apple.quarantine", stagedAppURL.path]
            )

            return (stagedAppURL: stagedAppURL, stagingDir: stagingDir)
        } catch {
            try? fileManager.removeItem(at: stagingDir)
            throw error
        }
    }

    public static func buildRelaunchSwapShellScript(
        currentAppPath: String,
        stagedAppPath: String,
        stagingDirPath: String,
        pid: Int32
    ) throws -> String {
        for path in [currentAppPath, stagedAppPath, stagingDirPath] {
            guard !containsControlCharacters(path) else {
                throw UpdateError.installFailed("Path contains invalid control characters.")
            }
        }

        let normalizedCurrent = URL(fileURLWithPath: currentAppPath).standardizedFileURL
        guard normalizedCurrent.pathExtension.lowercased() == "app" else {
            throw UpdateError.notRunningFromAppBundle
        }
        guard !RemovalService.isProtectedPath(normalizedCurrent, allowSelfBundle: true) else {
            throw UpdateError.installFailed("Target application path is protected.")
        }

        let backupPath = "\(normalizedCurrent.path).cleandr0p-backup"
        let qCurrent = RemovalService.posixSingleQuoted(normalizedCurrent.path)
        let qStaged = RemovalService.posixSingleQuoted(URL(fileURLWithPath: stagedAppPath).standardizedFileURL.path)
        let qBackup = RemovalService.posixSingleQuoted(backupPath)
        let qStagingDir = RemovalService.posixSingleQuoted(URL(fileURLWithPath: stagingDirPath).standardizedFileURL.path)

        return [
            "PID=\(pid)",
            "for _ in $(seq 1 150); do kill -0 \"$PID\" 2>/dev/null || break; sleep 0.1; done",
            "rm -rf -- \(qBackup)",
            "mv -f -- \(qCurrent) \(qBackup)",
            "if mv -f -- \(qStaged) \(qCurrent); then rm -rf -- \(qBackup); else mv -f -- \(qBackup) \(qCurrent) 2>/dev/null || true; rm -rf -- \(qStagingDir); exit 1; fi",
            "rm -rf -- \(qStagingDir)",
            "sleep 0.25",
            "open -- \(qCurrent)"
        ].joined(separator: "; ")
    }

    public static func installAndRelaunch(
        stagedAppURL: URL,
        stagingDir: URL,
        currentAppURL: URL = Bundle.main.bundleURL
    ) async throws {
        let normalizedCurrent = currentAppURL.standardizedFileURL
        guard normalizedCurrent.pathExtension.lowercased() == "app" else {
            try? FileManager.default.removeItem(at: stagingDir)
            throw UpdateError.notRunningFromAppBundle
        }
        guard !RemovalService.isProtectedPath(normalizedCurrent, allowSelfBundle: true) else {
            try? FileManager.default.removeItem(at: stagingDir)
            throw UpdateError.installFailed("Current application path is protected.")
        }

        let parentDir = normalizedCurrent.deletingLastPathComponent()
        let pid = ProcessInfo.processInfo.processIdentifier

        if FileManager.default.isWritableFile(atPath: parentDir.path) {
            let script = try buildRelaunchSwapShellScript(
                currentAppPath: normalizedCurrent.path,
                stagedAppPath: stagedAppURL.path,
                stagingDirPath: stagingDir.path,
                pid: pid
            )
            try spawnDetachedShell(script)
            return
        }

        // Fallback for root-owned /Applications: swap via AppleScript admin privileges, then relaunch detached.
        let backupPath = "\(normalizedCurrent.path).cleandr0p-backup"
        let qCurrent = RemovalService.posixSingleQuoted(normalizedCurrent.path)
        let qStaged = RemovalService.posixSingleQuoted(stagedAppURL.standardizedFileURL.path)
        let qBackup = RemovalService.posixSingleQuoted(backupPath)
        let qStagingDir = RemovalService.posixSingleQuoted(stagingDir.standardizedFileURL.path)

        let adminCommand = [
            "rm -rf -- \(qBackup)",
            "mv -f -- \(qCurrent) \(qBackup)",
            "if mv -f -- \(qStaged) \(qCurrent); then rm -rf -- \(qBackup); else mv -f -- \(qBackup) \(qCurrent) 2>/dev/null || true; exit 1; fi",
            "rm -rf -- \(qStagingDir)"
        ].joined(separator: "; ")

        let appleScriptSource = "do shell script \"\(RemovalService.appleScriptEscaped(adminCommand))\" with administrator privileges"
        let adminError: (number: Int?, message: String)? = await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                guard let script = NSAppleScript(source: appleScriptSource) else {
                    continuation.resume(returning: (nil, "Could not initialize administrator authorization script."))
                    return
                }
                var errorInfo: NSDictionary?
                _ = script.executeAndReturnError(&errorInfo)
                if let errorInfo = errorInfo {
                    let code = errorInfo[NSAppleScript.errorNumber] as? Int
                    let message = (errorInfo[NSAppleScript.errorMessage] as? String) ?? "Administrator swap failed."
                    continuation.resume(returning: (code, message))
                } else {
                    continuation.resume(returning: nil)
                }
            }
        }

        if let adminError = adminError {
            try? FileManager.default.removeItem(at: stagingDir)
            if adminError.number == -128 {
                throw UpdateError.userCancelledAdminAuth
            }
            throw UpdateError.installFailed(adminError.message)
        }

        let relaunchScript = "PID=\(pid); for _ in $(seq 1 150); do kill -0 \"$PID\" 2>/dev/null || break; sleep 0.1; done; open -- \(qCurrent)"
        try spawnDetachedShell(relaunchScript)
    }

    // MARK: - Private Helpers

    private static func containsControlCharacters(_ text: String) -> Bool {
        text.contains("\0") || text.contains("\n") || text.contains("\r")
    }

    private static func spawnDetachedShell(_ script: String) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", script]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
    }

    private static func runProcess(
        executable: String,
        arguments: [String]
    ) throws -> (exitCode: Int32, stdout: String, stderr: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe
        process.standardInput = FileHandle.nullDevice

        try process.run()
        process.waitUntilExit()

        let outData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
        let errData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
        let stdout = String(data: outData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let stderr = String(data: errData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return (process.terminationStatus, stdout, stderr)
    }
}

private final class ArchiveDownloadDelegate: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let destinationURL: URL
    private let fallbackExpectedBytes: Int64
    private let onProgress: @Sendable (Double) -> Void
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, Error>?
    private var storedError: Error?

    init(
        destinationURL: URL,
        fallbackExpectedBytes: Int64,
        onProgress: @escaping @Sendable (Double) -> Void,
        continuation: CheckedContinuation<Void, Error>
    ) {
        self.destinationURL = destinationURL
        self.fallbackExpectedBytes = fallbackExpectedBytes
        self.onProgress = onProgress
        self.continuation = continuation
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        let expected = totalBytesExpectedToWrite > 0 ? totalBytesExpectedToWrite : fallbackExpectedBytes
        guard expected > 0 else { return }
        let fraction = min(1.0, max(0.0, Double(totalBytesWritten) / Double(expected)))
        onProgress(fraction)
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        if let http = downloadTask.response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            recordError(UpdateError.invalidResponse(http.statusCode))
            return
        }

        do {
            let fileManager = FileManager.default
            if fileManager.fileExists(atPath: destinationURL.path) {
                try fileManager.removeItem(at: destinationURL)
            }
            try fileManager.moveItem(at: location, to: destinationURL)
            onProgress(1.0)
        } catch {
            recordError(error)
        }
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didCompleteWithError error: Error?
    ) {
        session.finishTasksAndInvalidate()

        lock.lock()
        let pendingError = storedError ?? error
        let cont = continuation
        continuation = nil
        lock.unlock()

        guard let cont = cont else { return }
        if let pendingError = pendingError {
            cont.resume(throwing: pendingError)
        } else if FileManager.default.fileExists(atPath: destinationURL.path) {
            cont.resume(returning: ())
        } else {
            cont.resume(throwing: UpdateError.invalidResponse(-1))
        }
    }

    private func recordError(_ error: Error) {
        lock.lock()
        if storedError == nil {
            storedError = error
        }
        lock.unlock()
    }
}
