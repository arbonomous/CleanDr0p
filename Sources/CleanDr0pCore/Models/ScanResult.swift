import Foundation

public enum DropTargetKind: String, Sendable, Equatable, Hashable {
    case application
    case folder
    case file
}

public enum MatchConfidence: String, Sendable, Equatable, Hashable {
    case high
    case possible
}

public enum TemporalWindow: Int, CaseIterable, Identifiable, Sendable, Hashable {
    case fifteenMinutes = 900
    case oneHour = 3600
    case twentyFourHours = 86400

    public var id: Int { rawValue }

    public var seconds: TimeInterval { TimeInterval(rawValue) }

    public var label: String {
        switch self {
        case .fifteenMinutes: return "±15m"
        case .oneHour: return "±1h"
        case .twentyFourHours: return "±24h"
        }
    }
}

public enum ScanPhase: String, Sendable, Equatable {
    case inspectingTargets = "Inspecting target & project manifests…"
    case scanningDevTools = "Checking Xcode, editor & agent workspaces…"
    case scanningLibrary = "Scanning Library locations & dotfiles…"
    case runningSpotlightAndTemporal = "Running Spotlight & creation-time correlation…"
    case calculatingSizes = "Calculating disk sizes…"
}

public enum LeftoverCategory: String, CaseIterable, Identifiable, Sendable, Hashable {
    case app = "App"
    case folder = "Folder"
    case file = "File"
    case applicationSupport = "Application Support"
    case caches = "Caches"
    case preferences = "Preferences"
    case containers = "Containers"
    case groupContainers = "Group Containers"
    case savedState = "Saved State"
    case webKit = "WebKit & HTTP"
    case cookies = "Cookies"
    case logs = "Logs"
    case launchAgents = "LaunchAgents"
    case launchDaemons = "LaunchDaemons"
    case helperTools = "Helper Tools"
    case scripts = "Scripts"
    case systemCaches = "System Caches"
    case developerData = "Developer Data"
    case editorState = "Editor Workspaces"
    case agentState = "AI & CLI State"
    case dotfiles = "Dotfiles & Config"
    case symlinks = "Symlinks"
    case relatedFiles = "Related Files"
    case timeCorrelated = "Created Nearby"

    public var id: String { rawValue }

    public var displayOrder: Int {
        switch self {
        case .app: return 0
        case .folder: return 1
        case .file: return 2
        case .applicationSupport: return 3
        case .caches: return 4
        case .preferences: return 5
        case .containers: return 6
        case .groupContainers: return 7
        case .savedState: return 8
        case .webKit: return 9
        case .cookies: return 10
        case .logs: return 11
        case .launchAgents: return 12
        case .launchDaemons: return 13
        case .helperTools: return 14
        case .scripts: return 15
        case .systemCaches: return 16
        case .developerData: return 17
        case .editorState: return 18
        case .agentState: return 19
        case .dotfiles: return 20
        case .symlinks: return 21
        case .relatedFiles: return 22
        case .timeCorrelated: return 23
        }
    }

    public var symbolName: String {
        switch self {
        case .app: return "app.fill"
        case .folder: return "folder.fill"
        case .file: return "doc.fill"
        case .applicationSupport: return "shippingbox.fill"
        case .caches: return "internaldrive.fill"
        case .preferences: return "slider.horizontal.3"
        case .containers: return "cube.fill"
        case .groupContainers: return "square.stack.3d.up.fill"
        case .savedState: return "clock.arrow.circlepath"
        case .webKit: return "globe"
        case .cookies: return "network"
        case .logs: return "doc.text.fill"
        case .launchAgents: return "bolt.fill"
        case .launchDaemons: return "gearshape.2.fill"
        case .helperTools: return "wrench.and.screwdriver.fill"
        case .scripts: return "terminal.fill"
        case .systemCaches: return "tray.full.fill"
        case .developerData: return "hammer.fill"
        case .editorState: return "chevron.left.forwardslash.chevron.right"
        case .agentState: return "cpu.fill"
        case .dotfiles: return "gearshape.fill"
        case .symlinks: return "arrow.triangle.branch"
        case .relatedFiles: return "link"
        case .timeCorrelated: return "clock.fill"
        }
    }
}

