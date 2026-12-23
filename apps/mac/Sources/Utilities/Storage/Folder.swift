import Foundation

/// The checks every folder passes before it's cleared, and clearing it.
enum Folder {
    /// A folder written to this recently is being used, by something that isn't an app or can't be asked.
    private static let recent: TimeInterval = 600

    /// Links are left alone, along the way too: they can lead to another disk or someone's real files.
    static func isPlain(_ folder: URL, in home: URL) -> Bool {
        guard folder.path.hasPrefix(home.path + "/") else { return false }
        var url = folder
        while url.path.count > home.path.count {
            let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard values?.isDirectory == true, values?.isSymbolicLink == false else { return false }
            url.deleteLastPathComponent()
        }
        return true
    }

    /// The space clearing a folder frees, or nil when it's in use, can't be fully read, or `isKept` finds something in it
    /// worth keeping.
    static func idleSize(of folder: URL, isKept: (URL) -> Bool = { _ in false }) -> UInt64? {
        let keys: Set<URLResourceKey> = [
            .totalFileAllocatedSizeKey, .contentModificationDateKey, .linkCountKey,
        ]
        var isReadable = true
        /// Files with several names, which take space once, until the last name is gone.
        var linked: [UInt64: Int] = [:]
        guard
            let files = FileManager.default.enumerator(
                at: folder, includingPropertiesForKeys: Array(keys),
                errorHandler: { _, _ in
                    isReadable = false
                    return false
                })
        else { return nil }
        let now = Date.now
        var bytes: UInt64 = 0
        for case let file as URL in files {
            guard !isKept(file), let values = try? file.resourceValues(forKeys: keys) else { return nil }
            if let changed = values.contentModificationDate, changed <= now, now.timeIntervalSince(changed) < recent {
                return nil
            }
            if let names = values.linkCount, names > 1 {
                var status = stat()
                guard lstat(file.path, &status) == 0 else { return nil }
                linked[status.st_ino, default: 0] += 1
                if linked[status.st_ino] != names { continue }
            }
            bytes += UInt64(values.totalFileAllocatedSize ?? 0)
        }
        return isReadable ? bytes : nil
    }

    /// Moves the folder aside first, which is instant, so nothing ever finds it half deleted.
    static func delete(_ folder: URL) throws {
        let files = FileManager.default
        let aside = try files.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: folder, create: true)
        defer { try? files.removeItem(at: aside) }
        let moved = aside.appending(path: folder.lastPathComponent)
        try files.moveItem(at: folder, to: moved)
        try files.removeItem(at: moved)
    }
}
