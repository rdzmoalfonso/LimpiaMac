import Foundation

actor LargeFilesService {
    private let fm = FileManager.default

    func scan(minimumBytes: Int64, excludedPaths: [String]) async -> [LargeFileItem] {
        let home = fm.homeDirectoryForCurrentUser
        let excludedSet = excludedPaths.map { URL(fileURLWithPath: $0).standardizedFileURL.path }

        let targets: [(relPath: String, label: String)] = [
            ("Downloads", "Descargas"),
            ("Documents", "Documentos"),
            ("Desktop", "Escritorio"),
            ("Movies", "Videos"),
            ("Pictures", "Imágenes")
        ]

        let keys: [URLResourceKey] = [
            .isRegularFileKey,
            .isSymbolicLinkKey,
            .totalFileAllocatedSizeKey,
            .fileAllocatedSizeKey,
            .fileSizeKey,
            .contentModificationDateKey,
            .contentAccessDateKey
        ]

        var found: [LargeFileItem] = []

        for target in targets {
            let root = home.appendingPathComponent(target.relPath, isDirectory: true)
            guard fm.fileExists(atPath: root.path) else { continue }

            guard let enumerator = fm.enumerator(
                at: root,
                includingPropertiesForKeys: keys,
                options: [.skipsHiddenFiles, .skipsPackageDescendants],
                errorHandler: { _, _ in true }
            ) else { continue }

            for case let fileURL as URL in enumerator {
                let stdPath = fileURL.standardizedFileURL.path
                if excludedSet.contains(where: { stdPath == $0 || stdPath.hasPrefix($0 + "/") }) {
                    enumerator.skipDescendants()
                    continue
                }

                guard let v = try? fileURL.resourceValues(forKeys: Set(keys)) else { continue }
                if v.isSymbolicLink == true {
                    enumerator.skipDescendants()
                    continue
                }
                guard v.isRegularFile == true else { continue }

                let size = Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? v.fileSize ?? 0)
                guard size >= minimumBytes else { continue }

                let date = v.contentAccessDate ?? v.contentModificationDate
                found.append(LargeFileItem(
                    id: stdPath,
                    name: fileURL.lastPathComponent,
                    url: fileURL,
                    folderLabel: target.label,
                    sizeBytes: size,
                    modifiedDate: date,
                    fileExtension: fileURL.pathExtension.uppercased(),
                    isSelected: false
                ))
            }
        }

        return found.sorted { $0.sizeBytes > $1.sizeBytes }
    }

    func moveToTrash(items: [LargeFileItem]) async -> (freedBytes: Int64, removedCount: Int, failures: [String]) {
        let homePath = fm.homeDirectoryForCurrentUser.standardizedFileURL.path
        var freedBytes: Int64 = 0
        var removedCount = 0
        var failures: [String] = []

        for item in items {
            let stdPath = item.url.standardizedFileURL.path
            guard stdPath.hasPrefix(homePath + "/"), fm.fileExists(atPath: stdPath) else { continue }

            do {
                var resultingURL: NSURL?
                try fm.trashItem(at: item.url, resultingItemURL: &resultingURL)
                freedBytes += item.sizeBytes
                removedCount += 1
            } catch {
                failures.append("\(item.name): \(error.localizedDescription)")
            }
        }

        return (freedBytes, removedCount, failures)
    }
}
