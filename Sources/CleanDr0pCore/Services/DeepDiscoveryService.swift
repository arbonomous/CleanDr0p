import Darwin
import Foundation

public enum DeepDiscoveryService {
    private static let maxSpotlightTimeoutSeconds: TimeInterval = 4.0
    private static let maxSpotlightNameResults = 25
    private static let maxTemporalWindowSeconds: TimeInterval = TemporalWindow.twentyFourHours.seconds

    private static let userContentFolderNames: [String] = [
        "Downloads",
        "Desktop",
        "Documents",
        "Developer",
        "Projects",
        "Code",
        "Workspace",
        "Sites"
    ]

    private static let libraryTemporalRelativeDirs: [String] = [
        "Library/Application Support",
        "Library/Caches",
        "Library/Preferences",
        "Library/Logs",
        "Library/LaunchAgents",
        "Library/Containers",
        "Library/Saved Application State",
        "Library/Developer/Xcode/DerivedData"
    ]

    private static let xdgTemporalRelativeDirs: [String] = [
        ".config",
        ".cache",
        ".local/share"
    ]

    private static let excludedLibraryPrefixes: [String] = [
        "Library/Mail",
        "Library/Messages",
        "Library/Photos",
        "Library/Keychains",
        "Library/Safari",
        "Library/Biome",
        "Library/Metadata",
        "Library/CoreFollowUp",
        "Library/Assistant",
        "Library/Accounts",
        "Library/Calendars",
        "Library/Contacts",
        "Library/Cookies",
        "Library/Suggestions",
        "Library/Trial",
        "Library/Spotlight",
        "Library/Group Containers/group.com.apple.",
        "Library/Caches/com.apple.",
        "Library/Containers/com.apple.",
        "Pictures/Photos Library.photoslibrary"
    ]

    private static let excludedPathFragments: [String] = [
        "/node_modules/",
        "/.git/",
        "/.build/",
        "/.swiftpm/",
        "/__pycache__/",
        "/.venv/"
    ]

    private static let symlinkScanRelativeDirs: [String] = [
        "Desktop",
        "Downloads",
        "Documents",
        "Developer",
        "Projects",
        "Library/Application Support",
        "Library/LaunchAgents",
        ".config",
        ".local/bin"
    ]

    // MARK: - Smart Noise & Location Filtering

    public static func isExcludedFromHeuristicDiscovery(
        _ url: URL,
        homeDirectory: String = NSHomeDirectory()
    ) -> Bool {
        if RemovalService.isProtectedPath(url, homeDirectory: homeDirectory) {
            return true
        }

        let normalizedPath = canonicalPath(url.path)
        let normalizedHome = canonicalPath(homeDirectory)

        for fragment in excludedPathFragments {
            if normalizedPath.contains(fragment) {
                return true
            }
        }

        let homePrefix = normalizedHome == "/" ? "/" : normalizedHome + "/"
        guard normalizedPath.hasPrefix(homePrefix) else {
            return false
        }

        let relative = String(normalizedPath.dropFirst(homePrefix.count))
        for excludedPrefix in excludedLibraryPrefixes {
            if relative == excludedPrefix || relative.hasPrefix(excludedPrefix) {
                if excludedPrefix.hasSuffix(".") || relative == excludedPrefix || relative.hasPrefix(excludedPrefix + "/") {
                    return true
                }
            }
        }

        return false
    }

    public static func isEligibleTemporalLocation(
        _ url: URL,
        targetParentPaths: Set<String>,
        homeDirectory: String = NSHomeDirectory()
    ) -> Bool {
        let candidatePath = canonicalPath(url.path)
        let parentPath = canonicalPath(url.deletingLastPathComponent().path)
        let normalizedHome = canonicalPath(homeDirectory)

        // Direct siblings of any dropped target.
        if targetParentPaths.contains(parentPath) {
            return true
        }

        let homePrefix = normalizedHome == "/" ? "/" : normalizedHome + "/"
        guard candidatePath.hasPrefix(homePrefix) else {
            return false
        }

        let relative = String(candidatePath.dropFirst(homePrefix.count))
        let components = relative.split(separator: "/").map(String.init)
        guard !components.isEmpty else {
            return false
        }

        // Top-level non-protected dotfile/folder inside ~
        if components.count == 1 && components[0].hasPrefix(".") {
            return true
        }

        // Depth 1–2 items inside user content/project directories.
        if userContentFolderNames.contains(components[0]) && (components.count == 2 || components.count == 3) {
            return true
        }

        // Direct top-level children of curated ~/Library and XDG roots.
        for dirRelative in libraryTemporalRelativeDirs + xdgTemporalRelativeDirs {
            let dirComponents = dirRelative.split(separator: "/").map(String.init)
            if components.count == dirComponents.count + 1 && Array(components.prefix(dirComponents.count)) == dirComponents {
                return true
            }
        }

        return false
    }

