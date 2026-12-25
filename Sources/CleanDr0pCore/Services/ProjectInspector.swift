import Foundation

public struct ProjectMetadata: Equatable, Sendable {
    public let projectNames: Set<String>
    public let bundleIdentifiers: Set<String>
    public let detectedEcosystems: [String]

    public init(
        projectNames: Set<String> = [],
        bundleIdentifiers: Set<String> = [],
        detectedEcosystems: [String] = []
    ) {
        self.projectNames = projectNames
        self.bundleIdentifiers = bundleIdentifiers
        self.detectedEcosystems = detectedEcosystems
    }
}

public struct DiscoveredCandidate: Sendable {
    public let url: URL
    public let category: LeftoverCategory
    public let confidence: MatchConfidence
    public let isPrimaryTarget: Bool
    public let matchReason: String
    public let creationDeltaSeconds: TimeInterval?
    public let isTemporalOnly: Bool

    public init(
        url: URL,
        category: LeftoverCategory,
        confidence: MatchConfidence,
        isPrimaryTarget: Bool = false,
        matchReason: String,
        creationDeltaSeconds: TimeInterval? = nil,
        isTemporalOnly: Bool = false
    ) {
        self.url = url
        self.category = category
        self.confidence = confidence
        self.isPrimaryTarget = isPrimaryTarget
        self.matchReason = matchReason
        self.creationDeltaSeconds = creationDeltaSeconds
        self.isTemporalOnly = isTemporalOnly
    }
}

public enum ProjectInspector {
    private static let maxManifestBytes: Int64 = 512 * 1024
    private static let maxPbxprojBytes: Int64 = 2 * 1024 * 1024

    private static let archiveExtensions: Set<String> = [
        "dmg", "pkg", "mpkg", "zip", "tar", "gz", "tgz", "bz2", "xz", "7z", "iso"
    ]

    private static let editorStorageLocations: [(name: String, relativePath: String)] = [
        ("VS Code", "Library/Application Support/Code/User/workspaceStorage"),
        ("VS Code Insiders", "Library/Application Support/Code - Insiders/User/workspaceStorage"),
        ("Cursor", "Library/Application Support/Cursor/User/workspaceStorage"),
        ("Windsurf", "Library/Application Support/Windsurf/User/workspaceStorage")
    ]

    // MARK: - Manifest Inspection

