import Foundation

struct CleanProgressUpdate: Sendable {
    let currentIndex: Int
    let totalCount: Int
    let currentItemName: String
    let freedSoFar: Int64
}

actor CleanerService {
    private let fm = FileManager.default

    func clean(
        items: [CleanableItem],
        mode: DeleteMode,
        progress: @escaping @Sendable (CleanProgressUpdate) -> Void
    ) async -> CleanupSummary {
        var freedBytes: Int64 = 0
        var cleanedCount = 0
        var movedToTrashCount = 0
        var permanentlyDeletedCount = 0
        var failed: [String] = []

        for (index, item) in items.enumerated() {
            progress(CleanProgressUpdate(
                currentIndex: index + 1,
                totalCount: items.count,
                currentItemName: item.name,
                freedSoFar: freedBytes
            ))

            guard isSafeToTouch(item.path) else {
                failed.append("\(item.name) (ruta protegida)")
                continue
            }

            guard fm.fileExists(atPath: item.path.path) else {
                continue
            }

            do {
                if item.category == .trash || mode == .deletePermanently {
                    try fm.removeItem(at: item.path)
                    permanentlyDeletedCount += 1
                } else {
                    var resultingURL: NSURL?
                    try fm.trashItem(at: item.path, resultingItemURL: &resultingURL)
                    movedToTrashCount += 1
                }
                freedBytes += item.sizeBytes
                cleanedCount += 1
            } catch {
                // Fallback note if file is locked/in use by a running app
                failed.append("\(item.name): \(error.localizedDescription)")
            }

            // Tiny yield so progress animations stay silky smooth
            try? await Task.sleep(nanoseconds: 25_000_000)
        }

        let afterDisk = DiskInfoService.currentSnapshot()
        return CleanupSummary(
            date: Date(),
            freedBytes: freedBytes,
            cleanedItemsCount: cleanedCount,
            failedItems: failed,
            freeSpaceAfterBytes: afterDisk.freeBytes,
            movedToTrashCount: movedToTrashCount,
            permanentlyDeletedCount: permanentlyDeletedCount
        )
    }

    private func isSafeToTouch(_ url: URL) -> Bool {
        let path = url.standardizedFileURL.path
        let home = fm.homeDirectoryForCurrentUser.standardizedFileURL.path

        // Explicitly forbid deleting critical system roots or the home root itself.
        let forbiddenExact: Set<String> = [
            "/", "/System", "/usr", "/bin", "/sbin", "/etc", "/var", "/Library",
            "/Applications", "/Users", home,
            home + "/Desktop", home + "/Documents", home + "/Pictures",
            home + "/Movies", home + "/Music", home + "/Downloads",
            home + "/Library", home + "/Library/Caches", home + "/Library/Logs",
            home + "/Library/Application Support", home + "/.Trash"
        ]
        if forbiddenExact.contains(path) {
            return false
        }

        // Only allow paths inside user's home directory or /opt/homebrew/var/cache.
        if path.hasPrefix(home + "/") {
            return true
        }
        if path == "/opt/homebrew/var/cache" || path.hasPrefix("/opt/homebrew/var/cache/") {
            return true
        }
        return false
    }
}
