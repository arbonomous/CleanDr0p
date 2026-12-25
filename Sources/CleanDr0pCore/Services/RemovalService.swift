import Darwin
import Foundation

public enum RemovalService {
    private static let protectedPrefixes: [String] = [
        "/System",
        "/usr",
        "/bin",
        "/sbin",
        "/Library/Apple",
        "/private/etc",
        "/dev",
        "/cores"
    ]

    private static let protectedSystemExactRoots: Set<String> = [
        "/",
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
        "/private",
        "/private/var",
        "/private/var/folders",
        "/private/tmp"
    ]

    private static let protectedHomeRelativePrefixes: [String] = [
        ".ssh",
        ".gnupg",
        ".aws",
        ".kube",
        "Library/Keychains",
        "Library/Mail",
        "Library/Messages",
        "Library/Safari"
    ]

    private static let protectedHomeRelativeRoots: [String] = [
        "Library",
        "Library/Application Support",
        "Library/Caches",
        "Library/Preferences",
        "Library/Preferences/ByHost",
        "Library/Saved Application State",
        "Library/Logs",
        "Library/Containers",
        "Library/Group Containers",
        "Library/HTTPStorages",
        "Library/WebKit",
        "Library/Cookies",
        "Library/LaunchAgents",
        "Library/Application Scripts",
        "Library/Developer",
        "Library/Developer/Xcode",
        "Library/Developer/Xcode/DerivedData",
        "Library/Developer/Xcode/Archives",
        "Desktop",
        "Documents",
        "Downloads",
        "Pictures",
        "Movies",
        "Music",
        "Public",
        ".Trash",
        ".zshrc",
        ".zprofile",
        ".zshenv",
        ".bashrc",
        ".bash_profile",
        ".profile",
        ".gitconfig",
        ".netrc",
        ".npmrc",
        ".CFUserTextEncoding",
        ".DS_Store",
        ".config",
        ".cache",
        ".local",
        ".local/share",
        ".local/bin",
        ".claude",
        ".claude/projects",
        ".virtualenvs"
    ]

    // MARK: - Protected Path Guardrails

    public static func protectedReason(
        for url: URL,
        homeDirectory: String = NSHomeDirectory(),
        allowSelfBundle: Bool = false
    ) -> String? {
        let normalized = canonicalizeForProtectionCheck(url.path)
        let normalizedHome = canonicalizeForProtectionCheck(homeDirectory)

        if normalized == "/" {
            return "Root filesystem cannot be removed."
        }

        for prefix in protectedPrefixes {
            if normalized == prefix || normalized.hasPrefix(prefix + "/") {
                return "Protected macOS system path (\(prefix))."
            }
        }

        if protectedSystemExactRoots.contains(normalized) {
            return "Protected system directory root."
        }

        if normalized == normalizedHome {
            return "Your home directory cannot be removed."
        }

        for relative in protectedHomeRelativePrefixes {
            let prefixPath = normalizedHome == "/" ? "/\(relative)" : "\(normalizedHome)/\(relative)"
            if normalized == prefixPath || normalized.hasPrefix(prefixPath + "/") {
                return "Protected personal or security directory (~/\(relative))."
            }
        }

        for relative in protectedHomeRelativeRoots {
            let rootPath = normalizedHome == "/" ? "/\(relative)" : "\(normalizedHome)/\(relative)"
            if normalized == rootPath {
                return "Protected user directory root (~/\(relative))."
            }
        }

        // Catch Apple system apps accessed via Cryptex/firmlink aliases (e.g. /Applications/Safari.app)
        // without blindly following arbitrary user symlinks.
        if !SizeCalculator.isSymbolicLink(at: url) {
            let resolved = canonicalizeForProtectionCheck(url.resolvingSymlinksInPath().path)
            if resolved == "/System" || resolved.hasPrefix("/System/") {
                return "Apple system application or resource."
            }
        }

        // Prevent CleanDr0p from uninstalling itself (exempted only during in-app self-update).
        if !allowSelfBundle,
           Bundle.main.bundleIdentifier == "com.cleandr0p.app",
           Bundle.main.bundleURL.pathExtension.lowercased() == "app" {
            let selfPath = canonicalizeForProtectionCheck(Bundle.main.bundleURL.path)
            if normalized == selfPath || normalized.hasPrefix(selfPath + "/") {
                return "CleanDr0p cannot remove itself while running."
            }
        }

        return nil
    }

    public static func isProtectedPath(
        _ url: URL,
        homeDirectory: String = NSHomeDirectory(),
        allowSelfBundle: Bool = false
    ) -> Bool {
        protectedReason(for: url, homeDirectory: homeDirectory, allowSelfBundle: allowSelfBundle) != nil
    }

