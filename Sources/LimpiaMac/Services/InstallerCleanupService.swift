import Foundation
import AppKit

struct DownloadedInstallerItem: Identifiable, Hashable, Sendable {
    let id: String
    let url: URL
    let name: String
    let sizeBytes: Int64
    let fingerprint: String
}

enum InstallerCleanupService {
    private static let dismissedKey = "limpiamac.dismissedInstallers"

    static var isInstalledInApplications: Bool {
        let appPath = Bundle.main.bundleURL.resolvingSymlinksInPath().standardizedFileURL.path
        let homeApps = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Applications", isDirectory: true)
            .resolvingSymlinksInPath().standardizedFileURL.path
        return appPath.hasPrefix("/Applications/") || appPath.hasPrefix(homeApps + "/")
    }

    static func findPendingInstallers() -> (items: [DownloadedInstallerItem], hadReadableDirectory: Bool) {
        guard isInstalledInApplications else { return ([], true) }

        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        let searchDirs = [
            home.appendingPathComponent("Downloads", isDirectory: true),
            home.appendingPathComponent("Desktop", isDirectory: true)
        ]

        let dismissed = Set(UserDefaults.standard.stringArray(forKey: dismissedKey) ?? [])
        let allowedExtensions: Set<String> = ["dmg", "zip", "pkg"]
        let keys: Set<URLResourceKey> = [
            .isRegularFileKey,
            .isSymbolicLinkKey,
            .fileSizeKey,
            .contentModificationDateKey
        ]

        var found: [DownloadedInstallerItem] = []
        var hadReadableDirectory = false

        for dir in searchDirs {
            guard fm.fileExists(atPath: dir.path) else { continue }
            guard let entries = try? fm.contentsOfDirectory(
                at: dir,
                includingPropertiesForKeys: Array(keys),
                options: [.skipsHiddenFiles]
            ) else {
                continue
            }
            hadReadableDirectory = true

            for url in entries {
                let name = url.lastPathComponent
                let lowerName = name.lowercased()
                let ext = url.pathExtension.lowercased()

                guard lowerName.hasPrefix("limpiamac"),
                      allowedExtensions.contains(ext) else {
                    continue
                }

                guard let values = try? url.resourceValues(forKeys: keys),
                      values.isRegularFile == true,
                      values.isSymbolicLink != true else {
                    continue
                }

                let mtime = Int64(values.contentModificationDate?.timeIntervalSince1970 ?? 0)
                let stdPath = url.standardizedFileURL.path
                let fingerprint = "\(stdPath)|\(mtime)"
                guard !dismissed.contains(fingerprint) else { continue }

                let size = Int64(values.fileSize ?? 0)
                found.append(DownloadedInstallerItem(
                    id: stdPath,
                    url: url,
                    name: name,
                    sizeBytes: size,
                    fingerprint: fingerprint
                ))
            }
        }

        let sorted = found.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        return (sorted, hadReadableDirectory)
    }

    static func markDismissed(_ items: [DownloadedInstallerItem]) {
        let defaults = UserDefaults.standard
        var existing = Set(defaults.stringArray(forKey: dismissedKey) ?? [])
        for item in items {
            existing.insert(item.fingerprint)
        }
        defaults.set(Array(existing), forKey: dismissedKey)
    }

    static func ejectMountedLimpiaMacVolumesIfSafe() {
        let fm = FileManager.default
        let appPath = Bundle.main.bundleURL.standardizedFileURL.path
        let volumesURL = URL(fileURLWithPath: "/Volumes", isDirectory: true)
        guard let mounted = try? fm.contentsOfDirectory(
            at: volumesURL,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else {
            return
        }

        for vol in mounted {
            let name = vol.lastPathComponent.lowercased()
            let volPath = vol.standardizedFileURL.path
            guard name.hasPrefix("limpiamac"), !appPath.hasPrefix(volPath + "/") else { continue }
            try? NSWorkspace.shared.unmountAndEjectDevice(at: vol)
        }
    }

    static func moveToTrash(_ items: [DownloadedInstallerItem]) -> (freedBytes: Int64, removedCount: Int, failures: [String]) {
        ejectMountedLimpiaMacVolumesIfSafe()

        let fm = FileManager.default
        var freedBytes: Int64 = 0
        var removedCount = 0
        var failures: [String] = []

        for item in items {
            guard fm.fileExists(atPath: item.url.path) else { continue }
            do {
                var resultURL: NSURL?
                try fm.trashItem(at: item.url, resultingItemURL: &resultURL)
                freedBytes += item.sizeBytes
                removedCount += 1
            } catch {
                failures.append("\(item.name): \(error.localizedDescription)")
            }
        }

        return (freedBytes, removedCount, failures)
    }
}