    // MARK: - Creation-Time Correlation (±15m / ±1h / ±24h)

    public static func scanTemporalMatches(
        for targets: [(url: URL, creationDate: Date)],
        homeDirectory: String = NSHomeDirectory(),
        includeSpotlight: Bool = true,
        maxResults: Int = 50,
        fileManager: FileManager = .default
    ) -> (matches: [DiscoveredCandidate], inaccessibleCount: Int) {
        guard !targets.isEmpty else {
            return ([], 0)
        }

        let homeURL = URL(fileURLWithPath: homeDirectory, isDirectory: true)
        let normalizedTargets = targets.map { canonicalPath($0.url.path) }
        let targetParentPaths = Set(targets.map { canonicalPath($0.url.deletingLastPathComponent().path) })
        let anchorDates = targets.map { $0.creationDate }

        var seenPaths: Set<String> = []
        var candidateURLs: [URL] = []
        var inaccessibleCount = 0

        func addCandidateURL(_ url: URL) {
            let standardized = url.standardizedFileURL
            let key = canonicalPath(standardized.path)
            guard !seenPaths.contains(key) else { return }
            seenPaths.insert(key)
            candidateURLs.append(standardized)
        }

        // 1. Direct scan of siblings of dropped targets.
        for parentPath in targetParentPaths {
            let parentURL = URL(fileURLWithPath: parentPath, isDirectory: true)
            let outcome = directChildren(of: parentURL, fileManager: fileManager)
            inaccessibleCount += outcome.inaccessibleCount
            outcome.children.forEach(addCandidateURL)
        }

        // 2. Direct scan of home dotfiles.
        let homeOutcome = directChildren(of: homeURL, fileManager: fileManager)
        inaccessibleCount += homeOutcome.inaccessibleCount
        for entry in homeOutcome.children where entry.lastPathComponent.hasPrefix(".") {
            addCandidateURL(entry)
        }

        // 3. Direct scan of depth 1–2 user content/project directories.
        for name in userContentFolderNames {
            let dirURL = homeURL.appendingPathComponent(name, isDirectory: true)
            guard fileManager.fileExists(atPath: dirURL.path) else { continue }
            let level1 = directChildren(of: dirURL, fileManager: fileManager)
            inaccessibleCount += level1.inaccessibleCount
            for child in level1.children {
                addCandidateURL(child)
                let childPath = canonicalPath(child.path)
                if !isExcludedFromHeuristicDiscovery(child, homeDirectory: homeDirectory),
                   !isTargetOrDescendant(childPath, targets: normalizedTargets),
                   !SizeCalculator.isSymbolicLink(at: child),
                   isDirectory(at: child, fileManager: fileManager),
                   child.pathExtension.lowercased() != "app" {
                    let level2 = directChildren(of: child, fileManager: fileManager)
                    level2.children.forEach(addCandidateURL)
                }
            }
        }

        // 4. Direct scan of curated ~/Library and XDG roots (top-level only).
        for relative in libraryTemporalRelativeDirs + xdgTemporalRelativeDirs {
            let dirURL = homeURL.appendingPathComponent(relative, isDirectory: true)
            guard fileManager.fileExists(atPath: dirURL.path) else { continue }
            let outcome = directChildren(of: dirURL, fileManager: fileManager)
            inaccessibleCount += outcome.inaccessibleCount
            outcome.children.forEach(addCandidateURL)
        }

        // 5. Spotlight whole-home temporal lookup (filtered to eligible smart locations).
        if includeSpotlight && !Task.isCancelled {
            let spotlightURLs = spotlightTemporalURLs(
                around: anchorDates,
                maxWindowSeconds: maxTemporalWindowSeconds,
                scopeDirectory: homeDirectory
            )
            spotlightURLs.forEach(addCandidateURL)
        }

        var scored: [(candidate: DiscoveredCandidate, absDelta: TimeInterval)] = []
        for url in candidateURLs {
            if Task.isCancelled { break }
            let path = canonicalPath(url.path)
            guard !isTargetOrDescendant(path, targets: normalizedTargets) else { continue }
            guard !isExcludedFromHeuristicDiscovery(url, homeDirectory: homeDirectory) else { continue }
            guard isEligibleTemporalLocation(url, targetParentPaths: targetParentPaths, homeDirectory: homeDirectory) else {
                continue
            }
            guard let candidateCreated = creationDate(of: url, fileManager: fileManager) else { continue }

            let nearestDelta = anchorDates
                .map { candidateCreated.timeIntervalSince($0) }
                .min(by: { abs($0) < abs($1) })

            guard let delta = nearestDelta, abs(delta) <= maxTemporalWindowSeconds else {
                continue
            }

            let candidate = DiscoveredCandidate(
                url: url,
                category: .timeCorrelated,
                confidence: .possible,
                matchReason: "Created nearby",
                creationDeltaSeconds: delta,
                isTemporalOnly: true
            )
            scored.append((candidate: candidate, absDelta: abs(delta)))
        }

        let sorted = scored
            .sorted { lhs, rhs in
                if lhs.absDelta != rhs.absDelta {
                    return lhs.absDelta < rhs.absDelta
                }
                return lhs.candidate.url.path.localizedCaseInsensitiveCompare(rhs.candidate.url.path) == .orderedAscending
            }
            .prefix(maxResults)
            .map { $0.candidate }

        return (matches: Array(sorted), inaccessibleCount: inaccessibleCount)
    }