    // MARK: - Standard Removal

    public static func remove(
        items: [LeftoverItem],
        targetName: String,
        mode: RemovalMode
    ) async -> RemovalSummary {
        let deduped = pruneDescendants(items)

        return await Task.detached(priority: .userInitiated) {
            let fileManager = FileManager.default
            var removed: [LeftoverItem] = []
            var permissionBlocked: [LeftoverItem] = []
            var failures: [RemovalFailure] = []
            var freedBytes: Int64 = 0

            for item in deduped {
                if let reason = protectedReason(for: item.url) {
                    failures.append(
                        RemovalFailure(
                            item: item,
                            reason: reason,
                            isPermissionError: false
                        )
                    )
                    continue
                }

                guard itemExists(at: item.url, fileManager: fileManager) else {
                    continue
                }

                do {
                    switch mode {
                    case .moveToTrash:
                        var resultingURL: NSURL?
                        try fileManager.trashItem(at: item.url, resultingItemURL: &resultingURL)
                    case .deletePermanently:
                        try fileManager.removeItem(at: item.url)
                    }
                    removed.append(item)
                    freedBytes += item.sizeBytes
                } catch {
                    let isPermission = isPermissionError(error)
                    if isPermission {
                        permissionBlocked.append(item)
                    } else {
                        failures.append(
                            RemovalFailure(
                                item: item,
                                reason: error.localizedDescription,
                                isPermissionError: false
                            )
                        )
                    }
                }
            }

            return RemovalSummary(
                targetName: targetName,
                mode: mode,
                removedItems: removed,
                freedBytes: freedBytes,
                permissionBlockedItems: permissionBlocked,
                failedItems: failures,
                usedAdminPrivileges: false
            )
        }.value
    }

    // MARK: - Privileged Removal Fallback

    public static func posixSingleQuoted(_ path: String) -> String {
        "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    public static func appleScriptEscaped(_ script: String) -> String {
        script
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }

    public static func buildPrivilegedRemovalShellCommand(
        for urls: [URL],
        mode: RemovalMode,
        trashDirectory: String,
        uid: uid_t,
        gid: gid_t,
        homeDirectory: String = NSHomeDirectory()
    ) throws -> String {
        guard !containsControlCharacters(trashDirectory) else {
            throw ScanError.protectedPath(path: trashDirectory, reason: "Invalid control characters in Trash path.")
        }

        var commands: [String] = []
        let stamp = Int(Date().timeIntervalSince1970)

        if mode == .moveToTrash && !urls.isEmpty {
            commands.append("mkdir -p -- \(posixSingleQuoted(trashDirectory))")
        }

        for (index, url) in urls.enumerated() {
            let path = url.standardizedFileURL.path
            guard !containsControlCharacters(path) else {
                throw ScanError.protectedPath(path: path, reason: "Invalid control characters in path.")
            }
            if let reason = protectedReason(for: url, homeDirectory: homeDirectory) {
                throw ScanError.protectedPath(path: path, reason: reason)
            }

            let quotedSource = posixSingleQuoted(path)

            if path.hasPrefix("/Library/LaunchDaemons/") && path.hasSuffix(".plist") {
                commands.append("launchctl bootout system \(quotedSource) 2>/dev/null || true")
            }

            switch mode {
            case .deletePermanently:
                commands.append("rm -rf -- \(quotedSource)")
            case .moveToTrash:
                let baseName = url.lastPathComponent.isEmpty ? "item-\(index)" : url.lastPathComponent
                let primaryDest = (trashDirectory as NSString).appendingPathComponent(baseName)
                let fallbackName = "\(baseName) \(stamp)-\(index)"
                let fallbackDest = (trashDirectory as NSString).appendingPathComponent(fallbackName)

                let quotedPrimary = posixSingleQuoted(primaryDest)
                let quotedFallback = posixSingleQuoted(fallbackDest)

                commands.append(
                    "DEST=\(quotedPrimary); if [ -e \"$DEST\" ] || [ -L \"$DEST\" ]; then DEST=\(quotedFallback); fi; mv -f -- \(quotedSource) \"$DEST\" && chown -h \(uid):\(gid) \"$DEST\""
                )
            }
        }

        return commands.joined(separator: "; ")
    }

