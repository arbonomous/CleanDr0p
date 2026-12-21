import Foundation

public enum DropTargetKind: String, Sendable, Equatable, Hashable {
    case application
    case folder
    case file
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

    public init(
        id: UUID = UUID(),
        url: URL,
        category: LeftoverCategory,
        sizeBytes: Int64,
        isSelected: Bool = true,
        isPrimaryTarget: Bool = false,
        requiresAdminLikely: Bool = false,
        matchReason: String
    ) {
        self.id = id
        self.url = url
        self.category = category
        self.sizeBytes = sizeBytes
        self.isSelected = isSelected
        self.isPrimaryTarget = isPrimaryTarget
        self.requiresAdminLikely = requiresAdminLikely
        self.matchReason = matchReason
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
    public let targetKind: DropTargetKind
    public let displayName: String
    public let metadata: AppMetadata?
    public var items: [LeftoverItem]
    public var runningApps: [RunningAppInfo]
    public let inaccessibleDirectoryCount: Int
    public let scanDuration: TimeInterval

    public init(
        id: UUID = UUID(),
        targetURL: URL,
        targetKind: DropTargetKind,
        displayName: String,
        metadata: AppMetadata? = nil,
        items: [LeftoverItem],
        runningApps: [RunningAppInfo] = [],
        inaccessibleDirectoryCount: Int = 0,
        scanDuration: TimeInterval = 0
    ) {
        self.id = id
        self.targetURL = targetURL
        self.targetKind = targetKind
        self.displayName = displayName
        self.metadata = metadata
        self.items = items
        self.runningApps = runningApps
        self.inaccessibleDirectoryCount = inaccessibleDirectoryCount
        self.scanDuration = scanDuration
    }

    public var totalSizeBytes: Int64 {
        items.reduce(0) { $0 + $1.sizeBytes }
    }

    public var selectedItems: [LeftoverItem] {
        items.filter { $0.isSelected }
    }

    public var selectedSizeBytes: Int64 {
        items.reduce(0) { $1.isSelected ? $0 + $1.sizeBytes : $0 }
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
        !items.isEmpty && items.allSatisfy { $0.isSelected }
    }

    public var noneSelected: Bool {
        items.allSatisfy { !$0.isSelected }
    }

    public var groupedItems: [(category: LeftoverCategory, items: [LeftoverItem])] {
        let grouped = Dictionary(grouping: items, by: { $0.category })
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
