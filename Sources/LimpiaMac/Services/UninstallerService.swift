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

    struct UninstallResult: Sendable {
        let freedBytes: Int64
        let removedCount: Int
        let failures: [String]
        let usedAdminElevation: Bool
        let needsPrivacyPermission: Bool
    }

    func uninstall(app: InstalledAppItem) async -> UninstallResult {
        var freedBytes: Int64 = 0
        var removedCount = 0
        var failures: [String] = []
        var needsAdminTargets: [(url: URL, size: Int64, label: String)] = []
        var usedAdminElevation = false
        var needsPrivacyPermission = false

        let homeURL = fm.homeDirectoryForCurrentUser.standardizedFileURL
        let homePath = homeURL.path
        let trashURL = homeURL.appendingPathComponent(".Trash", isDirectory: true)

        var targets: [(url: URL, size: Int64, label: String)] = []
        if app.removeBundle {
            targets.append((app.appURL, app.appSizeBytes, app.name))
        }
        for leftover in app.leftovers where leftover.isSelected {
            targets.append((leftover.url, leftover.sizeBytes, "\(app.name) · \(leftover.kind)"))
        }

        // 1. First pass: try normal Finder/Trash API (no password prompt for user-owned apps)
        for target in targets {
            let stdPath = target.url.standardizedFileURL.path
            let allowed = stdPath.hasPrefix("/Applications/") || stdPath.hasPrefix(homePath + "/")
            guard allowed, fm.fileExists(atPath: stdPath) else { continue }

            do {
                var resultURL: NSURL?
                try fm.trashItem(at: target.url, resultingItemURL: &resultURL)
                freedBytes += target.size
                removedCount += 1
            } catch let nsError as NSError {
                if isPermissionError(nsError) {
                    needsAdminTargets.append(target)
                } else {
                    failures.append("\(target.label): \(nsError.localizedDescription)")
                }
            }
        }

        // 2. Second pass: if any items failed due to permissions (e.g. Mac App Store apps owned by root),
        // retry ALL of them in ONE single native macOS Touch ID / password prompt via osascript.
        if !needsAdminTargets.isEmpty {
            usedAdminElevation = true
            let adminOutcome = runPrivilegedMoveToTrash(targets: needsAdminTargets, trashURL: trashURL)
            for target in needsAdminTargets {
                let stdPath = target.url.standardizedFileURL.path
                if !fm.fileExists(atPath: stdPath) {
                    freedBytes += target.size
                    removedCount += 1
                } else {
                    if stdPath.contains("/Library/Containers/") || stdPath.hasPrefix("/Applications/") {
                        needsPrivacyPermission = true
                    }
                    let detail = adminOutcome.errorMessage ?? "macOS bloqueó el acceso a este elemento."
                    failures.append("\(target.label): \(detail)")
                }
            }
        }

        return UninstallResult(
            freedBytes: freedBytes,
            removedCount: removedCount,
            failures: failures,
            usedAdminElevation: usedAdminElevation,
            needsPrivacyPermission: needsPrivacyPermission
        )
    }

    private func isPermissionError(_ error: NSError) -> Bool {
        if error.domain == NSCocoaErrorDomain {
            let permCodes: Set<Int> = [
                NSFileWriteNoPermissionError,
                NSFileReadNoPermissionError,
                NSFileWriteVolumeReadOnlyError,
                513 // NSFileWriteNoPermissionError
            ]
            if permCodes.contains(error.code) { return true }
        }
        if error.domain == NSPOSIXErrorDomain && (error.code == Int(EACCES) || error.code == Int(EPERM)) {
            return true
        }
        let msg = error.localizedDescription.lowercased()
        return msg.contains("permiso") || msg.contains("permission") || msg.contains("not permitted")
    }

    private func uniqueTrashDestination(for sourceURL: URL, in trashURL: URL) -> URL {
        let baseName = sourceURL.deletingPathExtension().lastPathComponent
        let ext = sourceURL.pathExtension
        var candidate = trashURL.appendingPathComponent(sourceURL.lastPathComponent)
        if !fm.fileExists(atPath: candidate.path) {
            return candidate
        }
        let timestamp = Int(Date().timeIntervalSince1970)
        let newName = ext.isEmpty ? "\(baseName)-\(timestamp)" : "\(baseName)-\(timestamp).\(ext)"
        candidate = trashURL.appendingPathComponent(newName)
        return candidate
    }

    private func shellQuote(_ path: String) -> String {
        return "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    private func appleScriptStringEscape(_ s: String) -> String {
        return s
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }

    private func runPrivilegedMoveToTrash(
        targets: [(url: URL, size: Int64, label: String)],
        trashURL: URL
    ) -> (success: Bool, errorMessage: String?) {
        var commands: [String] = []
        for target in targets {
            let src = shellQuote(target.url.standardizedFileURL.path)
            let dst = shellQuote(uniqueTrashDestination(for: target.url, in: trashURL).path)
            // Use /bin/mv -f to move into user's Trash; continue on individual failures so other items still succeed.
            commands.append("/bin/mv -f \(src) \(dst) 2>/dev/null || true")
        }
        let combined = commands.joined(separator: "; ")
        let scriptSource = "do shell script \"\(appleScriptStringEscape(combined))\" with administrator privileges"

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", scriptSource]

        let stderrPipe = Pipe()
        process.standardError = stderrPipe

        do {
            try process.run()
            process.waitUntilExit()
            if process.terminationStatus == 0 {
                return (true, nil)
            } else {
                let errData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
                let errText = String(data: errData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
                if let errText = errText, errText.contains("-128") {
                    return (false, "Autenticación cancelada por el usuario.")
                }
                return (false, errText?.isEmpty == false ? errText : "No se pudieron obtener permisos de administrador.")
            }
        } catch {
            return (false, error.localizedDescription)
        }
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
