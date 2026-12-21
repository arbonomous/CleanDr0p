import AppKit
import Darwin
import Foundation

public struct AppMatchProfile: Sendable {
    public let bundleIdentifier: String?
    public let candidateNames: Set<String>
    public let compactCandidateNames: Set<String>
    public let vendorToken: String?
    public let isMultiProductVendor: Bool

    public init(
        bundleIdentifier: String?,
        candidateNames: Set<String>,
        compactCandidateNames: Set<String>,
        vendorToken: String?,
        isMultiProductVendor: Bool
    ) {
        self.bundleIdentifier = bundleIdentifier
        self.candidateNames = candidateNames
        self.compactCandidateNames = compactCandidateNames
        self.vendorToken = vendorToken
        self.isMultiProductVendor = isMultiProductVendor
    }
}

public enum ScannerService {
    private static let genericVendorTokens: Set<String> = [
        "com", "org", "net", "io", "co", "app", "apps", "mac", "macos", "osx",
        "apple", "helper", "client", "desktop", "agent", "daemon", "service",
        "launcher", "updater", "shared", "common", "core", "group", "team",
        "dev", "inc", "llc", "ltd", "software", "studios", "studio", "labs",
        "tech", "tools", "utils", "system", "local", "user", "home", "data",
        "cache", "caches", "temp", "tmp", "build", "dist", "src", "test",
        "beta", "pro", "free", "lite", "plus", "main", "installer", "uninstaller"
    ]

    private static let genericAppNameTokens: Set<String> = [
        "app", "helper", "main", "mac", "macos", "osx", "apple", "client",
        "launcher", "updater", "agent", "daemon", "desktop", "service",
        "installer", "uninstaller", "viewer", "player", "reader", "editor",
        "manager", "settings", "preferences", "utility", "utilities", "tool",
        "tools", "system", "finder", "application", "browser", "terminal"
    ]

    private static let multiProductVendors: Set<String> = [
        "apple", "google", "microsoft", "adobe", "jetbrains", "autodesk",
        "oracle", "meta", "amazon", "cisco", "vmware", "parallels",
        "intuit", "serif", "affinity", "valve", "mozilla", "dropbox",
        "spotify", "atlassian", "panic", "omnigroup", "rogueamoeba"
    ]

    private static let genericFolderNames: Set<String> = [
        "build", "dist", "src", "source", "temp", "tmp", "downloads",
        "documents", "desktop", "pictures", "movies", "music", "public",
        "library", "applications", "system", "users", "home", "cache",
        "caches", "logs", "data", "backup", "backups", "archive", "archives",
        "files", "folder", "project", "projects", "workspace", "repos",
        "output", "target", "release", "debug", "assets", "resources",
        "images", "media", "videos", "audio", "notes", "scripts", "tests",
        "config", "configs", "settings", "local", "share", "vendor",
        "packages", "modules", "node_modules", "untitled", "untitled folder",
        "new folder"
    ]

    private static let knownExtensionsToStrip: [String] = [
        ".savedstate",
        ".binarycookies",
        ".plist",
        ".log",
        ".cache",
        ".app"
    ]

    private struct SearchLocation: Sendable {
        let directory: URL
        let category: LeftoverCategory
        let allowNameMatch: Bool
        let allowNestedVendorMatch: Bool
        let isSystemScope: Bool
    }

    // MARK: - Public Metadata & Matching APIs

    public static func extractVendorToken(from bundleIdentifier: String?) -> String? {
        guard let rawID = bundleIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              !rawID.isEmpty else {
            return nil
        }
        let components = rawID.split(separator: ".").map(String.init)
        guard components.count >= 3 else {
            return nil
        }
        let candidate = components[1]
        guard candidate.count >= 4,
              !genericVendorTokens.contains(candidate) else {
            return nil
        }
        return candidate
    }

    public static func parseAppMetadata(at appURL: URL) -> AppMetadata {
        let plistURL = appURL
            .appendingPathComponent("Contents", isDirectory: true)
            .appendingPathComponent("Info.plist", isDirectory: false)

        guard let data = try? Data(contentsOf: plistURL),
              let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any] else {
            return AppMetadata()
        }