public struct LeftoverItem: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let url: URL
    public let category: LeftoverCategory
    public let sizeBytes: Int64
    public var isSelected: Bool
    public let isPrimaryTarget: Bool
    public let requiresAdminLikely: Bool
    public let matchReason: String
    public let confidence: MatchConfidence
    public let creationDeltaSeconds: TimeInterval?
    public let isTemporalOnly: Bool

    public init(
        id: UUID = UUID(),
        url: URL,
        category: LeftoverCategory,
        sizeBytes: Int64,
        isSelected: Bool = true,
        isPrimaryTarget: Bool = false,
        requiresAdminLikely: Bool = false,
        matchReason: String,
        confidence: MatchConfidence = .high,
        creationDeltaSeconds: TimeInterval? = nil,
        isTemporalOnly: Bool = false
    ) {
        self.id = id
        self.url = url
        self.category = category
        self.sizeBytes = sizeBytes
        self.isSelected = isSelected
        self.isPrimaryTarget = isPrimaryTarget
        self.requiresAdminLikely = requiresAdminLikely
        self.matchReason = matchReason
        self.confidence = confidence
        self.creationDeltaSeconds = creationDeltaSeconds
        self.isTemporalOnly = isTemporalOnly
    }

    public var displayName: String {
        url.lastPathComponent
    }

    public var displayPath: String {
        let home = NSHomeDirectory()
        let path = url.path
        if path == home {
            return "~"
        }
        let homePrefix = home.hasSuffix("/") ? home : home + "/"
        if path.hasPrefix(homePrefix) {
            return "~/" + String(path.dropFirst(homePrefix.count))
        }
        return path
    }

    public var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: sizeBytes, countStyle: .file)
    }

    public var formattedCreationDelta: String? {
        guard let delta = creationDeltaSeconds else { return nil }
        let absDelta = abs(delta)
        let sign = delta >= 0 ? "+" : "-"

        if absDelta < 5 {
            return "Created same sec"
        }
        if absDelta < 60 {
            return "Created \(sign)\(Int(absDelta.rounded()))s"
        }
        if absDelta < 3600 {
            let minutes = max(1, Int((absDelta / 60.0).rounded()))
            return "Created \(sign)\(minutes)m"
        }
        let totalMinutes = Int((absDelta / 60.0).rounded())
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if minutes == 0 {
            return "Created \(sign)\(hours)h"
        }
        return "Created \(sign)\(hours)h \(minutes)m"
    }
}

public struct RunningAppInfo: Identifiable, Equatable, Sendable {
    public let id: pid_t
    public let localizedName: String
    public let bundleIdentifier: String?
    public let bundleURL: URL?

    public init(
        id: pid_t,
        localizedName: String,
        bundleIdentifier: String?,
        bundleURL: URL?
    ) {
        self.id = id
        self.localizedName = localizedName
        self.bundleIdentifier = bundleIdentifier
        self.bundleURL = bundleURL
    }
}

public struct AppMetadata: Equatable, Sendable {
    public let bundleIdentifier: String?
    public let bundleName: String?
    public let displayName: String?
    public let executableName: String?
    public let shortVersion: String?
    public let vendorToken: String?

    public init(
        bundleIdentifier: String? = nil,
        bundleName: String? = nil,
        displayName: String? = nil,
        executableName: String? = nil,
        shortVersion: String? = nil,
        vendorToken: String? = nil
    ) {
        self.bundleIdentifier = bundleIdentifier
        self.bundleName = bundleName
        self.displayName = displayName
        self.executableName = executableName
        self.shortVersion = shortVersion
        self.vendorToken = vendorToken
    }
}