    // MARK: - Sibling & Fuzzy Name Links

    public static func scanSiblingAndFuzzyMatches(
        for targets: [URL],
        tokens: [String],
        homeDirectory: String = NSHomeDirectory(),
        includeSpotlight: Bool = true,
        fileManager: FileManager = .default
    ) -> [DiscoveredCandidate] {
        let eligibleTokens = Array(
            Set(
                tokens
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
                    .filter { $0.count >= 4 && ScannerService.isEligibleFolderNameForLeftoverScan($0) || ($0.count == 4 && isSafeFourCharToken($0)) }
            )
        ).sorted { $0.count > $1.count }

        guard !eligibleTokens.isEmpty else {
            return []
        }

        let normalizedTargets = targets.map { canonicalPath($0.path) }
        let targetParentPaths = Set(targets.map { canonicalPath($0.deletingLastPathComponent().path) })

        var results: [DiscoveredCandidate] = []
        var seen: Set<String> = []

        // 1. Direct siblings with delimited prefix/suffix/token match.
        for parentPath in targetParentPaths {
            let parentURL = URL(fileURLWithPath: parentPath, isDirectory: true)
            let children = directChildren(of: parentURL, fileManager: fileManager).children
            for child in children {
                let path = canonicalPath(child.path)
                guard !seen.contains(path),
                      !isTargetOrDescendant(path, targets: normalizedTargets),
                      !isExcludedFromHeuristicDiscovery(child, homeDirectory: homeDirectory) else {
                    continue
                }

                let loweredName = child.lastPathComponent.lowercased()
                let isRelatedSibling = eligibleTokens.contains { token in
                    matchesDelimitedToken(token, in: loweredName)
                }

                if isRelatedSibling {
                    seen.insert(path)
                    results.append(
                        DiscoveredCandidate(
                            url: child.standardizedFileURL,
                            category: .relatedFiles,
                            confidence: .possible,
                            matchReason: "Related sibling name"
                        )
                    )
                }
            }
        }

        // 2. Spotlight whole-home name matches (up to 3 highest-signal tokens, length >= 5).
        if includeSpotlight && !Task.isCancelled {
            let spotlightTokens = Array(eligibleTokens.filter { $0.count >= 5 }.prefix(3))
            if !spotlightTokens.isEmpty {
                let hits = spotlightNameURLs(for: spotlightTokens, scopeDirectory: homeDirectory)
                var added = 0
                for hit in hits {
                    if added >= maxSpotlightNameResults { break }
                    let path = canonicalPath(hit.path)
                    guard !seen.contains(path),
                          !isTargetOrDescendant(path, targets: normalizedTargets),
                          !isExcludedFromHeuristicDiscovery(hit, homeDirectory: homeDirectory) else {
                        continue
                    }
                    seen.insert(path)
                    added += 1
                    results.append(
                        DiscoveredCandidate(
                            url: hit.standardizedFileURL,
                            category: .relatedFiles,
                            confidence: .possible,
                            matchReason: "Spotlight name match"
                        )
                    )
                }
            }
        }

        return results
    }

