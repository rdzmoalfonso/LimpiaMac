import Foundation
import AppKit

enum DiskInfoService {
    static func currentSnapshot() -> DiskUsageSnapshot {
        let homeURL = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
        do {
            let values = try homeURL.resourceValues(forKeys: [
                .volumeTotalCapacityKey,
                .volumeAvailableCapacityForImportantUsageKey,
                .volumeAvailableCapacityKey
            ])
            let total = Int64(values.volumeTotalCapacity ?? 0)
            let importantFree = values.volumeAvailableCapacityForImportantUsage
            let basicFree = values.volumeAvailableCapacity.map { Int64($0) } ?? 0
            let free = importantFree ?? basicFree
            return DiskUsageSnapshot(totalBytes: total, freeBytes: free)
        } catch {
            return DiskUsageSnapshot(totalBytes: 0, freeBytes: 0)
        }
    }

    static func hasFullDiskAccess() -> Bool {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        // Protected paths that require Full Disk Access on macOS Ventura/Sonoma/Sequoia/Tahoe
        let probes = [
            home.appendingPathComponent("Library/Safari/Bookmarks.plist"),
            home.appendingPathComponent(".Trash")
        ]
        for url in probes where fm.fileExists(atPath: url.path) {
            if fm.isReadableFile(atPath: url.path) {
                return true
            }
        }
        // Fallback probe: try listing ~/.Trash
        let trashURL = home.appendingPathComponent(".Trash", isDirectory: true)
        do {
            _ = try fm.contentsOfDirectory(at: trashURL, includingPropertiesForKeys: nil, options: [])
            return true
        } catch {
            return false
        }
    }

    static func openFullDiskAccessSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }

    static func openAppManagementSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AppBundles") {
            NSWorkspace.shared.open(url)
        }
    }

    static func macOSVersionLabel() -> String {
        let info = ProcessInfo.processInfo.operatingSystemVersion
        let arch: String
        #if arch(arm64)
        arch = "Apple Silicon"
        #elseif arch(x86_64)
        arch = "Intel"
        #else
        arch = "Mac"
        #endif
        return "macOS \(info.majorVersion).\(info.minorVersion) · \(arch)"
    }
}