    public static func inspectProject(at url: URL) -> ProjectMetadata {
        let fm = FileManager.default
        let standardized = url.standardizedFileURL
        var names: Set<String> = []
        var bundleIDs: Set<String> = []
        var ecosystems: Set<String> = []

        let isDir = isDirectory(at: standardized, fileManager: fm)
        if isDir {
            addEligibleName(standardized.lastPathComponent, to: &names)
        } else {
            let stem = cleanedFileStem(for: standardized)
            addEligibleName(stem, to: &names)
            return ProjectMetadata(
                projectNames: names,
                bundleIdentifiers: bundleIDs,
                detectedEcosystems: []
            )
        }

        // package.json (Node / JS / TS)
        let packageJSON = standardized.appendingPathComponent("package.json", isDirectory: false)
        if let data = readBoundedData(at: packageJSON, maxBytes: maxManifestBytes, fileManager: fm) {
            ecosystems.insert("Node")
            if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let rawName = json["name"] as? String {
                addEligibleName(rawName, to: &names)
                if let slashIndex = rawName.lastIndex(of: "/") {
                    let unscoped = String(rawName[rawName.index(after: slashIndex)...])
                    addEligibleName(unscoped, to: &names)
                }
            }
        }

        // Package.swift (SwiftPM)
        let packageSwift = standardized.appendingPathComponent("Package.swift", isDirectory: false)
        if let text = readBoundedString(at: packageSwift, maxBytes: maxManifestBytes, fileManager: fm) {
            ecosystems.insert("Swift")
            if let match = firstRegexGroup(pattern: #"name\s*:\s*"([^"]+)""#, in: text) {
                addEligibleName(match, to: &names)
            }
        }

        // pyproject.toml (Python)
        let pyproject = standardized.appendingPathComponent("pyproject.toml", isDirectory: false)
        if let text = readBoundedString(at: pyproject, maxBytes: maxManifestBytes, fileManager: fm) {
            ecosystems.insert("Python")
            if let match = firstRegexGroup(pattern: #"(?m)^\s*name\s*=\s*["']([^"']+)["']"#, in: text) {
                addEligibleName(match, to: &names)
            }
        }

        // Cargo.toml (Rust)
        let cargo = standardized.appendingPathComponent("Cargo.toml", isDirectory: false)
        if let text = readBoundedString(at: cargo, maxBytes: maxManifestBytes, fileManager: fm) {
            ecosystems.insert("Rust")
            if let match = firstRegexGroup(pattern: #"(?m)^\s*name\s*=\s*["']([^"']+)["']"#, in: text) {
                addEligibleName(match, to: &names)
            }
        }

        // .git/config (Git remote origin repo name)
        let gitConfig = standardized
            .appendingPathComponent(".git", isDirectory: true)
            .appendingPathComponent("config", isDirectory: false)
        if let text = readBoundedString(at: gitConfig, maxBytes: maxManifestBytes, fileManager: fm) {
            ecosystems.insert("Git")
            if let repoName = extractGitOriginRepoName(from: text) {
                addEligibleName(repoName, to: &names)
            }
        }

        // *.xcodeproj / *.xcworkspace direct children
        if let children = try? fm.contentsOfDirectory(at: standardized, includingPropertiesForKeys: nil, options: []) {
            for child in children {
                let ext = child.pathExtension.lowercased()
                guard ext == "xcodeproj" || ext == "xcworkspace" else { continue }
                ecosystems.insert("Xcode")
                addEligibleName(child.deletingPathExtension().lastPathComponent, to: &names)

                if ext == "xcodeproj" {
                    let pbxproj = child.appendingPathComponent("project.pbxproj", isDirectory: false)
                    if let text = readBoundedString(at: pbxproj, maxBytes: maxPbxprojBytes, fileManager: fm) {
                        for id in allRegexGroups(
                            pattern: #"PRODUCT_BUNDLE_IDENTIFIER\s*=\s*"?([A-Za-z0-9._-]+)"?\s*;"#,
                            in: text
                        ) {
                            let trimmed = id.trimmingCharacters(in: .whitespacesAndNewlines)
                            if trimmed.count >= 4 && !trimmed.contains("$(") && trimmed.contains(".") {
                                bundleIDs.insert(trimmed)
                            }
                        }
                    }
                }
            }
        }

        return ProjectMetadata(
            projectNames: names,
            bundleIdentifiers: bundleIDs,
            detectedEcosystems: ecosystems.sorted()
        )
    }

    // MARK: - Dev-Tool & Dotfile Linkage