    // MARK: - Incoming Symlinks Only

    public static func scanIncomingSymlinks(
        for targets: [URL],
        homeDirectory: String = NSHomeDirectory(),
        fileManager: FileManager = .default
    ) -> [DiscoveredCandidate] {
        guard !targets.isEmpty else { return [] }

        let homeURL = URL(fileURLWithPath: homeDirectory, isDirectory: true)
        let normalizedTargets = targets.map { canonicalPath($0.path) }
        var searchDirs: [URL] = targets.map { $0.deletingLastPathComponent() }
        searchDirs.append(homeURL)
        for rel in symlinkScanRelativeDirs {
            searchDirs.append(homeURL.appendingPathComponent(rel, isDirectory: true))
        }

        var scannedDirs: Set<String> = []
        var seenLinks: Set<String> = []
        var results: [DiscoveredCandidate] = []

        for dirURL in searchDirs {
            let dirKey = canonicalPath(dirURL.path)
            guard !scannedDirs.contains(dirKey) else { continue }
            scannedDirs.insert(dirKey)

            guard fileManager.fileExists(atPath: dirURL.path) else { continue }
            let entries = directChildren(of: dirURL, fileManager: fileManager).children

            for entry in entries {
                guard SizeCalculator.isSymbolicLink(at: entry) else { continue }
                let entryPath = canonicalPath(entry.path)
                guard !seenLinks.contains(entryPath),
                      !isTargetOrDescendant(entryPath, targets: normalizedTargets),
                      !RemovalService.isProtectedPath(entry, homeDirectory: homeDirectory) else {
                    continue
                }

                guard let rawDestination = try? fileManager.destinationOfSymbolicLink(atPath: entry.path) else {
                    continue
                }

                let resolvedDestination: String
                if rawDestination.hasPrefix("/") {
                    resolvedDestination = canonicalPath(rawDestination)
                } else {
                    let combined = entry.deletingLastPathComponent().appendingPathComponent(rawDestination).path
                    resolvedDestination = canonicalPath(combined)
                }

                if isTargetOrDescendant(resolvedDestination, targets: normalizedTargets) {
                    seenLinks.insert(entryPath)
                    results.append(
                        DiscoveredCandidate(
                            url: entry.standardizedFileURL,
                            category: .symlinks,
                            confidence: .possible,
                            matchReason: "Incoming symlink to target"
                        )
                    )
                }
            }
        }

        return results
    }

    // MARK: - Spotlight Execution (mdfind)

    public static func spotlightTemporalURLs(
        around anchorDates: [Date],
        maxWindowSeconds: TimeInterval,
        scopeDirectory: String
    ) -> [URL] {
        guard !anchorDates.isEmpty else { return [] }

        let intervals = mergeIntervals(
            anchorDates.map { date in
                (start: date.addingTimeInterval(-maxWindowSeconds), end: date.addingTimeInterval(maxWindowSeconds))
            }
        )

        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]

