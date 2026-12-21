import Foundation

public enum SizeCalculator {
    /// Returns true if the item itself at `url` is a symbolic link (uses lstat semantics).
    public static func isSymbolicLink(at url: URL) -> Bool {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let fileType = attributes[.type] as? FileAttributeType else {
            return false
        }
        return fileType == .typeSymbolicLink
    }

    /// Synchronously calculates the allocated disk size of `url` without following symlinks.
    public static func calculateSizeSync(of url: URL) -> Int64 {
        let fileManager = FileManager.default
        let path = url.path

        guard let attributes = try? fileManager.attributesOfItem(atPath: path),
              let fileType = attributes[.type] as? FileAttributeType else {
            return 0
        }

        // Never follow symbolic links outside the target during size calculation.
        if fileType == .typeSymbolicLink {
            return (attributes[.size] as? NSNumber)?.int64Value ?? 0
        }

        if fileType == .typeRegular {
            return regularFileSize(at: url, fallbackAttributes: attributes)
        }

        guard fileType == .typeDirectory else {
            return (attributes[.size] as? NSNumber)?.int64Value ?? 0
        }

        let keys: [URLResourceKey] = [
            .isRegularFileKey,
            .isSymbolicLinkKey,
            .totalFileAllocatedSizeKey,
            .fileAllocatedSizeKey,
            .fileSizeKey
        ]
        let keySet = Set(keys)

        guard let enumerator = fileManager.enumerator(
            at: url,
            includingPropertiesForKeys: keys,
            options: [],
            errorHandler: { _, _ in true }
        ) else {
            return 0
        }

        var totalBytes: Int64 = 0
        var counter = 0

        for case let childURL as URL in enumerator {
            counter += 1
            if counter & 255 == 0, Task.isCancelled {
                break
            }

            // Double-check symlink status without following it.
            guard let values = try? childURL.resourceValues(forKeys: keySet) else {
                continue
            }

            if values.isSymbolicLink == true {
                enumerator.skipDescendants()
                if let linkAttrs = try? fileManager.attributesOfItem(atPath: childURL.path) {
                    totalBytes += (linkAttrs[.size] as? NSNumber)?.int64Value ?? 0
                }
                continue
            }

            if values.isRegularFile == true {
                if let allocated = values.totalFileAllocatedSize {
                    totalBytes += Int64(allocated)
                } else if let fileAllocated = values.fileAllocatedSize {
                    totalBytes += Int64(fileAllocated)
                } else if let fileSize = values.fileSize {
                    totalBytes += Int64(fileSize)
                }
            }
        }

        return totalBytes
    }

    /// Asynchronously calculates the allocated disk size of `url` on a background thread.
    public static func calculateSize(of url: URL) async -> Int64 {
        await Task.detached(priority: .userInitiated) {
            calculateSizeSync(of: url)
        }.value
    }

    private static func regularFileSize(at url: URL, fallbackAttributes: [FileAttributeKey: Any]) -> Int64 {
        let keys: Set<URLResourceKey> = [
            .totalFileAllocatedSizeKey,
            .fileAllocatedSizeKey,
            .fileSizeKey
        ]
        if let values = try? url.resourceValues(forKeys: keys) {
            if let allocated = values.totalFileAllocatedSize {
                return Int64(allocated)
            }
            if let fileAllocated = values.fileAllocatedSize {
                return Int64(fileAllocated)
            }
            if let fileSize = values.fileSize {
                return Int64(fileSize)
            }
        }
        return (fallbackAttributes[.size] as? NSNumber)?.int64Value ?? 0
    }
}
