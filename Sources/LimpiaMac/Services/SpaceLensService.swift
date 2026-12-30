import Foundation

struct SpaceLensProgress: Sendable {
    let message: String
    let fraction: Double
}

actor SpaceLensService {
    private let fm = FileManager.default

    func scanDirectory(
        url: URL,
        excludedPaths: [String],
        onProgress: @Sendable @escaping (SpaceLensProgress) -> Void
    ) async -> (nodes: [SpaceLensNode], totalBytes: Int64) {
        let excludedSet = excludedPaths.map { URL(fileURLWithPath: $0).standardizedFileURL.path }
        let stdRoot = url.standardizedFileURL.path

        onProgress(SpaceLensProgress(message: "Leyendo contenido de \(url.lastPathComponent)...", fraction: 0.05))

        guard let entries = try? fm.contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey, .isPackageKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else {
            return ([], 0)
        }

        let filtered = entries.filter { entry in
            let path = entry.standardizedFileURL.path
            if path == stdRoot { return false }
            if excludedSet.contains(where: { path == $0 || path.hasPrefix($0 + "/") }) {
                return false
            }
            if let v = try? entry.resourceValues(forKeys: [.isSymbolicLinkKey]), v.isSymbolicLink == true {
                return false
            }
            return true
        }

        guard !filtered.isEmpty else {
            return ([], 0)
        }

        var rawNodes: [(name: String, url: URL, isDirectory: Bool, sizeBytes: Int64)] = []
        var totalBytes: Int64 = 0
        let count = filtered.count

        for (index, entry) in filtered.enumerated() {
            let vals = try? entry.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .fileSizeKey])
            let isDir = (vals?.isDirectory == true) && (vals?.isPackage != true)
            let size: Int64
            if vals?.isDirectory == true {
                size = directorySizeBytes(at: entry)
            } else {
                size = Int64(vals?.totalFileAllocatedSize ?? vals?.fileAllocatedSize ?? vals?.fileSize ?? 0)
            }

            if size > 0 {
                rawNodes.append((
                    name: entry.lastPathComponent,
                    url: entry,
                    isDirectory: isDir,
                    sizeBytes: size
                ))
                totalBytes += size
            }

            let frac = 0.08 + 0.90 * (Double(index + 1) / Double(max(1, count)))
            if index % 2 == 0 || index == count - 1 {
                onProgress(SpaceLensProgress(message: "Midendo \(entry.lastPathComponent)...", fraction: frac))
            }
        }

        let safeTotal = max(1, totalBytes)
        let nodes = rawNodes.map { item in
            SpaceLensNode(
                id: item.url.standardizedFileURL.path,
                name: item.name,
                url: item.url,
                isDirectory: item.isDirectory,
                sizeBytes: item.sizeBytes,
                fractionOfParent: Double(item.sizeBytes) / Double(safeTotal)
            )
        }.sorted { $0.sizeBytes > $1.sizeBytes }

        onProgress(SpaceLensProgress(message: "Mapa listo.", fraction: 1.0))
        return (nodes, totalBytes)
    }

    func moveToTrash(node: SpaceLensNode) async -> (success: Bool, message: String) {
        let homePath = fm.homeDirectoryForCurrentUser.standardizedFileURL.path
        let stdPath = node.url.standardizedFileURL.path
        guard stdPath.hasPrefix(homePath + "/"), fm.fileExists(atPath: stdPath) else {
            return (false, "Por seguridad, desde Space Lens solo se pueden mover elementos dentro de tu carpeta de usuario.")
        }

        do {
            var resultingURL: NSURL?
            try fm.trashItem(at: node.url, resultingItemURL: &resultingURL)
            return (true, "Se movió «\(node.name)» a la Papelera (\(ByteFormat.string(from: node.sizeBytes))).")
        } catch {
            return (false, "No se pudo mover «\(node.name)»: \(error.localizedDescription)")
        }
    }

    private func directorySizeBytes(at url: URL) -> Int64 {
        let keys: [URLResourceKey] = [.isRegularFileKey, .isSymbolicLinkKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .fileSizeKey]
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
            guard let v = try? fileURL.resourceValues(forKeys: Set(keys)) else { continue }
            if v.isSymbolicLink == true {
                enumerator.skipDescendants()
                continue
            }
            guard v.isRegularFile == true else { continue }
            total += Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? v.fileSize ?? 0)
        }
        return total
    }
}