public struct ScanResult: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let targetURL: URL
    public let targetURLs: [URL]
    public let targetKind: DropTargetKind
    public let displayName: String
    public let metadata: AppMetadata?
    public var items: [LeftoverItem]
    public var runningApps: [RunningAppInfo]
    public let inaccessibleDirectoryCount: Int
    public let scanDuration: TimeInterval
    public var temporalWindow: TemporalWindow
    public let projectEcosystems: [String]
    public let targetCreationDate: Date?

    public init(
        id: UUID = UUID(),
        targetURL: URL,
        targetURLs: [URL]? = nil,
        targetKind: DropTargetKind,
        displayName: String,
        metadata: AppMetadata? = nil,
        items: [LeftoverItem],
        runningApps: [RunningAppInfo] = [],
        inaccessibleDirectoryCount: Int = 0,
        scanDuration: TimeInterval = 0,
        temporalWindow: TemporalWindow = .fifteenMinutes,
        projectEcosystems: [String] = [],
        targetCreationDate: Date? = nil
    ) {
        self.id = id
        self.targetURL = targetURL
        if let provided = targetURLs, !provided.isEmpty {
            self.targetURLs = provided
        } else {
            self.targetURLs = [targetURL]
        }
        self.targetKind = targetKind
        self.displayName = displayName
        self.metadata = metadata
        self.items = items
        self.runningApps = runningApps
        self.inaccessibleDirectoryCount = inaccessibleDirectoryCount
        self.scanDuration = scanDuration
        self.temporalWindow = temporalWindow
        self.projectEcosystems = projectEcosystems
        self.targetCreationDate = targetCreationDate
    }

    public var isMultiTarget: Bool {
        targetURLs.count > 1
    }

    public var highConfidenceItems: [LeftoverItem] {
        items.filter { $0.confidence == .high }
    }

    public var visiblePossibleItems: [LeftoverItem] {
        possibleItems(for: temporalWindow)
    }

    public func possibleItems(for window: TemporalWindow) -> [LeftoverItem] {
        items
            .filter { item in
                guard item.confidence == .possible else { return false }
                if !item.isTemporalOnly {
                    return true
                }
                guard let delta = item.creationDeltaSeconds else { return false }
                return abs(delta) <= window.seconds
            }
            .sorted { lhs, rhs in
                if lhs.isTemporalOnly != rhs.isTemporalOnly {
                    return !lhs.isTemporalOnly
                }
                if lhs.isTemporalOnly && rhs.isTemporalOnly {
                    let ld = abs(lhs.creationDeltaSeconds ?? .infinity)
                    let rd = abs(rhs.creationDeltaSeconds ?? .infinity)
                    if ld != rd {
                        return ld < rd
                    }
                }
                if lhs.sizeBytes != rhs.sizeBytes {
                    return lhs.sizeBytes > rhs.sizeBytes
                }
                return lhs.displayPath.localizedCaseInsensitiveCompare(rhs.displayPath) == .orderedAscending
            }
    }

    public var totalPossibleItemsCount: Int {
        items.filter { $0.confidence == .possible }.count
    }

    public func possibleItemCount(for window: TemporalWindow) -> Int {
        possibleItems(for: window).count
    }

    public var hasTemporalPossibleItems: Bool {
        items.contains { $0.confidence == .possible && $0.isTemporalOnly }
    }

    public var visibleItems: [LeftoverItem] {
        highConfidenceItems + visiblePossibleItems
    }

    public var totalSizeBytes: Int64 {
        visibleItems.reduce(0) { $0 + $1.sizeBytes }
    }

    public var selectedItems: [LeftoverItem] {
        visibleItems.filter { $0.isSelected }
    }

    public var selectedSizeBytes: Int64 {
        visibleItems.reduce(0) { $1.isSelected ? $0 + $1.sizeBytes : $0 }
    }

    public var formattedTotalSize: String {
        ByteCountFormatter.string(fromByteCount: totalSizeBytes, countStyle: .file)
    }

    public var formattedSelectedSize: String {
        ByteCountFormatter.string(fromByteCount: selectedSizeBytes, countStyle: .file)
    }

    public var isRunning: Bool {
        !runningApps.isEmpty
    }

    public var allSelected: Bool {
        let high = highConfidenceItems
        return !high.isEmpty && high.allSatisfy { $0.isSelected }
    }

    public var noneHighConfidenceSelected: Bool {
        highConfidenceItems.allSatisfy { !$0.isSelected }
    }

    public var noneSelected: Bool {
        selectedItems.isEmpty
    }

    public var allVisiblePossibleSelected: Bool {
        let possible = visiblePossibleItems
        return !possible.isEmpty && possible.allSatisfy { $0.isSelected }
    }

    public var noneVisiblePossibleSelected: Bool {
        visiblePossibleItems.allSatisfy { !$0.isSelected }
    }

    public var groupedHighConfidenceItems: [(category: LeftoverCategory, items: [LeftoverItem])] {
        let grouped = Dictionary(grouping: highConfidenceItems, by: { $0.category })
        return grouped
            .map { category, groupItems in
                let sortedItems = groupItems.sorted { lhs, rhs in
                    if lhs.isPrimaryTarget != rhs.isPrimaryTarget {
                        return lhs.isPrimaryTarget
                    }
                    if lhs.sizeBytes != rhs.sizeBytes {
                        return lhs.sizeBytes > rhs.sizeBytes
                    }
                    return lhs.displayPath.localizedCaseInsensitiveCompare(rhs.displayPath) == .orderedAscending
                }
                return (category: category, items: sortedItems)
            }
            .sorted { $0.category.displayOrder < $1.category.displayOrder }
    }

    public var groupedItems: [(category: LeftoverCategory, items: [LeftoverItem])] {
        groupedHighConfidenceItems
    }
}