    public static func scanDevToolReferences(
        for targets: [URL],
        projectNames: Set<String>,
        bundleIdentifiers: Set<String>,
        homeDirectory: String = NSHomeDirectory(),
        fileManager: FileManager = .default
    ) -> (matches: [DiscoveredCandidate], inaccessibleCount: Int) {
        let homeURL = URL(fileURLWithPath: homeDirectory, isDirectory: true)
        let normalizedTargets = targets.map { canonicalPath($0.path) }
        let normalizedNames = Set(
            projectNames
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
                .filter { ScannerService.isEligibleFolderNameForLeftoverScan($0) }
        )
        let normalizedBundleIDs = Set(
            bundleIdentifiers
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
                .filter { $0.count >= 4 }
        )

        var matches: [DiscoveredCandidate] = []
        var inaccessibleCount = 0

        // 1. Xcode DerivedData (info.plist WorkspacePath exact match)
        let derivedDataOutcome = scanXcodeDerivedData(
            homeURL: homeURL,
            homeDirectory: homeDirectory,
            normalizedTargets: normalizedTargets,
            fileManager: fileManager
        )
        matches.append(contentsOf: derivedDataOutcome.matches)
        inaccessibleCount += derivedDataOutcome.inaccessibleCount

        // 2. Xcode Archives (Info.plist bundle ID or exact project name)
        let archivesOutcome = scanXcodeArchives(
            homeURL: homeURL,
            homeDirectory: homeDirectory,
            normalizedNames: normalizedNames,
            normalizedBundleIDs: normalizedBundleIDs,
            fileManager: fileManager
        )
        matches.append(contentsOf: archivesOutcome.matches)
        inaccessibleCount += archivesOutcome.inaccessibleCount

        // 3. VS Code / Insiders / Cursor / Windsurf workspaceStorage
        let editorsOutcome = scanEditorWorkspaces(
            homeURL: homeURL,
            homeDirectory: homeDirectory,
            normalizedTargets: normalizedTargets,
            fileManager: fileManager
        )
        matches.append(contentsOf: editorsOutcome.matches)
        inaccessibleCount += editorsOutcome.inaccessibleCount

        // 4. Claude Code (~/.claude/projects encoded paths)
        var claudePaths = Set(normalizedTargets)
        for target in targets {
            var raw = target.standardizedFileURL.path
            while raw.count > 1 && raw.hasSuffix("/") { raw.removeLast() }
            claudePaths.insert(raw)
            if raw.hasPrefix("/private/var/") {
                claudePaths.insert(String(raw.dropFirst("/private".count)))
            }
        }
        let claudeOutcome = scanClaudeCodeProjects(
            homeURL: homeURL,
            homeDirectory: homeDirectory,
            targetPaths: claudePaths,
            fileManager: fileManager
        )
        matches.append(contentsOf: claudeOutcome.matches)
        inaccessibleCount += claudeOutcome.inaccessibleCount

        // 5. XDG ~/.config, ~/.cache, ~/.local/share and ~/.* dotfiles
        let dotfilesOutcome = scanDotfilesAndXDG(
            homeURL: homeURL,
            homeDirectory: homeDirectory,
            normalizedNames: normalizedNames,
            fileManager: fileManager
        )
        matches.append(contentsOf: dotfilesOutcome.matches)
        inaccessibleCount += dotfilesOutcome.inaccessibleCount

        // 6. Python virtualenvs (.project exact match or Poetry/Pipenv prefix)
        let venvOutcome = scanPythonVirtualenvs(
            homeURL: homeURL,
            homeDirectory: homeDirectory,
            normalizedTargets: normalizedTargets,
            normalizedNames: normalizedNames,
            fileManager: fileManager
        )
        matches.append(contentsOf: venvOutcome.matches)
        inaccessibleCount += venvOutcome.inaccessibleCount

        return (matches: matches, inaccessibleCount: inaccessibleCount)
    }

    // MARK: - Individual Dev-Tool Scanners

    private static func scanXcodeDerivedData(
        homeURL: URL,
        homeDirectory: String,
        normalizedTargets: [String],
        fileManager: FileManager
    ) -> (matches: [DiscoveredCandidate], inaccessibleCount: Int) {
        let dir = homeURL.appendingPathComponent("Library/Developer/Xcode/DerivedData", isDirectory: true)
        guard fileManager.fileExists(atPath: dir.path) else {
            return ([], 0)
        }

        let entries: [URL]
        do {
            entries = try fileManager.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: [])
        } catch {
            return ([], isPermissionDenied(error) ? 1 : 0)
        }

        var matches: [DiscoveredCandidate] = []
        for entry in entries {
            guard !RemovalService.isProtectedPath(entry, homeDirectory: homeDirectory),
                  !SizeCalculator.isSymbolicLink(at: entry),
                  isDirectory(at: entry, fileManager: fileManager) else {
                continue
            }

            let infoPlist = entry.appendingPathComponent("info.plist", isDirectory: false)
            guard let data = readBoundedData(at: infoPlist, maxBytes: maxManifestBytes, fileManager: fileManager),
                  let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
                  let workspacePath = plist["WorkspacePath"] as? String else {
                continue
            }

            let canonicalWorkspace = canonicalPath(workspacePath)
            if matchesAnyTargetOrChild(path: canonicalWorkspace, targets: normalizedTargets) {
                matches.append(
                    DiscoveredCandidate(
                        url: entry.standardizedFileURL,
                        category: .developerData,
                        confidence: .high,
                        matchReason: "Xcode DerivedData (WorkspacePath match)"
                    )
                )
            }
        }

