import Foundation

struct OrphanedScanProgress: Sendable {
    let message: String
    let fraction: Double
}

struct OrphanedDeleteResult: Sendable {
    let freedBytes: Int64
    let removedCount: Int
    let failures: [String]
    let usedAdminElevation: Bool
    let needsPrivacyPermission: Bool
}

actor OrphanedLeftoversService {
    private let fm = FileManager.default

    private struct InstalledIndex {
        var bundleIDs: Set<String> = []
        var normalizedNames: Set<String> = []
        var vendorTokens: Set<String> = []
    }

    private let reverseDNSPrefixes: [String] = [
        "com.", "org.", "net.", "io.", "co.", "app.", "dev.", "me.", "ai.", "tv.", "uk.", "de.", "fr.", "es.", "mx.", "br.", "jp.", "cn.", "ru.", "ch.", "nl.", "se.", "pl.", "it.", "ca.", "au.", "us.", "edu.", "gov.", "info.", "biz.", "cc.", "gg.", "sh.", "so.", "ly.", "fm.", "to."
    ]

    private let systemFolderBlocklist: Set<String> = [
        // macOS system & iCloud data
        "mobilesync", "clouddocs", "addressbook", "callhistorydb", "callhistorytransactions",
        "knowledge", "dock", "syncservices", "differentialprivacy", "fileprovider", "metadata",
        "biome", "coreduet", "intelligenceplatform", "translation", "siri", "mail", "messages",
        "photos", "icloud", "safari", "webkit", "crashreporter", "animoji", "avatar",
        "controlcenter", "familycircle", "homeenergy", "homekit", "identityservices", "intents",
        "maps", "passkit", "reminders", "sharing", "statuskit", "stocks", "suggestions",
        "weather", "itunes", "music", "tv", "podcasts", "books", "news", "notes", "calendar",
        "freeform", "shortcuts", "diskimages", "configuration", "bluetooth", "network", "security",
        "spotlight", "terminal", "textedit", "preview", "finder", "xpc", "tmp", "logs", "cache",
        "caches", "preferences", "keychains", "fonts", "fontcollections", "audio", "sounds",
        "spelling", "voices", "workflows", "services", "quicklook", "screensavers", "scriptingadditions",
        "preferencepanes", "launchagents", "cef", "icloudkit", "accountsd", "apple", "appleid",
        "appstore", "assistant", "backup", "cloudkit", "contacts", "coreservices", "coremedia",
        "diagnosticreports", "facetime", "familysharing", "finder", "gamecenter", "handoff",
        "health", "homed", "icdd", "installer", "keyboard", "locationd", "loginwindow",
        "managedpreferences", "notificationcenter", "onboarding", "parsec", "peopled",
        "proactived", "screensharing", "sensorkit", "sharedfilelist", "softwareupdate",
        "systemsettings", "systempreferences", "timed", "trustd", "universalaccess", "wallpaper",
        "windowserver", "coresimulator", "developer", "xcode",
        // Developer & CLI caches/tools (not uninstalled apps)
        "homebrew", "brew", "pip", "pipx", "npm", "pnpm", "yarn", "cargo", "rustup", "go",
        "gobuild", "nodegyp", "typescript", "cocoapods", "composer", "gradle", "maven", "conda",
        "pyenv", "rbenv", "nvm", "fnm", "asdf", "mise", "poetry", "uv", "huggingface", "ollama",
        "torch", "matplotlib", "huggingfacehub", "bun", "deno", "cypress", "playwright",
        "msplaywright", "virtualenv", "gem", "bundler", "nuget", "dotnet", "swift", "spm",
        "clang", "llvm", "ccache", "bazel", "nix", "gh", "git", "ssh", "gnupg", "aws", "gcloud",
        "azure", "kubectl", "helm", "terraform", "ansible", "docker", "podman", "colima",
        "limpiamac", "com.personal.limpiamac", "mozilla", "google", "microsoft", "adobe",
        "jetbrains", "autodesk", "valve", "epic", "unity"
    ]

    private let ignoredVendorsForPlainMatch: Set<String> = [
        "com", "org", "net", "io", "co", "app", "dev", "me", "ai", "tv", "apple", "google",
        "microsoft", "adobe", "mac", "macos", "ios", "desktop", "client", "helper", "agent",
        "service", "daemon", "launcher", "updater", "installer", "viewer", "player", "editor",
        "studio", "suite", "core", "shared", "common", "main", "prod", "beta", "alpha", "test"
    ]

    func scan(
        minimumBytes: Int64,
        excludedPaths: [String],
        runningBundleIDs: [String],
        runningAppNames: [String],
        onProgress: @Sendable @escaping (OrphanedScanProgress) -> Void
    ) async -> [OrphanedAppGroup] {
        let home = fm.homeDirectoryForCurrentUser
        let excludedSet = excludedPaths.map { URL(fileURLWithPath: $0).standardizedFileURL.path }

        onProgress(OrphanedScanProgress(message: "Indexando aplicaciones instaladas y extensiones...", fraction: 0.1))

        let index = buildInstalledIndex(
            home: home,
            runningBundleIDs: runningBundleIDs,
            runningAppNames: runningAppNames
        )

        let locations: [(relPath: String, kind: String, preferReverseDNS: Bool)] = [
            ("Library/Application Support", "Application Support", false),
            ("Library/Caches", "Caché", false),
            ("Library/Containers", "Container", true),
            ("Library/Group Containers", "Group Container", true),
            ("Library/Application Scripts", "Application Scripts", true),
            ("Library/Saved Application State", "Estado guardado", true),
            ("Library/Preferences", "Preferencias", true),
            ("Library/Logs", "Registros", false),
            ("Library/HTTPStorages", "HTTP Storage", true),
            ("Library/WebKit", "WebKit", true),
            ("Library/LaunchAgents", "LaunchAgent", true)
        ]

        var grouped: [String: (displayName: String, items: [OrphanedLeftoverItem])] = [:]

        for (idx, loc) in locations.enumerated() {
            let dirURL = home.appendingPathComponent(loc.relPath, isDirectory: true)
            guard fm.fileExists(atPath: dirURL.path),
                  let entries = try? fm.contentsOfDirectory(
                    at: dirURL,
                    includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey],
                    options: [.skipsHiddenFiles]
                  ) else {
                continue
            }

            let frac = 0.15 + 0.80 * (Double(idx + 1) / Double(locations.count))
            onProgress(OrphanedScanProgress(message: "Analizando \(loc.kind)...", fraction: frac))

            for entry in entries {
                let stdPath = entry.standardizedFileURL.path
                if excludedSet.contains(where: { stdPath == $0 || stdPath.hasPrefix($0 + "/") }) {
                    continue
                }

                // Skip symlinks
                if let vals = try? entry.resourceValues(forKeys: [.isSymbolicLinkKey]),
                   vals.isSymbolicLink == true {
                    continue
                }

                let rawName = entry.lastPathComponent
                let lowerName = rawName.lowercased()

                // Hard block for Apple / LimpiaMac
                if lowerName.hasPrefix("com.apple.") ||
                    lowerName.hasPrefix("group.com.apple.") ||
                    lowerName.hasPrefix("apple.") ||
                    lowerName.contains(".apple.") ||
                    lowerName.contains("com.personal.limpiamac") {
                    continue
                }

                let cleanedBundle = normalizeBundleCandidate(rawName)
                let looksReverseDNS = isReverseDNS(cleanedBundle)

                // For strict reverse-DNS locations, skip plain non-bundle files (e.g. .GlobalPreferences.plist)
                if loc.preferReverseDNS && !looksReverseDNS {
                    continue
                }

                let normalizedPlain = normalizeToken(stripCommonExtensions(rawName))
                if normalizedPlain.count < 3 { continue }
                if systemFolderBlocklist.contains(normalizedPlain) || systemFolderBlocklist.contains(cleanedBundle) {
                    continue
                }

                // Special protection for top-level vendor folders (Google, Adobe, Microsoft, JetBrains, Mozilla)
                if !looksReverseDNS && index.vendorTokens.contains(normalizedPlain) {
                    continue
                }

                // Check if matched against any installed/running app
                if looksReverseDNS {
                    if isBundleInstalled(cleanedBundle, in: index) {
                        continue
                    }
                } else {
                    if isPlainNameInstalled(normalizedPlain, in: index) {
                        continue
                    }
                }

                let size = itemSizeBytes(at: entry)
                guard size >= minimumBytes, size > 0 else { continue }

                let groupInfo = groupKeyAndLabel(from: rawName, cleanedBundle: cleanedBundle, looksReverseDNS: looksReverseDNS)
                let leftover = OrphanedLeftoverItem(
                    id: stdPath,
                    url: entry,
                    name: rawName,
                    kind: loc.kind,
                    sizeBytes: size,
                    isHighConfidence: looksReverseDNS,
                    isSelected: false
                )

                if var existing = grouped[groupInfo.key] {
                    existing.items.append(leftover)
                    grouped[groupInfo.key] = existing
                } else {
                    grouped[groupInfo.key] = (displayName: groupInfo.label, items: [leftover])
                }
            }
        }

        let groups = grouped.map { key, value in
            OrphanedAppGroup(
                id: key,
                displayName: value.displayName,
                bundleKey: key,
                items: value.items.sorted { $0.sizeBytes > $1.sizeBytes }
            )
        }.sorted {
            $0.totalSizeBytes > $1.totalSizeBytes
        }

        onProgress(OrphanedScanProgress(message: "Análisis completado.", fraction: 1.0))
        return groups
    }

    func moveToTrash(items: [OrphanedLeftoverItem]) async -> OrphanedDeleteResult {
        var freedBytes: Int64 = 0
        var removedCount = 0
        var failures: [String] = []
        var needsAdminTargets: [(url: URL, size: Int64, label: String)] = []
        var usedAdminElevation = false
        var needsPrivacyPermission = false

        let homeURL = fm.homeDirectoryForCurrentUser.standardizedFileURL
        let homePath = homeURL.path
        let trashURL = homeURL.appendingPathComponent(".Trash", isDirectory: true)

        for item in items {
            let stdPath = item.url.standardizedFileURL.path
            guard stdPath.hasPrefix(homePath + "/"), fm.fileExists(atPath: stdPath) else { continue }

            do {
                var resultURL: NSURL?
                try fm.trashItem(at: item.url, resultingItemURL: &resultURL)
                freedBytes += item.sizeBytes
                removedCount += 1
            } catch let nsError as NSError {
                if isPermissionError(nsError) {
                    needsAdminTargets.append((item.url, item.sizeBytes, "\(item.name) (\(item.kind))"))
                } else {
                    failures.append("\(item.name): \(nsError.localizedDescription)")
                }
            }
        }

        if !needsAdminTargets.isEmpty {
            usedAdminElevation = true
            let adminOutcome = runPrivilegedMoveToTrash(targets: needsAdminTargets, trashURL: trashURL)
            for target in needsAdminTargets {
                let stdPath = target.url.standardizedFileURL.path
                if !fm.fileExists(atPath: stdPath) {
                    freedBytes += target.size
                    removedCount += 1
                } else {
                    if stdPath.contains("/Library/Containers/") || stdPath.contains("/Library/Group Containers/") {
                        needsPrivacyPermission = true
                    }
                    let detail = adminOutcome.errorMessage ?? "macOS bloqueó el acceso a este elemento."
                    failures.append("\(target.label): \(detail)")
                }
            }
        }

        return OrphanedDeleteResult(
            freedBytes: freedBytes,
            removedCount: removedCount,
            failures: failures,
            usedAdminElevation: usedAdminElevation,
            needsPrivacyPermission: needsPrivacyPermission
        )
    }

    // MARK: - Installed App Indexing

    private func buildInstalledIndex(
        home: URL,
        runningBundleIDs: [String],
        runningAppNames: [String]
    ) -> InstalledIndex {
        var index = InstalledIndex()

        for bid in runningBundleIDs {
            recordBundleID(bid, into: &index)
        }
        for name in runningAppNames {
            let norm = normalizeToken(name)
            if norm.count >= 3 { index.normalizedNames.insert(norm) }
        }

        let roots = [
            URL(fileURLWithPath: "/Applications", isDirectory: true),
            home.appendingPathComponent("Applications", isDirectory: true),
            URL(fileURLWithPath: "/System/Applications", isDirectory: true),
            URL(fileURLWithPath: "/System/Applications/Utilities", isDirectory: true),
            URL(fileURLWithPath: "/System/Library/CoreServices", isDirectory: true),
            URL(fileURLWithPath: "/System/Library/CoreServices/Applications", isDirectory: true)
        ]

        var visitedDirs = Set<String>()
        for root in roots {
            collectApps(in: root, depth: 0, maxDepth: 2, visited: &visitedDirs, into: &index)
        }

        return index
    }

    private func collectApps(
        in directory: URL,
        depth: Int,
        maxDepth: Int,
        visited: inout Set<String>,
        into index: inout InstalledIndex
    ) {
        let std = directory.standardizedFileURL.path
        guard depth <= maxDepth, visited.insert(std).inserted, fm.fileExists(atPath: std) else { return }

        guard let entries = try? fm.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles]
        ) else {
            return
        }

        for entry in entries {
            if entry.pathExtension.lowercased() == "app" {
                indexAppBundle(at: entry, into: &index)
            } else if depth < maxDepth {
                if let vals = try? entry.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]),
                   vals.isDirectory == true, vals.isSymbolicLink != true {
                    collectApps(in: entry, depth: depth + 1, maxDepth: maxDepth, visited: &visited, into: &index)
                }
            }
        }
    }

    private func indexAppBundle(at appURL: URL, into index: inout InstalledIndex) {
        let baseName = normalizeToken(appURL.deletingPathExtension().lastPathComponent)
        if baseName.count >= 3 { index.normalizedNames.insert(baseName) }

        let infoURL = appURL.appendingPathComponent("Contents/Info.plist")
        if let data = try? Data(contentsOf: infoURL),
           let dict = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any] {
            if let bid = dict["CFBundleIdentifier"] as? String {
                recordBundleID(bid, into: &index)
            }
            if let display = dict["CFBundleDisplayName"] as? String {
                let norm = normalizeToken(display)
                if norm.count >= 3 { index.normalizedNames.insert(norm) }
            }
            if let name = dict["CFBundleName"] as? String {
                let norm = normalizeToken(name)
                if norm.count >= 3 { index.normalizedNames.insert(norm) }
            }
        }

        // Also index helper extensions, widgets, and login items so we don't flag their Containers/Group Containers
        let subDirs = ["Contents/Library/LoginItems", "Contents/PlugIns", "Contents/XPCServices"]
        for rel in subDirs {
            let subURL = appURL.appendingPathComponent(rel, isDirectory: true)
            guard let children = try? fm.contentsOfDirectory(at: subURL, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else {
                continue
            }
            for child in children {
                let ext = child.pathExtension.lowercased()
                guard ext == "app" || ext == "appex" || ext == "xpc" else { continue }
                let childPlist = child.appendingPathComponent("Contents/Info.plist")
                if let data = try? Data(contentsOf: childPlist),
                   let dict = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
                   let bid = dict["CFBundleIdentifier"] as? String {
                    recordBundleID(bid, into: &index)
                }
            }
        }
    }

    private func recordBundleID(_ rawID: String, into index: inout InstalledIndex) {
        let lower = rawID.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !lower.isEmpty else { return }
        index.bundleIDs.insert(lower)

        let parts = lower.split(separator: ".").map(String.init)
        for part in parts {
            let clean = normalizeToken(part)
            if clean.count >= 4 && !ignoredVendorsForPlainMatch.contains(clean) {
                index.vendorTokens.insert(clean)
            }
        }
    }

    // MARK: - Matching Logic

    private func isBundleInstalled(_ candidate: String, in index: InstalledIndex) -> Bool {
        if index.bundleIDs.contains(candidate) { return true }

        // Prefix matching for helpers / extensions / shared containers
        for installed in index.bundleIDs {
            if candidate.hasPrefix(installed + ".") || installed.hasPrefix(candidate + ".") {
                return true
            }
            // Match first 3 reverse-DNS segments (e.g., com.spotify.client vs com.spotify.client.helper)
            let cParts = candidate.split(separator: ".")
            let iParts = installed.split(separator: ".")
            if cParts.count >= 3 && iParts.count >= 3 {
                let cPrefix = cParts.prefix(3).joined(separator: ".")
                let iPrefix = iParts.prefix(3).joined(separator: ".")
                if cPrefix == iPrefix {
                    return true
                }
            }
        }

        // Fallback: if the product segment matches an installed app name clearly
        let parts = candidate.split(separator: ".").map(String.init)
        if let last = parts.last {
            let normLast = normalizeToken(last)
            if normLast.count >= 5 && !ignoredVendorsForPlainMatch.contains(normLast) && index.normalizedNames.contains(normLast) {
                return true
            }
        }

        return false
    }

    private func isPlainNameInstalled(_ normalized: String, in index: InstalledIndex) -> Bool {
        if index.normalizedNames.contains(normalized) { return true }
        for installedName in index.normalizedNames where installedName.count >= 4 {
            if normalized == installedName { return true }
            if normalized.count >= 5 && (installedName.hasPrefix(normalized) || normalized.hasPrefix(installedName)) {
                return true
            }
        }
        return false
    }

    private func normalizeBundleCandidate(_ rawName: String) -> String {
        var s = stripCommonExtensions(rawName).lowercased()

        // Strip leading "group."
        if s.hasPrefix("group.") {
            s = String(s.dropFirst("group.".count))
        }

        // Strip leading 10-char Apple Team ID (e.g. "UBF8T346G9.com.microsoft.Word" or "6N38VWS5BX.ru.keepcoder.Telegram")
        if s.count > 12 {
            let idx = s.index(s.startIndex, offsetBy: 10)
            if s[idx] == "." {
                let prefix = String(s[..<idx])
                if prefix.allSatisfy({ ($0 >= "a" && $0 <= "z") || ($0 >= "0" && $0 <= "9") }) {
                    let remainder = String(s[s.index(after: idx)...])
                    if isReverseDNS(remainder) {
                        s = remainder
                    }
                }
            }
        }

        return s
    }

    private func stripCommonExtensions(_ name: String) -> String {
        var s = name
        let suffixes = [".savedState", ".plist.disabled", ".plist", ".binarycookies", ".crash", ".log", ".sqlite", ".db"]
        for suffix in suffixes {
            if s.lowercased().hasSuffix(suffix.lowercased()) {
                s = String(s.dropLast(suffix.count))
                break
            }
        }
        return s
    }

    private func isReverseDNS(_ value: String) -> Bool {
        let lower = value.lowercased()
        let parts = lower.split(separator: ".")
        guard parts.count >= 3 else { return false }
        return reverseDNSPrefixes.contains(where: { lower.hasPrefix($0) })
    }

    private func normalizeToken(_ raw: String) -> String {
        raw.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    private func groupKeyAndLabel(from rawName: String, cleanedBundle: String, looksReverseDNS: Bool) -> (key: String, label: String) {
        if looksReverseDNS {
            let parts = cleanedBundle.split(separator: ".").map(String.init)
            let key = parts.prefix(3).joined(separator: ".")
            let product = parts.count >= 3 ? parts[2] : (parts.last ?? cleanedBundle)
            let display = product.capitalized
            return (key: key, label: display)
        } else {
            let stripped = stripCommonExtensions(rawName)
            let key = normalizeToken(stripped)
            return (key: key, label: stripped)
        }
    }

    // MARK: - Size & Safe Trash Helpers

    private func itemSizeBytes(at url: URL) -> Int64 {
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else { return 0 }

        let keys: [URLResourceKey] = [.totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .fileSizeKey, .isRegularFileKey]
        if !isDir.boolValue {
            guard let v = try? url.resourceValues(forKeys: Set(keys)) else { return 0 }
            return Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? v.fileSize ?? 0)
        }

        guard let enumerator = fm.enumerator(
            at: url,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles],
            errorHandler: { _, _ in true }
        ) else {
            return 0
        }

        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            guard let v = try? fileURL.resourceValues(forKeys: Set(keys)),
                  v.isRegularFile == true else { continue }
            total += Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? v.fileSize ?? 0)
        }
        return total
    }

    private func isPermissionError(_ error: NSError) -> Bool {
        if error.domain == NSCocoaErrorDomain {
            let permCodes: Set<Int> = [NSFileWriteNoPermissionError, NSFileReadNoPermissionError, NSFileWriteVolumeReadOnlyError, 513]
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
        "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    private func appleScriptStringEscape(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }

    private func runPrivilegedMoveToTrash(
        targets: [(url: URL, size: Int64, label: String)],
        trashURL: URL
    ) -> (success: Bool, errorMessage: String?) {
        let commands = targets.map { target in
            let src = shellQuote(target.url.standardizedFileURL.path)
            let dst = shellQuote(uniqueTrashDestination(for: target.url, in: trashURL).path)
            return "/bin/mv -f \(src) \(dst) 2>/dev/null || true"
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
            let errData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            if process.terminationStatus == 0 {
                return (true, nil)
            }
            let errText = String(data: errData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
            if let errText = errText, errText.contains("-128") {
                return (false, "Autenticación cancelada por el usuario.")
            }
            return (false, errText?.isEmpty == false ? errText : "No se pudieron obtener permisos de administrador.")
        } catch {
            return (false, error.localizedDescription)
        }
    }
}
