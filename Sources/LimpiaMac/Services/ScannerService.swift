import Foundation

struct ScanProgressUpdate: Sendable {
    let category: CleaningCategory
    let message: String
    let partialItemsCount: Int
    let partialBytes: Int64
}

actor ScannerService {
    private let fm = FileManager.default

    // Sensitive macOS system caches that should be skipped for stability.
    private let protectedCacheNames: Set<String> = [
        "com.apple.HomeKit",
        "com.apple.Safari",
        "com.apple.ap.adprivacyd",
        "com.apple.bird",
        "com.apple.cloudd",
        "com.apple.iCloudHelper",
        "com.apple.nsurlsessiond",
        "com.apple.TCC",
        "com.apple.finder",
        "com.apple.security",
        "FamilyCircle",
        "CloudKit",
        "AudioUnitCache"
    ]

    // Developer caches that are already scanned in the Developer category so we don't double-count.
    private let developerCacheNames: Set<String> = [
        "Homebrew",
        "pip",
        "CocoaPods",
        "pnpm",
        "Yarn",
        "go-build",
        "com.apple.dt.Xcode"
    ]

    private let incompleteDownloadExtensions: Set<String> = [
        "download",
        "part",
        "crdownload",
        "opdownload"
    ]

    func scanAll(
        excludedPaths: [String],
        minimumItemSizeBytes: Int64,
        progress: @escaping @Sendable (ScanProgressUpdate) -> Void
    ) async -> [CleanableItem] {
        let excludedSet = excludedPaths.map { URL(fileURLWithPath: $0).standardizedFileURL.path }

        return await withTaskGroup(of: [CleanableItem].self) { group in
            for category in CleaningCategory.allCases {
                group.addTask {
                    progress(ScanProgressUpdate(
                        category: category,
                        message: "Analizando \(category.title)...",
                        partialItemsCount: 0,
                        partialBytes: 0
                    ))
                    let items: [CleanableItem]
                    switch category {
                    case .caches:
                        items = await self.scanCaches(excluded: excludedSet, minSize: minimumItemSizeBytes)
                    case .logsAndJunk:
                        items = await self.scanLogsAndJunk(excluded: excludedSet, minSize: minimumItemSizeBytes)
                    case .trash:
                        items = await self.scanTrash(excluded: excludedSet)
                    case .developer:
                        items = await self.scanDeveloper(excluded: excludedSet, minSize: minimumItemSizeBytes)
                    }
                    let total = items.reduce(Int64(0)) { $0 + $1.sizeBytes }
                    progress(ScanProgressUpdate(
                        category: category,
                        message: "\(category.title): \(ByteFormat.string(from: total))",
                        partialItemsCount: items.count,
                        partialBytes: total
                    ))
                    return items
                }
            }

            var combined: [CleanableItem] = []
            for await result in group {
                combined.append(contentsOf: result)
            }
            return deduplicated(items: combined).sorted { $0.sizeBytes > $1.sizeBytes }
        }
    }

    private func deduplicated(items: [CleanableItem]) -> [CleanableItem] {
        var seen = Set<String>()
        var output: [CleanableItem] = []
        for item in items {
            let key = item.path.standardizedFileURL.path
            if seen.insert(key).inserted {
                output.append(item)
            }
        }
        return output
    }

    private func isExcluded(_ url: URL, excluded: [String]) -> Bool {
        let path = url.standardizedFileURL.path
        return excluded.contains { ex in
            path == ex || path.hasPrefix(ex + "/")
        }
    }

    // MARK: - Caches

    private func scanCaches(excluded: [String], minSize: Int64) async -> [CleanableItem] {
        let home = fm.homeDirectoryForCurrentUser
        var results: [CleanableItem] = []

        // 1. ~/Library/Caches/*
        let userCaches = home.appendingPathComponent("Library/Caches", isDirectory: true)
        if let children = safeChildren(of: userCaches) {
            for child in children {
                let name = child.lastPathComponent
                if protectedCacheNames.contains(name) || developerCacheNames.contains(name) {
                    continue
                }
                if name.hasPrefix("com.apple.Safari") || name.hasPrefix("com.apple.TCC") {
                    continue
                }
                if isExcluded(child, excluded: excluded) { continue }
                if let item = inspectItem(
                    at: child,
                    displayName: friendlyCacheName(for: name),
                    category: .caches,
                    groupName: "Cachés de usuario",
                    minSize: minSize,
                    note: "Se recreará automáticamente si la aplicación lo necesita."
                ) {
                    results.append(item)
                }
            }
        }

        // 2. Targeted browser cache folders (never history, bookmarks, or passwords)
        let browserTargets: [(name: String, relPath: String, note: String)] = [
            ("Google Chrome (Caché)", "Library/Caches/Google/Chrome", "Caché web y de imágenes de Chrome."),
            ("Mozilla Firefox (Caché)", "Library/Caches/Firefox", "Caché temporal de navegación de Firefox."),
            ("Brave Browser (Caché)", "Library/Caches/BraveSoftware/Brave-Browser", "Caché web de Brave."),
            ("Microsoft Edge (Caché)", "Library/Caches/Microsoft Edge", "Caché web de Microsoft Edge."),
            ("Arc Browser (Caché)", "Library/Caches/company.thebrowser.Browser", "Caché web de Arc.")
        ]

        // We remove raw folder duplicate if a friendly named entry overlaps via deduplicated().
        for target in browserTargets {
            let url = home.appendingPathComponent(target.relPath, isDirectory: true)
            guard fm.fileExists(atPath: url.path), !isExcluded(url, excluded: excluded) else { continue }
            if let item = inspectItem(
                at: url,
                displayName: target.name,
                category: .caches,
                groupName: "Navegadores",
                minSize: minSize,
                note: target.note
            ) {
                results.append(item)
            }
        }

        // 3. Electron / App Support caches (Cache, Code Cache, GPUCache only)
        let appSupport = home.appendingPathComponent("Library/Application Support", isDirectory: true)
        if let apps = safeChildren(of: appSupport) {
            let cacheSubdirs = ["Cache", "Code Cache", "GPUCache", "CachedData", "Service Worker/CacheStorage"]
            for appURL in apps {
                guard isDirectory(appURL) else { continue }
                let appName = appURL.lastPathComponent
                if appName.hasPrefix("com.apple.") || appName == "MobileSync" || appName == "AddressBook" {
                    continue
                }
                for sub in cacheSubdirs {
                    let candidate = appURL.appendingPathComponent(sub, isDirectory: true)
                    guard fm.fileExists(atPath: candidate.path), !isExcluded(candidate, excluded: excluded) else { continue }
                    if let item = inspectItem(
                        at: candidate,
                        displayName: "\(appName) · \(sub)",
                        category: .caches,
                        groupName: "Cachés de apps Electron",
                        minSize: max(minSize, 1024 * 1024), // Only show >= 1 MB for Electron subfolders
                        note: "Caché gráfica o de código temporal de \(appName)."
                    ) {
                        results.append(item)
                    }
                }
            }
        }

        return results
    }

    // MARK: - Logs & Junk

    private func scanLogsAndJunk(excluded: [String], minSize: Int64) async -> [CleanableItem] {
        let home = fm.homeDirectoryForCurrentUser
        var results: [CleanableItem] = []

        // 1. ~/Library/Logs/*
        let userLogs = home.appendingPathComponent("Library/Logs", isDirectory: true)
        if let children = safeChildren(of: userLogs) {
            for child in children {
                if isExcluded(child, excluded: excluded) { continue }
                if let item = inspectItem(
                    at: child,
                    displayName: child.lastPathComponent,
                    category: .logsAndJunk,
                    groupName: "Registros de usuario",
                    minSize: minSize,
                    note: "Archivo de registro o diagnóstico antiguo."
                ) {
                    results.append(item)
                }
            }
        }

        // 2. ~/Library/Application Support/CrashReporter/*
        let crashReporter = home.appendingPathComponent("Library/Application Support/CrashReporter", isDirectory: true)
        if let children = safeChildren(of: crashReporter) {
            for child in children where !isExcluded(child, excluded: excluded) {
                if let item = inspectItem(
                    at: child,
                    displayName: child.lastPathComponent,
                    category: .logsAndJunk,
                    groupName: "Informes de fallos",
                    minSize: 1,
                    note: "Informe de cierre inesperado generado por macOS."
                ) {
                    results.append(item)
                }
            }
        }

        // 3. ~/Library/Containers/com.apple.mail/Data/Library/Mail Downloads (if readable)
        let mailDownloads = home.appendingPathComponent("Library/Mail Downloads", isDirectory: true)
        if fm.fileExists(atPath: mailDownloads.path), !isExcluded(mailDownloads, excluded: excluded) {
            if let item = inspectItem(
                at: mailDownloads,
                displayName: "Adjuntos descargados de Mail",
                category: .logsAndJunk,
                groupName: "Descargas temporales",
                minSize: minSize,
                requiresReview: true,
                note: "Copias locales de archivos adjuntos abiertos desde Mail."
            ) {
                results.append(item)
            }
        }

        // 4. Incomplete downloads in ~/Downloads
        let downloads = home.appendingPathComponent("Downloads", isDirectory: true)
        if let children = safeChildren(of: downloads) {
            for child in children {
                let ext = child.pathExtension.lowercased()
                guard incompleteDownloadExtensions.contains(ext) else { continue }
                if isExcluded(child, excluded: excluded) { continue }
                if let item = inspectItem(
                    at: child,
                    displayName: child.lastPathComponent,
                    category: .logsAndJunk,
                    groupName: "Descargas incompletas",
                    minSize: 1,
                    requiresReview: true,
                    note: "Descarga interrumpida o incompleta en la carpeta Descargas."
                ) {
                    results.append(item)
                }
            }
        }

        // 5. Saved Application State
        let savedState = home.appendingPathComponent("Library/Saved Application State", isDirectory: true)
        if let children = safeChildren(of: savedState) {
            for child in children where !isExcluded(child, excluded: excluded) {
                if let item = inspectItem(
                    at: child,
                    displayName: friendlyCacheName(for: child.lastPathComponent.replacingOccurrences(of: ".savedState", with: "")),
                    category: .logsAndJunk,
                    groupName: "Estados guardados de apps",
                    minSize: minSize,
                    note: "Estado visual de ventanas guardado por macOS."
                ) {
                    results.append(item)
                }
            }
        }

        return results
    }

    // MARK: - Trash

    private func scanTrash(excluded: [String]) async -> [CleanableItem] {
        let trashURL = fm.homeDirectoryForCurrentUser.appendingPathComponent(".Trash", isDirectory: true)
        guard let children = safeChildren(of: trashURL) else { return [] }

        var results: [CleanableItem] = []
        for child in children {
            if child.lastPathComponent == ".DS_Store" { continue }
            if isExcluded(child, excluded: excluded) { continue }
            if let item = inspectItem(
                at: child,
                displayName: child.lastPathComponent,
                category: .trash,
                groupName: "En la Papelera",
                minSize: 1,
                note: "Al vaciar la Papelera se eliminará definitivamente."
            ) {
                results.append(item)
            }
        }
        return results
    }

    // MARK: - Developer

    private func scanDeveloper(excluded: [String], minSize: Int64) async -> [CleanableItem] {
        let home = fm.homeDirectoryForCurrentUser
        var results: [CleanableItem] = []

        let targets: [(name: String, path: String, group: String, requiresReview: Bool, note: String)] = [
            // Xcode
            ("Xcode DerivedData", "Library/Developer/Xcode/DerivedData", "Xcode", false, "Índices y compilaciones intermedias. Seguro de eliminar; Xcode los regenera."),
            ("Xcode Caché", "Library/Caches/com.apple.dt.Xcode", "Xcode", false, "Cachés internas de Xcode."),
            ("CoreSimulator Cachés", "Library/Developer/CoreSimulator/Caches", "Xcode", false, "Cachés de simuladores iOS/watchOS."),
            ("Xcode Archives", "Library/Developer/Xcode/Archives", "Xcode", true, "Compilaciones archivadas para distribución o dSYM. Revisa antes de borrar."),
            ("iOS DeviceSupport", "Library/Developer/Xcode/iOS DeviceSupport", "Xcode", true, "Símbolos de depuración de iPhones/iPads conectados. Solo afecta depuración antigua."),
            // Package managers
            ("Homebrew Caché", "Library/Caches/Homebrew", "Homebrew", false, "Paquetes descargados por brew que ya fueron instalados."),
            ("npm Caché", ".npm/_cacache", "Node.js / Web", false, "Caché de paquetes descargados por npm."),
            ("pnpm Caché", "Library/Caches/pnpm", "Node.js / Web", false, "Caché de descargas de pnpm."),
            ("Yarn Caché", "Library/Caches/Yarn", "Node.js / Web", false, "Caché global de Yarn."),
            ("pip Caché (macOS)", "Library/Caches/pip", "Python", false, "Paquetes wheel descargados por pip."),
            ("pip Caché (.cache)", ".cache/pip", "Python", false, "Caché de pip en ~/.cache."),
            ("CocoaPods Caché", "Library/Caches/CocoaPods", "iOS / CocoaPods", false, "Repositorios y pods descargados."),
            ("Gradle Cachés", ".gradle/caches", "JVM / Android", false, "Artefactos y dependencias cacheadas de Gradle."),
            ("Cargo Registry Caché", ".cargo/registry/cache", "Rust", false, "Crates comprimidos descargados por Cargo."),
            ("Go Module Caché", "go/pkg/mod/cache", "Go", false, "Caché de módulos descargados por Go."),
            ("Go Build Caché", "Library/Caches/go-build", "Go", false, "Caché de compilación incremental de Go.")
        ]

        for target in targets {
            let url = home.appendingPathComponent(target.path, isDirectory: true)
            guard fm.fileExists(atPath: url.path), !isExcluded(url, excluded: excluded) else { continue }
            if let item = inspectItem(
                at: url,
                displayName: target.name,
                category: .developer,
                groupName: target.group,
                minSize: minSize,
                requiresReview: target.requiresReview,
                note: target.note
            ) {
                results.append(item)
            }
        }

        // Also check /opt/homebrew/var/cache if present and writable
        let optBrewCache = URL(fileURLWithPath: "/opt/homebrew/var/cache", isDirectory: true)
        if fm.fileExists(atPath: optBrewCache.path),
           fm.isWritableFile(atPath: optBrewCache.path),
           !isExcluded(optBrewCache, excluded: excluded) {
            if let item = inspectItem(
                at: optBrewCache,
                displayName: "Homebrew var/cache",
                category: .developer,
                groupName: "Homebrew",
                minSize: minSize,
                note: "Caché de descargas en /opt/homebrew/var/cache."
            ) {
                results.append(item)
            }
        }

        return results
    }

    // MARK: - Helpers

    private func safeChildren(of directory: URL) -> [URL]? {
        guard fm.fileExists(atPath: directory.path) else { return nil }
        return try? fm.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isSymbolicLinkKey, .isDirectoryKey, .contentModificationDateKey],
            options: []
        )
    }

    private func isDirectory(_ url: URL) -> Bool {
        var isDir: ObjCBool = false
        return fm.fileExists(atPath: url.path, isDirectory: &isDir) && isDir.boolValue
    }

    private func inspectItem(
        at url: URL,
        displayName: String,
        category: CleaningCategory,
        groupName: String,
        minSize: Int64,
        requiresReview: Bool = false,
        note: String
    ) -> CleanableItem? {
        guard let values = try? url.resourceValues(forKeys: [.isSymbolicLinkKey, .isDirectoryKey, .contentModificationDateKey]) else {
            return nil
        }
        // Never traverse symlinks outside target folders.
        if values.isSymbolicLink == true {
            return nil
        }

        let metrics = computeSizeAndCount(at: url)
        guard metrics.bytes >= minSize else { return nil }

        return CleanableItem(
            name: displayName,
            path: url,
            category: category,
            groupName: groupName,
            sizeBytes: metrics.bytes,
            fileCount: metrics.files,
            modifiedDate: values.contentModificationDate,
            requiresReview: requiresReview,
            descriptionNote: note,
            isSelected: !requiresReview
        )
    }

    private func computeSizeAndCount(at url: URL) -> (bytes: Int64, files: Int) {
        let keys: [URLResourceKey] = [
            .isRegularFileKey,
            .isSymbolicLinkKey,
            .totalFileAllocatedSizeKey,
            .fileAllocatedSizeKey,
            .fileSizeKey
        ]

        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else {
            return (0, 0)
        }

        if !isDir.boolValue {
            guard let v = try? url.resourceValues(forKeys: Set(keys)),
                  v.isSymbolicLink != true else {
                return (0, 0)
            }
            let size = Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? v.fileSize ?? 0)
            return (size, 1)
        }

        guard let enumerator = fm.enumerator(
            at: url,
            includingPropertiesForKeys: keys,
            options: [.skipsPackageDescendants],
            errorHandler: { _, _ in true }
        ) else {
            return (0, 0)
        }

        var totalBytes: Int64 = 0
        var totalFiles = 0

        for case let fileURL as URL in enumerator {
            guard let v = try? fileURL.resourceValues(forKeys: Set(keys)) else { continue }
            if v.isSymbolicLink == true {
                enumerator.skipDescendants()
                continue
            }
            if v.isRegularFile == true {
                let size = Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? v.fileSize ?? 0)
                totalBytes += size
                totalFiles += 1
            }
        }

        return (totalBytes, totalFiles)
    }

    private func friendlyCacheName(for rawName: String) -> String {
        let mapping: [String: String] = [
            "com.apple.Safari": "Safari",
            "com.spotify.client": "Spotify",
            "com.tinyspeck.slackmacgap": "Slack",
            "com.hnc.Discord": "Discord",
            "com.microsoft.VSCode": "Visual Studio Code",
            "com.google.Chrome": "Google Chrome",
            "com.apple.Music": "Apple Music",
            "com.apple.TV": "Apple TV",
            "com.apple.podcasts": "Podcasts",
            "org.mozilla.firefox": "Firefox",
            "com.figma.Desktop": "Figma",
            "notion.id": "Notion",
            "com.docker.docker": "Docker Desktop"
        ]
        if let mapped = mapping[rawName] {
            return mapped
        }
        return rawName
    }
}