public enum RemovalMode: String, Sendable, Equatable {
    case moveToTrash
    case deletePermanently

    public var displayTitle: String {
        switch self {
        case .moveToTrash: return "Moved to Trash"
        case .deletePermanently: return "Permanently Deleted"
        }
    }
}

public struct RemovalFailure: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let item: LeftoverItem
    public let reason: String
    public let isPermissionError: Bool

    public init(
        id: UUID = UUID(),
        item: LeftoverItem,
        reason: String,
        isPermissionError: Bool
    ) {
        self.id = id
        self.item = item
        self.reason = reason
        self.isPermissionError = isPermissionError
    }
}

public struct RemovalSummary: Equatable, Sendable {
    public let targetName: String
    public let mode: RemovalMode
    public let removedItems: [LeftoverItem]
    public let freedBytes: Int64
    public let permissionBlockedItems: [LeftoverItem]
    public let failedItems: [RemovalFailure]
    public let usedAdminPrivileges: Bool

    public init(
        targetName: String,
        mode: RemovalMode,
        removedItems: [LeftoverItem],
        freedBytes: Int64,
        permissionBlockedItems: [LeftoverItem] = [],
        failedItems: [RemovalFailure] = [],
        usedAdminPrivileges: Bool = false
    ) {
        self.targetName = targetName
        self.mode = mode
        self.removedItems = removedItems
        self.freedBytes = freedBytes
        self.permissionBlockedItems = permissionBlockedItems
        self.failedItems = failedItems
        self.usedAdminPrivileges = usedAdminPrivileges
    }

    public var removedCount: Int {
        removedItems.count
    }

    public var formattedFreedSize: String {
        ByteCountFormatter.string(fromByteCount: freedBytes, countStyle: .file)
    }

    public var hasFailures: Bool {
        !permissionBlockedItems.isEmpty || !failedItems.isEmpty
    }
}

public enum ScanError: LocalizedError, Equatable, Sendable {
    case itemNotFound(String)
    case protectedPath(path: String, reason: String)
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .itemNotFound(let path):
            return "The item could not be found at \(path)."
        case .protectedPath(let path, let reason):
            return "Cannot scan or remove \"\(path)\": \(reason)"
        case .cancelled:
            return "The scan was cancelled."
        }
    }
}