        return (matches, 0)
    }

    private static func scanXcodeArchives(
        homeURL: URL,
        homeDirectory: String,
        normalizedNames: Set<String>,
        normalizedBundleIDs: Set<String>,
        fileManager: FileManager
    ) -> (matches: [DiscoveredCandidate], inaccessibleCount: Int) {
        guard !normalizedNames.isEmpty || !normalizedBundleIDs.isEmpty else {
            return ([], 0)
        }

        let archivesRoot = homeURL.appendingPathComponent("Library/Developer/Xcode/Archives", isDirectory: true)
        guard fileManager.fileExists(atPath: archivesRoot.path) else {
            return ([], 0)
        }

        let dateFolders: [URL]
        do {
            dateFolders = try fileManager.contentsOfDirectory(at: archivesRoot, includingPropertiesForKeys: nil, options: [])
        } catch {
            return ([], isPermissionDenied(error) ? 1 : 0)
        }

        var matches: [DiscoveredCandidate] = []
        for dateFolder in dateFolders {
            guard !SizeCalculator.isSymbolicLink(at: dateFolder),
                  isDirectory(at: dateFolder, fileManager: fileManager),
                  let archives = try? fileManager.contentsOfDirectory(at: dateFolder, includingPropertiesForKeys: nil, options: []) else {
                continue
            }

            for archive in archives where archive.pathExtension.lowercased() == "xcarchive" {
                guard !RemovalService.isProtectedPath(archive, homeDirectory: homeDirectory) else { continue }
                let infoPlist = archive.appendingPathComponent("Info.plist", isDirectory: false)
                guard let data = readBoundedData(at: infoPlist, maxBytes: maxManifestBytes, fileManager: fileManager),
                      let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any] else {
                    continue
                }

                let appProps = plist["ApplicationProperties"] as? [String: Any]
                let bundleID = (appProps?["CFBundleIdentifier"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                let archiveName = (plist["Name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

                if let bundleID = bundleID, normalizedBundleIDs.contains(bundleID) {
                    matches.append(
                        DiscoveredCandidate(
                            url: archive.standardizedFileURL,
                            category: .developerData,
                            confidence: .high,
                            matchReason: "Xcode Archive (bundle ID match)"
                        )
                    )
                } else if let archiveName = archiveName, normalizedNames.contains(archiveName) {
                    matches.append(
                        DiscoveredCandidate(
                            url: archive.standardizedFileURL,
                            category: .developerData,
                            confidence: .possible,
                            matchReason: "Xcode Archive (project name match)"
                        )
                    )
                }
            }
        }

        return (matches, 0)
    }

    private static func scanEditorWorkspaces(
        homeURL: URL,
        homeDirectory: String,
        normalizedTargets: [String],
        fileManager: FileManager
    ) -> (matches: [DiscoveredCandidate], inaccessibleCount: Int) {
        var matches: [DiscoveredCandidate] = []
        var inaccessibleCount = 0

        for editor in editorStorageLocations {
            let storageDir = homeURL.appendingPathComponent(editor.relativePath, isDirectory: true)
            guard fileManager.fileExists(atPath: storageDir.path) else { continue }

            let hashes: [URL]
            do {
                hashes = try fileManager.contentsOfDirectory(at: storageDir, includingPropertiesForKeys: nil, options: [])
            } catch {
                if isPermissionDenied(error) {
                    inaccessibleCount += 1
                }
                continue
            }

            for hashDir in hashes {
                guard !RemovalService.isProtectedPath(hashDir, homeDirectory: homeDirectory),
                      !SizeCalculator.isSymbolicLink(at: hashDir),
                      isDirectory(at: hashDir, fileManager: fileManager) else {
                    continue
                }

                let workspaceJSON = hashDir.appendingPathComponent("workspace.json", isDirectory: false)
                guard let data = readBoundedData(at: workspaceJSON, maxBytes: maxManifestBytes, fileManager: fileManager),
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                    continue
                }

                let rawURI = (json["folder"] as? String) ?? (json["workspace"] as? String)
                guard let uriString = rawURI,
                      let resolvedPath = resolveFileURIPath(uriString) else {
                    continue
                }

                if matchesAnyTargetOrChild(path: resolvedPath, targets: normalizedTargets) {
                    matches.append(
                        DiscoveredCandidate(
                            url: hashDir.standardizedFileURL,
                            category: .editorState,
                            confidence: .high,
                            matchReason: "\(editor.name) workspace (exact path)"
                        )
                    )
                }
            }
        }

        return (matches, inaccessibleCount)
    }

    private static func scanClaudeCodeProjects(
        homeURL: URL,
        homeDirectory: String,
        targetPaths: Set<String>,
        fileManager: FileManager
    ) -> (matches: [DiscoveredCandidate], inaccessibleCount: Int) {
        let projectsDir = homeURL.appendingPathComponent(".claude/projects", isDirectory: true)
        guard fileManager.fileExists(atPath: projectsDir.path) else {
            return ([], 0)
        }

        let entries: [URL]
        do {
            entries = try fileManager.contentsOfDirectory(at: projectsDir, includingPropertiesForKeys: nil, options: [])
        } catch {
            return ([], isPermissionDenied(error) ? 1 : 0)
        }

        var encodedVariants: Set<String> = []
        for target in targetPaths {
            let slashesOnly = target.replacingOccurrences(of: "/", with: "-")
            if slashesOnly.count >= 4 {
                encodedVariants.insert(slashesOnly)
            }
            let normalizedAll = target
                .replacingOccurrences(of: "/", with: "-")
                .replacingOccurrences(of: ".", with: "-")
                .replacingOccurrences(of: "_", with: "-")
                .replacingOccurrences(of: " ", with: "-")
            if normalizedAll.count >= 4 {
                encodedVariants.insert(normalizedAll)
            }
        }

        var matches: [DiscoveredCandidate] = []
        for entry in entries {
            guard !RemovalService.isProtectedPath(entry, homeDirectory: homeDirectory) else { continue }
            let name = entry.lastPathComponent
            let isMatch = encodedVariants.contains { variant in
                name == variant || name.hasPrefix(variant + "-")
            }
            if isMatch {
                matches.append(
                    DiscoveredCandidate(
                        url: entry.standardizedFileURL,
                        category: .agentState,
                        confidence: .high,
                        matchReason: "Claude Code project state"
                    )
                )
            }
        }

        return (matches, 0)
    }

    private static func scanDotfilesAndXDG(
        homeURL: URL,
        homeDirectory: String,
        normalizedNames: Set<String>,
        fileManager: FileManager
    ) -> (matches: [DiscoveredCandidate], inaccessibleCount: Int) {
        guard !normalizedNames.isEmpty else {
            return ([], 0)
        }

        var matches: [DiscoveredCandidate] = []
        var inaccessibleCount = 0

        let xdgDirs: [(url: URL, label: String)] = [
            (homeURL.appendingPathComponent(".config", isDirectory: true), "XDG config match"),
            (homeURL.appendingPathComponent(".cache", isDirectory: true), "XDG cache match"),
            (homeURL.appendingPathComponent(".local/share", isDirectory: true), "XDG data match")
        ]

        for xdg in xdgDirs {
            guard fileManager.fileExists(atPath: xdg.url.path) else { continue }
            let entries: [URL]
            do {
                entries = try fileManager.contentsOfDirectory(at: xdg.url, includingPropertiesForKeys: nil, options: [])
            } catch {
                if isPermissionDenied(error) { inaccessibleCount += 1 }
                continue
            }

            for entry in entries {
                guard !RemovalService.isProtectedPath(entry, homeDirectory: homeDirectory) else { continue }
                let lowered = entry.lastPathComponent.lowercased()
                if normalizedNames.contains(lowered) {
                    matches.append(
                        DiscoveredCandidate(
                            url: entry.standardizedFileURL,
                            category: .dotfiles,
                            confidence: .high,
                            matchReason: xdg.label
                        )
                    )
                }
            }
        }

        // Home-level ~/.<name> (exact = high, delimited prefix/suffix = possible)
        let homeEntries: [URL]
        do {
            homeEntries = try fileManager.contentsOfDirectory(at: homeURL, includingPropertiesForKeys: nil, options: [])
        } catch {
            if isPermissionDenied(error) { inaccessibleCount += 1 }
            return (matches, inaccessibleCount)
        }

        for entry in homeEntries {
            let name = entry.lastPathComponent
            guard name.hasPrefix("."), name.count > 2,
                  !RemovalService.isProtectedPath(entry, homeDirectory: homeDirectory) else {
                continue
            }

            let withoutDot = String(name.dropFirst()).lowercased()
            if normalizedNames.contains(withoutDot) {
                matches.append(
                    DiscoveredCandidate(
                        url: entry.standardizedFileURL,
                        category: .dotfiles,
                        confidence: .high,
                        matchReason: "Exact home dotfile match"
                    )
                )
            } else if normalizedNames.contains(where: { token in
                token.count >= 5 && (
                    withoutDot.hasPrefix(token + "-") ||
                    withoutDot.hasPrefix(token + "_") ||
                    withoutDot.hasPrefix(token + ".")
                )
            }) {
                matches.append(
                    DiscoveredCandidate(
                        url: entry.standardizedFileURL,
                        category: .dotfiles,
                        confidence: .possible,
                        matchReason: "Related dotfile"
                    )
                )
            }
        }

        return (matches, inaccessibleCount)
    }

    private static func scanPythonVirtualenvs(
        homeURL: URL,
        homeDirectory: String,
        normalizedTargets: [String],
        normalizedNames: Set<String>,
        fileManager: FileManager
    ) -> (matches: [DiscoveredCandidate], inaccessibleCount: Int) {
        let roots: [URL] = [
            homeURL.appendingPathComponent(".virtualenvs", isDirectory: true),
            homeURL.appendingPathComponent(".local/share/virtualenvs", isDirectory: true),
            homeURL.appendingPathComponent("Library/Caches/pypoetry/virtualenvs", isDirectory: true)
        ]

        var matches: [DiscoveredCandidate] = []
        var inaccessibleCount = 0

        for root in roots {
            guard fileManager.fileExists(atPath: root.path) else { continue }
            let entries: [URL]
            do {
                entries = try fileManager.contentsOfDirectory(at: root, includingPropertiesForKeys: nil, options: [])
            } catch {
                if isPermissionDenied(error) { inaccessibleCount += 1 }
                continue
            }

            for entry in entries {
                guard !RemovalService.isProtectedPath(entry, homeDirectory: homeDirectory),
                      !SizeCalculator.isSymbolicLink(at: entry),
                      isDirectory(at: entry, fileManager: fileManager) else {
                    continue
                }

                // Exact path verification via virtualenvwrapper's .project file
                let projectFile = entry.appendingPathComponent(".project", isDirectory: false)
                if let rawPath = readBoundedString(at: projectFile, maxBytes: 16 * 1024, fileManager: fileManager)?
                    .trimmingCharacters(in: .whitespacesAndNewlines),
                   !rawPath.isEmpty {
                    let canonicalProject = canonicalPath(rawPath)
                    if matchesAnyTargetOrChild(path: canonicalProject, targets: normalizedTargets) {
                        matches.append(
                            DiscoveredCandidate(
                                url: entry.standardizedFileURL,
                                category: .developerData,
                                confidence: .high,
                                matchReason: "Python virtualenv (.project match)"
                            )
                        )
                        continue
                    }
                }

                // Name match or Poetry/Pipenv hash-suffixed match (<name>-<hash>[-py3.x])
                let lowered = entry.lastPathComponent.lowercased()
                let isPoetryMatch = normalizedNames.contains { token in
                    guard token.count >= 5 else { return false }
                    if lowered == token {
                        return true
                    }
                    let prefix = token + "-"
                    guard lowered.hasPrefix(prefix) else { return false }
                    let suffix = String(lowered.dropFirst(prefix.count))
                    return looksLikeVenvHashSuffix(suffix)
                }

                if isPoetryMatch {
                    matches.append(
                        DiscoveredCandidate(
                            url: entry.standardizedFileURL,
                            category: .developerData,
                            confidence: .high,
                            matchReason: "Python virtualenv"
                        )
                    )
                }
            }
        }

        return (matches, inaccessibleCount)
    }

    // MARK: - Helpers

    public static func cleanedFileStem(for url: URL) -> String {
        var name = url.lastPathComponent
        let lowered = name.lowercased()
        if lowered.hasSuffix(".tar.gz") {
            name = String(name.dropLast(7))
        } else {
            let ext = url.pathExtension.lowercased()
            if ext == "app" || archiveExtensions.contains(ext) {
                name = url.deletingPathExtension().lastPathComponent
            } else if !ext.isEmpty {
                name = url.deletingPathExtension().lastPathComponent
            }
        }
        return name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func addEligibleName(_ raw: String, to set: inout Set<String>) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard ScannerService.isEligibleFolderNameForLeftoverScan(trimmed) else { return }
        set.insert(trimmed.lowercased())
    }

    private static func matchesAnyTargetOrChild(path: String, targets: [String]) -> Bool {
        targets.contains { target in
            path == target || path.hasPrefix(target + "/")
        }
    }

    private static func resolveFileURIPath(_ uriString: String) -> String? {
        guard let url = URL(string: uriString), url.isFileURL else {
            if uriString.hasPrefix("/") {
                return canonicalPath(uriString)
            }
            return nil
        }
        return canonicalPath(url.path)
    }

    private static func looksLikeVenvHashSuffix(_ suffix: String) -> Bool {
        // Matches Poetry (`AbCd1234-py3.11`) and Pipenv (`aBcDeFgH`) suffixes without catching unrelated words.
        if suffix.contains("-py3") || suffix.contains("-py2") {
            return true
        }
        if suffix.count == 8 && suffix.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_") }) {
            let hasDigit = suffix.contains(where: { $0.isNumber })
            return hasDigit
        }
        return false
    }

    private static func extractGitOriginRepoName(from configText: String) -> String? {
        guard let regex = try? NSRegularExpression(
            pattern: #"\[remote\s+"origin"\][^\[]*?url\s*=\s*(\S+)"#,
            options: [.dotMatchesLineSeparators]
        ) else {
            return nil
        }
        let range = NSRange(configText.startIndex..., in: configText)
        guard let match = regex.firstMatch(in: configText, options: [], range: range),
              match.numberOfRanges > 1,
              let urlRange = Range(match.range(at: 1), in: configText) else {
            return nil
        }

        var remote = String(configText[urlRange]).trimmingCharacters(in: .whitespacesAndNewlines)
        if remote.hasSuffix(".git") {
            remote.removeLast(4)
        }
        while remote.hasSuffix("/") {
            remote.removeLast()
        }
        if let lastSlash = remote.lastIndex(of: "/") {
            return String(remote[remote.index(after: lastSlash)...])
        }
        if let lastColon = remote.lastIndex(of: ":") {
            return String(remote[remote.index(after: lastColon)...])
        }
        return nil
    }

    private static func firstRegexGroup(pattern: String, in text: String) -> String? {
        allRegexGroups(pattern: pattern, in: text).first
    }

    private static func allRegexGroups(pattern: String, in text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else {
            return []
        }
        let range = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, options: [], range: range).compactMap { match in
            guard match.numberOfRanges > 1,
                  let captureRange = Range(match.range(at: 1), in: text) else {
                return nil
            }
            return String(text[captureRange])
        }
    }

    private static func readBoundedData(at url: URL, maxBytes: Int64, fileManager: FileManager) -> Data? {
        guard let attrs = try? fileManager.attributesOfItem(atPath: url.path),
              let type = attrs[.type] as? FileAttributeType,
              type == .typeRegular,
              let size = (attrs[.size] as? NSNumber)?.int64Value,
              size > 0, size <= maxBytes else {
            return nil
        }
        return try? Data(contentsOf: url)
    }

    private static func readBoundedString(at url: URL, maxBytes: Int64, fileManager: FileManager) -> String? {
        guard let data = readBoundedData(at: url, maxBytes: maxBytes, fileManager: fileManager) else {
            return nil
        }
        return String(data: data, encoding: .utf8)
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