    public static func removeWithAdminPrivileges(
        items: [LeftoverItem],
        mode: RemovalMode
    ) async -> (removed: [LeftoverItem], remainingFailures: [RemovalFailure], userCancelled: Bool) {
        let deduped = pruneDescendants(items)
        var allowedItems: [LeftoverItem] = []
        var immediateFailures: [RemovalFailure] = []

        for item in deduped {
            if let reason = protectedReason(for: item.url) {
                immediateFailures.append(
                    RemovalFailure(item: item, reason: reason, isPermissionError: false)
                )
            } else {
                allowedItems.append(item)
            }
        }

        guard !allowedItems.isEmpty else {
            return ([], immediateFailures, false)
        }

        let trashDir = (NSHomeDirectory() as NSString).appendingPathComponent(".Trash")
        let shellCommand: String
        do {
            shellCommand = try buildPrivilegedRemovalShellCommand(
                for: allowedItems.map { $0.url },
                mode: mode,
                trashDirectory: trashDir,
                uid: getuid(),
                gid: getgid()
            )
        } catch {
            let failures = immediateFailures + allowedItems.map {
                RemovalFailure(item: $0, reason: error.localizedDescription, isPermissionError: false)
            }
            return ([], failures, false)
        }

        let scriptSource = "do shell script \"\(appleScriptEscaped(shellCommand))\" with administrator privileges"

        let executionError: (number: Int?, message: String)? = await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                guard let appleScript = NSAppleScript(source: scriptSource) else {
                    continuation.resume(returning: (nil, "Could not initialize administrator authorization script."))
                    return
                }
                var errorInfo: NSDictionary?
                _ = appleScript.executeAndReturnError(&errorInfo)
                if let errorInfo = errorInfo {
                    let errorNumber = errorInfo[NSAppleScript.errorNumber] as? Int
                    let message = (errorInfo[NSAppleScript.errorMessage] as? String) ?? "Administrator removal failed."
                    continuation.resume(returning: (errorNumber, message))
                } else {
                    continuation.resume(returning: nil)
                }
            }
        }

        if executionError?.number == -128 {
            return ([], immediateFailures, true)
        }

        let fileManager = FileManager.default
        var removed: [LeftoverItem] = []
        var remainingFailures = immediateFailures

        for item in allowedItems {
            if !itemExists(at: item.url, fileManager: fileManager) {
                removed.append(item)
            } else {
                let reason = executionError?.message ?? "Item still exists after administrator removal attempt."
                remainingFailures.append(
                    RemovalFailure(item: item, reason: reason, isPermissionError: true)
                )
            }
        }

        return (removed, remainingFailures, false)
    }

    // MARK: - Private Helpers

    private static func canonicalizeForProtectionCheck(_ path: String) -> String {
        var result = URL(fileURLWithPath: path).standardizedFileURL.path
        while result.count > 1 && result.hasSuffix("/") {
            result.removeLast()
        }

        if result == "/var" {
            return "/private/var"
        }
        if result.hasPrefix("/var/") {
            return "/private" + result
        }
        if result == "/etc" {
            return "/private/etc"
        }
        if result.hasPrefix("/etc/") {
            return "/private" + result
        }
        if result == "/tmp" {
            return "/private/tmp"
        }
        if result.hasPrefix("/tmp/") {
            return "/private" + result
        }

        return result
    }

    private static func containsControlCharacters(_ text: String) -> Bool {
        text.contains("\0") || text.contains("\n") || text.contains("\r")
    }

    private static func itemExists(at url: URL, fileManager: FileManager) -> Bool {
        (try? fileManager.attributesOfItem(atPath: url.path)) != nil
    }

    private static func pruneDescendants(_ items: [LeftoverItem]) -> [LeftoverItem] {
        var seen: Set<String> = []
        var unique: [LeftoverItem] = []

        for item in items {
            let key = canonicalizeForProtectionCheck(item.url.path)
            if !seen.contains(key) {
                seen.insert(key)
                unique.append(item)
            }
        }

        let sorted = unique.sorted {
            canonicalizeForProtectionCheck($0.url.path).count < canonicalizeForProtectionCheck($1.url.path).count
        }

        var kept: [LeftoverItem] = []
        var prefixes: [String] = []

        for item in sorted {
            let normalized = canonicalizeForProtectionCheck(item.url.path)
            if prefixes.contains(where: { normalized.hasPrefix($0) }) {
                continue
            }
            kept.append(item)
            prefixes.append(normalized.hasSuffix("/") ? normalized : normalized + "/")
        }

        return kept
    }

    private static func isPermissionError(_ error: Error) -> Bool {
        let nsError = error as NSError
        if nsError.domain == NSCocoaErrorDomain &&
            (nsError.code == CocoaError.fileWriteNoPermission.rawValue ||
             nsError.code == CocoaError.fileReadNoPermission.rawValue) {
            return true
        }
        if nsError.domain == NSPOSIXErrorDomain &&
            (nsError.code == Int(EACCES) || nsError.code == Int(EPERM) || nsError.code == Int(EROFS)) {
            return true
        }
        if let underlying = nsError.userInfo[NSUnderlyingErrorKey] as? Error {
            return isPermissionError(underlying)
        }
        return false
    }
}