        let bundleIdentifier = normalizedOptionalString(plist["CFBundleIdentifier"])
        let bundleName = normalizedOptionalString(plist["CFBundleName"])
        let displayName = normalizedOptionalString(plist["CFBundleDisplayName"])
        let executableName = normalizedOptionalString(plist["CFBundleExecutable"])
        let shortVersion = normalizedOptionalString(plist["CFBundleShortVersionString"])
        let vendorToken = extractVendorToken(from: bundleIdentifier)

        return AppMetadata(
            bundleIdentifier: bundleIdentifier,
            bundleName: bundleName,
            displayName: displayName,
            executableName: executableName,
            shortVersion: shortVersion,
            vendorToken: vendorToken
        )
    }

    public static func makeMatchProfile(metadata: AppMetadata, appURL: URL) -> AppMatchProfile {
        let normalizedBundleID = metadata.bundleIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let fileStem = appURL.deletingPathExtension().lastPathComponent

        var candidateNames: Set<String> = []
        var compactCandidateNames: Set<String> = []

        let rawNames = [metadata.displayName, metadata.bundleName, metadata.executableName, fileStem]
        for case let raw? in rawNames {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard trimmed.count >= 3, !genericAppNameTokens.contains(trimmed) else {
                continue
            }
            candidateNames.insert(trimmed)

            let compact = compactAlphanumeric(trimmed)
            if compact.count >= 5, !genericAppNameTokens.contains(compact) {
                compactCandidateNames.insert(compact)
            }
        }

        let vendor = metadata.vendorToken?.lowercased()
        let isMultiVendor = vendor.map { multiProductVendors.contains($0) } ?? false

        return AppMatchProfile(
            bundleIdentifier: (normalizedBundleID?.isEmpty == false) ? normalizedBundleID : nil,
            candidateNames: candidateNames,
            compactCandidateNames: compactCandidateNames,
            vendorToken: vendor,
            isMultiProductVendor: isMultiVendor
        )
    }

    public static func matchReason(
        forEntryName name: String,
        profile: AppMatchProfile,
        allowNameMatch: Bool
    ) -> String? {
        let lowered = name.lowercased()

        if let bundleID = profile.bundleIdentifier, bundleID.count >= 4 {
            if let bundleMatch = bundleIdentifierMatchReason(entryName: lowered, bundleID: bundleID) {
                return bundleMatch
            }
        }

        if allowNameMatch {
            let stripped = stripKnownExtension(from: lowered)
            if profile.candidateNames.contains(lowered) || profile.candidateNames.contains(stripped) {
                return "Matches app name"
            }

            let compact = compactAlphanumeric(stripped)
            if compact.count >= 5, profile.compactCandidateNames.contains(compact) {
                return "Matches compact app name"
            }
        }

        return nil
    }

    public static func isEligibleFolderNameForLeftoverScan(_ name: String) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard trimmed.count >= 5 else {
            return false
        }
        return !genericFolderNames.contains(trimmed)
    }

    // MARK: - Main Scan Entry Point

    public static func scan(url rawURL: URL) async throws -> ScanResult {
        let startTime = Date()
        let targetURL = rawURL.standardizedFileURL
        let fileManager = FileManager.default

        guard itemExists(at: targetURL, fileManager: fileManager) else {
            throw ScanError.itemNotFound(targetURL.path)
        }

        if let reason = RemovalService.protectedReason(for: targetURL) {
            throw ScanError.protectedPath(path: targetURL.path, reason: reason)
        }

        let targetKind = determineTargetKind(for: targetURL, fileManager: fileManager)
        let metadata: AppMetadata? = (targetKind == .application) ? parseAppMetadata(at: targetURL) : nil
        let displayName = resolvedDisplayName(for: targetURL, kind: targetKind, metadata: metadata)

        let runningApps: [RunningAppInfo]
        if targetKind == .application {
            runningApps = await findRunningApps(for: targetURL, bundleIdentifier: metadata?.bundleIdentifier)
        } else {
            runningApps = []
        }

        let scanOutput = try await Task.detached(priority: .userInitiated) { () -> (items: [LeftoverItem], inaccessibleCount: Int) in
            if Task.isCancelled {
                throw ScanError.cancelled
            }

            let fm = FileManager.default
            let homeURL = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
            var candidates: [CandidateEntry] = []
            var inaccessibleCount = 0

            let primaryCategory: LeftoverCategory
            switch targetKind {
            case .application: primaryCategory = .app
            case .folder: primaryCategory = .folder
            case .file: primaryCategory = .file
            }

            candidates.append(
                CandidateEntry(
                    url: targetURL,
                    category: primaryCategory,
                    isPrimaryTarget: true,
                    matchReason: targetKind == .application ? "Dropped application bundle" : "Dropped item"
                )
            )

            switch targetKind {
            case .application:
                let profile = makeMatchProfile(metadata: metadata ?? AppMetadata(), appURL: targetURL)
                let locations = standardAppSearchLocations(homeURL: homeURL)

                for location in locations {
                    if Task.isCancelled { throw ScanError.cancelled }
                    let outcome = scanDirectory(location, profile: profile, fileManager: fm)
                    candidates.append(contentsOf: outcome.matches)
                    inaccessibleCount += outcome.inaccessibleCount
                }

                if let bundleID = profile.bundleIdentifier, bundleID.count >= 4 {
                    if Task.isCancelled { throw ScanError.cancelled }
                    let varOutcome = scanDarwinVarFolders(bundleID: bundleID, profile: profile, fileManager: fm)
                    candidates.append(contentsOf: varOutcome.matches)
                    inaccessibleCount += varOutcome.inaccessibleCount
                }

            case .folder:
                let folderName = targetURL.lastPathComponent
                if isEligibleFolderNameForLeftoverScan(folderName) {
                    let folderLocations: [SearchLocation] = [
                        SearchLocation(
                            directory: homeURL.appendingPathComponent("Library/Caches", isDirectory: true),
                            category: .caches,
                            allowNameMatch: true,
                            allowNestedVendorMatch: false,
                            isSystemScope: false
                        ),
                        SearchLocation(
                            directory: homeURL.appendingPathComponent("Library/Application Support", isDirectory: true),
                            category: .applicationSupport,
                            allowNameMatch: true,
                            allowNestedVendorMatch: false,
                            isSystemScope: false
                        ),
                        SearchLocation(
                            directory: homeURL.appendingPathComponent("Library/Preferences", isDirectory: true),
                            category: .preferences,
                            allowNameMatch: true,
                            allowNestedVendorMatch: false,
                            isSystemScope: false
                        )
                    ]

                    let loweredName = folderName.lowercased()
                    for location in folderLocations {
                        if Task.isCancelled { throw ScanError.cancelled }
                        let outcome = scanDirectoryForExactFolderName(location, targetNameLowered: loweredName, fileManager: fm)
                        candidates.append(contentsOf: outcome.matches)
                        inaccessibleCount += outcome.inaccessibleCount
                    }
                }

            case .file:
                break
            }

            let filtered = deduplicateAndPruneCandidates(candidates)
            var items: [LeftoverItem] = []
            items.reserveCapacity(filtered.count)

            for entry in filtered {
                if Task.isCancelled { throw ScanError.cancelled }
                guard !RemovalService.isProtectedPath(entry.url) else {
                    continue
                }
                let size = SizeCalculator.calculateSizeSync(of: entry.url)
                let parentPath = entry.url.deletingLastPathComponent().path
                let requiresAdmin = entry.url.path.hasPrefix("/Library/")
                    || entry.url.path.hasPrefix("/private/var/folders/")
                    || !fm.isWritableFile(atPath: parentPath)

                items.append(
                    LeftoverItem(
                        url: entry.url,
                        category: entry.category,
                        sizeBytes: size,
                        isSelected: true,
                        isPrimaryTarget: entry.isPrimaryTarget,
                        requiresAdminLikely: entry.isPrimaryTarget ? !fm.isWritableFile(atPath: parentPath) : requiresAdmin,
                        matchReason: entry.matchReason
                    )
                )
            }

            return (items: items, inaccessibleCount: inaccessibleCount)
        }.value

        let elapsed = Date().timeIntervalSince(startTime)
        return ScanResult(
            targetURL: targetURL,
            targetKind: targetKind,
            displayName: displayName,
            metadata: metadata,
            items: scanOutput.items,
            runningApps: runningApps,
            inaccessibleDirectoryCount: scanOutput.inaccessibleCount,
            scanDuration: elapsed
        )
    }

    // MARK: - Running Application Detection & Termination

    @MainActor
    public static func findRunningApps(for targetURL: URL, bundleIdentifier: String?) -> [RunningAppInfo] {
        let normalizedTarget = normalizedPathForCompare(targetURL.path)
        let targetPrefix = normalizedTarget.hasSuffix("/") ? normalizedTarget : normalizedTarget + "/"
        let targetBundleID = bundleIdentifier?.lowercased()

        var seenPIDs: Set<pid_t> = []
        var matches: [RunningAppInfo] = []

        for app in NSWorkspace.shared.runningApplications {
            let pid = app.processIdentifier
            guard pid > 0, !seenPIDs.contains(pid), !app.isTerminated else {
                continue
            }

            var isMatch = false

            if let targetBundleID = targetBundleID,
               let runningID = app.bundleIdentifier?.lowercased(),
               runningID == targetBundleID {
                isMatch = true
            }

            if !isMatch, let runningURL = app.bundleURL {
                let runningPath = normalizedPathForCompare(runningURL.path)
                if runningPath == normalizedTarget || runningPath.hasPrefix(targetPrefix) {
                    isMatch = true
                }
            }

            if isMatch {
                seenPIDs.insert(pid)
                let name = app.localizedName ?? app.bundleURL?.deletingPathExtension().lastPathComponent ?? "PID \(pid)"
                matches.append(
                    RunningAppInfo(
                        id: pid,
                        localizedName: name,
                        bundleIdentifier: app.bundleIdentifier,
                        bundleURL: app.bundleURL
                    )
                )
            }
        }

        return matches
    }

    /// Requests termination for the provided running apps and returns any that remain alive after waiting briefly.
    public static func terminateRunningApps(_ apps: [RunningAppInfo], force: Bool = false) async -> [RunningAppInfo] {
        guard !apps.isEmpty else { return [] }

        let pids = apps.map { $0.id }
        await MainActor.run {
            for pid in pids {
                guard let running = NSRunningApplication(processIdentifier: pid), !running.isTerminated else {
                    continue
                }
                if force {
                    _ = running.forceTerminate()
                } else {
                    _ = running.terminate()
                }
            }
        }

        // Poll briefly (up to ~1.5s) to allow graceful shutdown.
        let attempts = force ? 8 : 15
        for _ in 0..<attempts {
            try? await Task.sleep(nanoseconds: 100_000_000)
            let remaining = await MainActor.run {
                apps.filter { info in
                    guard let running = NSRunningApplication(processIdentifier: info.id) else {
                        return false
                    }
                    return !running.isTerminated
                }
            }
            if remaining.isEmpty {
                return []
            }
        }

        return await MainActor.run {
            apps.filter { info in
                guard let running = NSRunningApplication(processIdentifier: info.id) else {
                    return false
                }
                return !running.isTerminated
            }
        }
    }

    // MARK: - Private Directory Scanning Helpers

    private struct CandidateEntry: Sendable {
        let url: URL
        let category: LeftoverCategory
        let isPrimaryTarget: Bool
        let matchReason: String
    }

    private struct DirectoryScanOutcome: Sendable {
        let matches: [CandidateEntry]
        let inaccessibleCount: Int
    }

    private static func standardAppSearchLocations(homeURL: URL) -> [SearchLocation] {
        [
            // User ~/Library locations
            SearchLocation(
                directory: homeURL.appendingPathComponent("Library/Application Support", isDirectory: true),
                category: .applicationSupport,
                allowNameMatch: true,
                allowNestedVendorMatch: true,
                isSystemScope: false
            ),
            SearchLocation(
                directory: homeURL.appendingPathComponent("Library/Caches", isDirectory: true),
                category: .caches,
                allowNameMatch: true,
                allowNestedVendorMatch: true,
                isSystemScope: false
            ),
            SearchLocation(
                directory: homeURL.appendingPathComponent("Library/Preferences", isDirectory: true),
                category: .preferences,
                allowNameMatch: true,
                allowNestedVendorMatch: false,
                isSystemScope: false
            ),
            SearchLocation(
                directory: homeURL.appendingPathComponent("Library/Preferences/ByHost", isDirectory: true),
                category: .preferences,
                allowNameMatch: true,
                allowNestedVendorMatch: false,
                isSystemScope: false
            ),
            SearchLocation(
                directory: homeURL.appendingPathComponent("Library/Saved Application State", isDirectory: true),
                category: .savedState,
                allowNameMatch: true,
                allowNestedVendorMatch: false,
                isSystemScope: false
            ),
            SearchLocation(
                directory: homeURL.appendingPathComponent("Library/Logs", isDirectory: true),
                category: .logs,
                allowNameMatch: true,
                allowNestedVendorMatch: true,
                isSystemScope: false
            ),
            SearchLocation(
                directory: homeURL.appendingPathComponent("Library/Containers", isDirectory: true),
                category: .containers,
                allowNameMatch: false,
                allowNestedVendorMatch: false,
                isSystemScope: false
            ),
            SearchLocation(
                directory: homeURL.appendingPathComponent("Library/Group Containers", isDirectory: true),
                category: .groupContainers,
                allowNameMatch: false,
                allowNestedVendorMatch: false,
                isSystemScope: false
            ),
            SearchLocation(
                directory: homeURL.appendingPathComponent("Library/HTTPStorages", isDirectory: true),
                category: .webKit,
                allowNameMatch: true,
                allowNestedVendorMatch: false,
                isSystemScope: false
            ),
            SearchLocation(
                directory: homeURL.appendingPathComponent("Library/WebKit", isDirectory: true),
                category: .webKit,
                allowNameMatch: true,
                allowNestedVendorMatch: false,
                isSystemScope: false
            ),
            SearchLocation(
                directory: homeURL.appendingPathComponent("Library/Cookies", isDirectory: true),
                category: .cookies,
                allowNameMatch: true,
                allowNestedVendorMatch: false,
                isSystemScope: false
            ),
            SearchLocation(
                directory: homeURL.appendingPathComponent("Library/LaunchAgents", isDirectory: true),
                category: .launchAgents,
                allowNameMatch: false,
                allowNestedVendorMatch: false,
                isSystemScope: false
            ),
            SearchLocation(
                directory: homeURL.appendingPathComponent("Library/Application Scripts", isDirectory: true),
                category: .scripts,
                allowNameMatch: false,
                allowNestedVendorMatch: false,
                isSystemScope: false
            ),
            // System /Library locations
            SearchLocation(
                directory: URL(fileURLWithPath: "/Library/Application Support", isDirectory: true),
                category: .applicationSupport,
                allowNameMatch: true,
                allowNestedVendorMatch: true,
                isSystemScope: true
            ),
            SearchLocation(
                directory: URL(fileURLWithPath: "/Library/Caches", isDirectory: true),
                category: .caches,
                allowNameMatch: true,
                allowNestedVendorMatch: true,
                isSystemScope: true
            ),
            SearchLocation(
                directory: URL(fileURLWithPath: "/Library/Preferences", isDirectory: true),
                category: .preferences,
                allowNameMatch: true,
                allowNestedVendorMatch: false,
                isSystemScope: true
            ),
            SearchLocation(
                directory: URL(fileURLWithPath: "/Library/LaunchAgents", isDirectory: true),
                category: .launchAgents,
                allowNameMatch: false,
                allowNestedVendorMatch: false,
                isSystemScope: true
            ),
            SearchLocation(
                directory: URL(fileURLWithPath: "/Library/LaunchDaemons", isDirectory: true),
                category: .launchDaemons,
                allowNameMatch: false,
                allowNestedVendorMatch: false,
                isSystemScope: true
            ),
            SearchLocation(
                directory: URL(fileURLWithPath: "/Library/Logs", isDirectory: true),
                category: .logs,
                allowNameMatch: true,
                allowNestedVendorMatch: true,
                isSystemScope: true
            ),
            SearchLocation(
                directory: URL(fileURLWithPath: "/Library/PrivilegedHelperTools", isDirectory: true),
                category: .helperTools,
                allowNameMatch: false,
                allowNestedVendorMatch: false,
                isSystemScope: true
            )
        ]
    }

    private static func scanDirectory(
        _ location: SearchLocation,
        profile: AppMatchProfile,
        fileManager: FileManager
    ) -> DirectoryScanOutcome {
        guard fileManager.fileExists(atPath: location.directory.path) else {
            return DirectoryScanOutcome(matches: [], inaccessibleCount: 0)
        }

        let entries: [URL]
        do {
            entries = try fileManager.contentsOfDirectory(
                at: location.directory,
                includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
                options: []
            )
        } catch {
            let count = isPermissionDenied(error) ? 1 : 0
            return DirectoryScanOutcome(matches: [], inaccessibleCount: count)
        }

        var matches: [CandidateEntry] = []
        var inaccessibleCount = 0

        for entryURL in entries {
            let name = entryURL.lastPathComponent
            if name == "ByHost" && location.category == .preferences {
                continue
            }

            if let reason = matchReason(forEntryName: name, profile: profile, allowNameMatch: location.allowNameMatch) {
                matches.append(
                    CandidateEntry(
                        url: entryURL.standardizedFileURL,
                        category: location.category,
                        isPrimaryTarget: false,
                        matchReason: reason
                    )
                )
                continue
            }

            if location.allowNestedVendorMatch, isPotentialVendorFolder(name, profile: profile) {
                guard !SizeCalculator.isSymbolicLink(at: entryURL),
                      isDirectory(at: entryURL, fileManager: fileManager) else {
                    continue
                }

                let subEntries: [URL]
                do {
                    subEntries = try fileManager.contentsOfDirectory(
                        at: entryURL,
                        includingPropertiesForKeys: nil,
                        options: []
                    )
                } catch {
                    if isPermissionDenied(error) {
                        inaccessibleCount += 1
                    }
                    continue
                }

                for subURL in subEntries {
                    if let subReason = matchReason(
                        forEntryName: subURL.lastPathComponent,
                        profile: profile,
                        allowNameMatch: true
                    ) {
                        matches.append(
                            CandidateEntry(
                                url: subURL.standardizedFileURL,
                                category: location.category,
                                isPrimaryTarget: false,
                                matchReason: "\(subReason) (inside \(name))"
                            )
                        )
                    }
                }
            }
        }

        return DirectoryScanOutcome(matches: matches, inaccessibleCount: inaccessibleCount)
    }

    private static func scanDarwinVarFolders(
        bundleID: String,
        profile: AppMatchProfile,
        fileManager: FileManager
    ) -> DirectoryScanOutcome {
        var matches: [CandidateEntry] = []
        var inaccessibleCount = 0
        var scannedDirs: Set<String> = []

        func scanVarSubdir(_ dirURL: URL) {
            let key = normalizedPathForCompare(dirURL.path)
            guard !scannedDirs.contains(key) else { return }
            scannedDirs.insert(key)

            guard fileManager.fileExists(atPath: dirURL.path) else { return }
            let entries: [URL]
            do {
                entries = try fileManager.contentsOfDirectory(
                    at: dirURL,
                    includingPropertiesForKeys: nil,
                    options: []
                )
            } catch {
                if isPermissionDenied(error) {
                    inaccessibleCount += 1
                }
                return
            }

            for entryURL in entries {
                if let reason = matchReason(
                    forEntryName: entryURL.lastPathComponent,
                    profile: profile,
                    allowNameMatch: false
                ) {
                    matches.append(
                        CandidateEntry(
                            url: entryURL.standardizedFileURL,
                            category: .systemCaches,
                            isPrimaryTarget: false,
                            matchReason: reason
                        )
                    )
                }
            }
        }

        // First scan current user's Darwin cache & temp directories directly.
        if let userCache = darwinUserDirectory(_CS_DARWIN_USER_CACHE_DIR) {
            scanVarSubdir(userCache)
        }
        if let userTemp = darwinUserDirectory(_CS_DARWIN_USER_TEMP_DIR) {
            scanVarSubdir(userTemp)
        }

        // Also scan /private/var/folders/<2-char>/<hash>/{C,T} gracefully.
        let varFoldersRoot = URL(fileURLWithPath: "/private/var/folders", isDirectory: true)
        guard let buckets = try? fileManager.contentsOfDirectory(
            at: varFoldersRoot,
            includingPropertiesForKeys: nil,
            options: []
        ) else {
            return DirectoryScanOutcome(matches: matches, inaccessibleCount: inaccessibleCount)
        }

        for bucketURL in buckets {
            guard !SizeCalculator.isSymbolicLink(at: bucketURL),
                  isDirectory(at: bucketURL, fileManager: fileManager) else {
                continue
            }

            guard let hashes = try? fileManager.contentsOfDirectory(
                at: bucketURL,
                includingPropertiesForKeys: nil,
                options: []
            ) else {
                continue
            }

            for hashURL in hashes {
                guard !SizeCalculator.isSymbolicLink(at: hashURL),
                      isDirectory(at: hashURL, fileManager: fileManager) else {
                    continue
                }
                scanVarSubdir(hashURL.appendingPathComponent("C", isDirectory: true))
                scanVarSubdir(hashURL.appendingPathComponent("T", isDirectory: true))
            }
        }

        _ = bundleID
        return DirectoryScanOutcome(matches: matches, inaccessibleCount: inaccessibleCount)
    }

    private static func scanDirectoryForExactFolderName(
        _ location: SearchLocation,
        targetNameLowered: String,
        fileManager: FileManager
    ) -> DirectoryScanOutcome {
        guard fileManager.fileExists(atPath: location.directory.path) else {
            return DirectoryScanOutcome(matches: [], inaccessibleCount: 0)
        }

        let entries: [URL]
        do {
            entries = try fileManager.contentsOfDirectory(
                at: location.directory,
                includingPropertiesForKeys: nil,
                options: []
            )
        } catch {
            let count = isPermissionDenied(error) ? 1 : 0
            return DirectoryScanOutcome(matches: [], inaccessibleCount: count)
        }

        var matches: [CandidateEntry] = []
        for entryURL in entries {
            let entryLowered = entryURL.lastPathComponent.lowercased()
            let exactMatch = entryLowered == targetNameLowered
            let plistMatch = location.category == .preferences && entryLowered == "\(targetNameLowered).plist"

            if exactMatch || plistMatch {
                matches.append(
                    CandidateEntry(
                        url: entryURL.standardizedFileURL,
                        category: location.category,
                        isPrimaryTarget: false,
                        matchReason: "Exact folder name match"
                    )
                )
            }
        }

        return DirectoryScanOutcome(matches: matches, inaccessibleCount: 0)
    }

    // MARK: - Matching & Normalization Helpers

    private static func bundleIdentifierMatchReason(entryName lowered: String, bundleID: String) -> String? {
        if lowered == bundleID {
            return "Matches bundle identifier"
        }

        if hasDelimitedPrefix(lowered, prefix: bundleID) {
            return "Matches bundle identifier"
        }

        let groupPrefix = "group.\(bundleID)"
        if lowered == groupPrefix || hasDelimitedPrefix(lowered, prefix: groupPrefix) {
            return "Matches group container identifier"
        }

        // Apple Team-ID prefixed container/script identifiers: e.g. 9BNSXJN65R.com.example.App
        if let dotIndex = lowered.firstIndex(of: ".") {
            let prefix = lowered[..<dotIndex]
            let remainder = lowered[lowered.index(after: dotIndex)...]
            if prefix.count == 10 && prefix.allSatisfy({ ($0.isASCII && ($0.isLetter || $0.isNumber)) }) {
                let rest = String(remainder)
                if rest == bundleID || hasDelimitedPrefix(rest, prefix: bundleID) {
                    return "Matches team-prefixed bundle identifier"
                }
            }
        }

        return nil
    }

    private static func hasDelimitedPrefix(_ text: String, prefix: String) -> Bool {
        guard text.hasPrefix(prefix), text.count > prefix.count else {
            return false
        }
        let nextChar = text[text.index(text.startIndex, offsetBy: prefix.count)]
        return nextChar == "." || nextChar == "-" || nextChar == "_"
    }

    private static func isPotentialVendorFolder(_ name: String, profile: AppMatchProfile) -> Bool {
        guard let vendorToken = profile.vendorToken, !vendorToken.isEmpty else {
            return false
        }
        let lowered = name.lowercased()
        let compact = compactAlphanumeric(lowered)
        let compactVendor = compactAlphanumeric(vendorToken)
        if lowered == vendorToken || (!compactVendor.isEmpty && compact == compactVendor) {
            return true
        }
        if profile.isMultiProductVendor && lowered.contains(vendorToken) {
            return true
        }
        return false
    }

    private static func stripKnownExtension(from loweredName: String) -> String {
        for ext in knownExtensionsToStrip where loweredName.hasSuffix(ext) {
            return String(loweredName.dropLast(ext.count))
        }
        return loweredName
    }

    private static func compactAlphanumeric(_ input: String) -> String {
        String(input.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }).lowercased()
    }

    private static func normalizedOptionalString(_ raw: Any?) -> String? {
        guard let value = raw as? String else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func resolvedDisplayName(for url: URL, kind: DropTargetKind, metadata: AppMetadata?) -> String {
        if kind == .application {
            if let display = metadata?.displayName { return display }
            if let bundleName = metadata?.bundleName { return bundleName }
            return url.deletingPathExtension().lastPathComponent
        }
        return url.lastPathComponent
    }

    private static func determineTargetKind(for url: URL, fileManager: FileManager) -> DropTargetKind {
        let isDir = isDirectory(at: url, fileManager: fileManager)
        if isDir && url.pathExtension.lowercased() == "app" {
            return .application
        }
        return isDir ? .folder : .file
    }

    private static func itemExists(at url: URL, fileManager: FileManager) -> Bool {
        (try? fileManager.attributesOfItem(atPath: url.path)) != nil
    }

    private static func isDirectory(at url: URL, fileManager: FileManager) -> Bool {
        guard let attrs = try? fileManager.attributesOfItem(atPath: url.path),
              let type = attrs[.type] as? FileAttributeType else {
            return false
        }
        return type == .typeDirectory
    }

    private static func darwinUserDirectory(_ name: Int32) -> URL? {
        let required = confstr(name, nil, 0)
        guard required > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: required)
        let written = confstr(name, &buffer, required)
        guard written > 0 else { return nil }
        let path = String(cString: buffer)
        guard !path.isEmpty else { return nil }
        return URL(fileURLWithPath: path, isDirectory: true)
    }

    private static func deduplicateAndPruneCandidates(_ candidates: [CandidateEntry]) -> [CandidateEntry] {
        var seen: Set<String> = []
        var unique: [CandidateEntry] = []

        for entry in candidates {
            let key = normalizedPathForCompare(entry.url.path)
            if !seen.contains(key) {
                seen.insert(key)
                unique.append(entry)
            }
        }

        // Sort shortest normalized paths first so parent directories precede descendants.
        let sorted = unique.sorted { lhs, rhs in
            if lhs.isPrimaryTarget != rhs.isPrimaryTarget {
                return lhs.isPrimaryTarget
            }
            return normalizedPathForCompare(lhs.url.path).count < normalizedPathForCompare(rhs.url.path).count
        }

        var kept: [CandidateEntry] = []
        var keptPrefixes: [String] = []

        for entry in sorted {
            let normalized = normalizedPathForCompare(entry.url.path)
            let isDescendant = keptPrefixes.contains { prefix in
                normalized.hasPrefix(prefix)
            }
            if isDescendant {
                continue
            }
            kept.append(entry)
            keptPrefixes.append(normalized.hasSuffix("/") ? normalized : normalized + "/")
        }

        return kept
    }

    private static func normalizedPathForCompare(_ path: String) -> String {
        var standardized = URL(fileURLWithPath: path).standardizedFileURL.path
        while standardized.count > 1 && standardized.hasSuffix("/") {
            standardized.removeLast()
        }
        if standardized == "/var" {
            return "/private/var"
        }
        if standardized.hasPrefix("/var/") {
            return "/private" + standardized
        }
        return standardized
    }

    private static func isPermissionDenied(_ error: Error) -> Bool {
        let nsError = error as NSError
        if nsError.domain == NSCocoaErrorDomain &&
            (nsError.code == CocoaError.fileReadNoPermission.rawValue ||
             nsError.code == CocoaError.fileWriteNoPermission.rawValue) {
            return true
        }
        if nsError.domain == NSPOSIXErrorDomain &&
            (nsError.code == Int(EACCES) || nsError.code == Int(EPERM)) {
            return true
        }
        if let underlying = nsError.userInfo[NSUnderlyingErrorKey] as? Error {
            return isPermissionDenied(underlying)
        }
        return false
    }
}