        let clauses = intervals.map { interval in
            let startISO = formatter.string(from: interval.start)
            let endISO = formatter.string(from: interval.end)
            return "(kMDItemFSCreationDate >= $time.iso(\(startISO)) && kMDItemFSCreationDate <= $time.iso(\(endISO)))"
        }
        let query = clauses.joined(separator: " || ")
        let args = ["-0", "-onlyin", scopeDirectory, query]
        return runSpotlightQuery(arguments: args)
    }

    public static func spotlightNameURLs(
        for tokens: [String],
        scopeDirectory: String
    ) -> [URL] {
        var seen: Set<String> = []
        var urls: [URL] = []

        for token in tokens {
            let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.count >= 5 else { continue }
            let args = ["-0", "-onlyin", scopeDirectory, "-name", trimmed]
            for url in runSpotlightQuery(arguments: args) {
                let key = canonicalPath(url.path)
                if !seen.contains(key) {
                    seen.insert(key)
                    urls.append(url)
                }
            }
        }

        return urls
    }

    private static func runSpotlightQuery(arguments: [String]) -> [URL] {
        let executablePath = "/usr/bin/mdfind"
        let fileManager = FileManager.default
        guard fileManager.isExecutableFile(atPath: executablePath), !Task.isCancelled else {
            return []
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: executablePath)
        process.arguments = arguments

        let stdoutPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice

        let timeoutItem = DispatchWorkItem { [weak process] in
            if let proc = process, proc.isRunning {
                proc.terminate()
            }
        }

        do {
            try process.run()
        } catch {
            return []
        }

        DispatchQueue.global(qos: .utility).asyncAfter(
            deadline: .now() + maxSpotlightTimeoutSeconds,
            execute: timeoutItem
        )

        // Always read stdout BEFORE waitUntilExit() to avoid pipe buffer deadlocks.
        let data = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        timeoutItem.cancel()

        guard !data.isEmpty else {
            return []
        }

        let parts = data.split(separator: 0)
        var urls: [URL] = []
        urls.reserveCapacity(parts.count)
        for slice in parts {
            guard let path = String(data: Data(slice), encoding: .utf8), !path.isEmpty else {
                continue
            }
            urls.append(URL(fileURLWithPath: path))
        }
        return urls
    }

    // MARK: - Private Helpers

    public static func creationDate(of url: URL, fileManager: FileManager = .default) -> Date? {
        guard let attrs = try? fileManager.attributesOfItem(atPath: url.path) else {
            return nil
        }
        return attrs[.creationDate] as? Date
    }

    private static func directChildren(of directory: URL, fileManager: FileManager) -> (children: [URL], inaccessibleCount: Int) {
        guard fileManager.fileExists(atPath: directory.path) else {
            return ([], 0)
        }
        do {
            let children = try fileManager.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: nil,
                options: []
            )
            return (children, 0)
        } catch {
            return ([], isPermissionDenied(error) ? 1 : 0)
        }
    }

    private static func mergeIntervals(_ raw: [(start: Date, end: Date)]) -> [(start: Date, end: Date)] {
        let sorted = raw.sorted { $0.start < $1.start }
        var merged: [(start: Date, end: Date)] = []
        for interval in sorted {
            if let last = merged.last, interval.start <= last.end {
                merged[merged.count - 1].end = max(last.end, interval.end)
            } else {
                merged.append(interval)
            }
        }
        return merged
    }

    private static func matchesDelimitedToken(_ token: String, in nameLowered: String) -> Bool {
        if nameLowered == token {
            return true
        }
        let delimiters = CharacterSet(charactersIn: "-_. ()[]")
        let segments = nameLowered.components(separatedBy: delimiters).filter { !$0.isEmpty }
        if segments.contains(token) {
            return true
        }
        for sep in ["-", "_", ".", " "] {
            if nameLowered.hasPrefix(token + sep) || nameLowered.hasSuffix(sep + token) {
                return true
            }
        }
        return false
    }

    private static func isSafeFourCharToken(_ token: String) -> Bool {
        let blocked: Set<String> = [
            "test", "data", "logs", "temp", "dist", "docs", "code", "apps",
            "misc", "work", "home", "file", "copy", "main", "core", "util",
            "demo", "beta", "prod", "info", "help", "note", "plan", "todo"
        ]
        return !blocked.contains(token)
    }

    private static func isTargetOrDescendant(_ path: String, targets: [String]) -> Bool {
        targets.contains { target in
            path == target || path.hasPrefix(target + "/")
        }
    }

    private static func isDirectory(at url: URL, fileManager: FileManager) -> Bool {
        guard let attrs = try? fileManager.attributesOfItem(atPath: url.path),
              let type = attrs[.type] as? FileAttributeType else {
            return false
        }
        return type == .typeDirectory
    }

    private static func canonicalPath(_ path: String) -> String {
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
