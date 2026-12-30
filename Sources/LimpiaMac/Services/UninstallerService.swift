import Foundation

actor UninstallerService {
    private let fm = FileManager.default

    func scanInstalledApps(excludedPaths: [String]) async -> [InstalledAppItem] {
        let home = fm.homeDirectoryForCurrentUser
        let roots = [
            URL(fileURLWithPath: "/Applications", isDirectory: true),
            home.appendingPathComponent("Applications", isDirectory: true)
        ]

        let excludedSet = excludedPaths.map { URL(fileURLWithPath: $0).standardizedFileURL.path }
        var apps: [InstalledAppItem] = []
        var seenPaths = Set<String>()

        for root in roots {
            guard fm.fileExists(atPath: root.path),
                  let entries = try? fm.contentsOfDirectory(
                    at: root,
                    includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
                    options: [.skipsHiddenFiles]
                  ) else {
                continue
            }

            for entry in entries {
                guard entry.pathExtension.lowercased() == "app" else { continue }
                let standardized = entry.standardizedFileURL.path
                guard seenPaths.insert(standardized).inserted else { continue }
                if excludedSet.contains(where: { standardized == $0 || standardized.hasPrefix($0 + "/") }) {
                    continue
                }

                // Skip LimpiaMac itself so user doesn't accidentally uninstall while running it
                let plist = readInfoPlist(for: entry)
                let bundleID = (plist["CFBundleIdentifier"] as? String) ?? ""
                if bundleID == "com.personal.LimpiaMac" {
                    continue
                }

                let rawName = (plist["CFBundleDisplayName"] as? String)
                    ?? (plist["CFBundleName"] as? String)
                    ?? entry.deletingPathExtension().lastPathComponent
                let version = (plist["CFBundleShortVersionString"] as? String) ?? "—"
                let bundleSize = directorySize(at: entry)
                let leftovers = findLeftovers(appName: rawName, bundleID: bundleID, home: home)

                apps.append(InstalledAppItem(
                    id: standardized,
                    name: rawName,
                    bundleID: bundleID,
                    version: version,
                    appURL: entry,
                    appSizeBytes: bundleSize,
                    leftovers: leftovers
                ))
            }
        }

        return apps.sorted { $0.totalSizeBytes > $1.totalSizeBytes }
    }

    func uninstall(app: InstalledAppItem) async -> (freedBytes: Int64, removedCount: Int, failures: [String]) {
        var freedBytes: Int64 = 0
        var removedCount = 0
        var failures: [String] = []
        let homePath = fm.homeDirectoryForCurrentUser.standardizedFileURL.path

        var targets: [(url: URL, size: Int64, label: String)] = []
        if app.removeBundle {
            targets.append((app.appURL, app.appSizeBytes, app.name))
        }
        for leftover in app.leftovers where leftover.isSelected {
            targets.append((leftover.url, leftover.sizeBytes, "\(app.name) · \(leftover.kind)"))
        }

        for target in targets {
            let stdPath = target.url.standardizedFileURL.path
            // Extra safety: only allow /Applications/*.app or paths inside user's home directory
            let allowed = stdPath.hasPrefix("/Applications/") || stdPath.hasPrefix(homePath + "/")
            guard allowed, fm.fileExists(atPath: stdPath) else { continue }

            do {
                var resultURL: NSURL?
                try fm.trashItem(at: target.url, resultingItemURL: &resultURL)
                freedBytes += target.size
                removedCount += 1
            } catch {
                failures.append("\(target.label): \(error.localizedDescription)")
            }
        }

        return (freedBytes, removedCount, failures)
    }

    private func readInfoPlist(for appURL: URL) -> [String: Any] {
        let infoURL = appURL.appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: infoURL),
              let dict = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any] else {
            return [:]
        }
        return dict
    }

    private func findLeftovers(appName: String, bundleID: String, home: URL) -> [AppLeftoverItem] {
        let searchDirs: [(relPath: String, kind: String)] = [
            ("Library/Application Support", "Application Support"),
            ("Library/Caches", "Caché"),
            ("Library/Preferences", "Preferencias"),
            ("Library/Containers", "Container"),
            ("Library/Saved Application State", "Estado guardado"),
            ("Library/Logs", "Registros"),
            ("Library/HTTPStorages", "HTTP Storage"),
            ("Library/LaunchAgents", "LaunchAgent")
        ]

        let cleanBundleID = bundleID.lowercased()
        let cleanName = appName.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        var results: [AppLeftoverItem] = []
        var seen = Set<String>()

        for dir in searchDirs {
            let dirURL = home.appendingPathComponent(dir.relPath, isDirectory: true)
            guard let children = try? fm.contentsOfDirectory(
                at: dirURL,
                includingPropertiesForKeys: [.isSymbolicLinkKey],
                options: [.skipsHiddenFiles]
            ) else { continue }

            for child in children {
                let candidate = child.lastPathComponent.lowercased()
                let baseName = child.deletingPathExtension().lastPathComponent.lowercased()
                let matchesBundle = !cleanBundleID.isEmpty && (
                    candidate == cleanBundleID ||
                    candidate == "\(cleanBundleID).plist" ||
                    candidate == "\(cleanBundleID).savedstate" ||
                    candidate.hasPrefix(cleanBundleID + ".")
                )
                let matchesName = cleanName.count >= 4 && (
                    candidate == cleanName || baseName == cleanName
                )
                guard matchesBundle || matchesName else { continue }

                // Skip protected Apple items
                if candidate.hasPrefix("com.apple.") && cleanBundleID.hasPrefix("com.apple.") == false {
                    continue
                }

                let std = child.standardizedFileURL.path
                guard seen.insert(std).inserted else { continue }
                let size = directorySize(at: child)
                if size > 0 {
                    results.append(AppLeftoverItem(url: child, kind: dir.kind, sizeBytes: size, isSelected: true))
                }
            }
        }

        return results.sorted { $0.sizeBytes > $1.sizeBytes }
    }

    private func directorySize(at url: URL) -> Int64 {
        let keys: [URLResourceKey] = [.isRegularFileKey, .isSymbolicLinkKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .fileSizeKey]
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else { return 0 }

        if !isDir.boolValue {
            guard let v = try? url.resourceValues(forKeys: Set(keys)), v.isSymbolicLink != true else { return 0 }
            return Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? v.fileSize ?? 0)
        }

        guard let enumerator = fm.enumerator(
            at: url,
            includingPropertiesForKeys: keys,
            options: [],
            errorHandler: { _, _ in true }
        ) else { return 0 }

        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            guard let v = try? fileURL.resourceValues(forKeys: Set(keys)) else { continue }
            if v.isSymbolicLink == true {
                enumerator.skipDescendants()
                continue
            }
            if v.isRegularFile == true {
                total += Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? v.fileSize ?? 0)
            }
        }
        return total
    }
}
