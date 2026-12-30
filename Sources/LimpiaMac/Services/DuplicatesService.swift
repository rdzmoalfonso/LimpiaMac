import Foundation
import CryptoKit

struct DuplicateScanProgress: Sendable {
    let message: String
    let fraction: Double
}

actor DuplicatesService {
    private let fm = FileManager.default
    private let chunkSize = 1024 * 1024 // 1 MB streaming chunks
    private let partialHashSampleSize = 64 * 1024 // 64 KB head + 64 KB tail

    private struct CandidateFile {
        let url: URL
        let stdPath: String
        let folderLabel: String
        let sizeBytes: Int64
        let modifiedDate: Date?
    }

    func scan(
        minimumBytes: Int64,
        excludedPaths: [String],
        onProgress: @Sendable @escaping (DuplicateScanProgress) -> Void
    ) async -> [DuplicateGroup] {
        let home = fm.homeDirectoryForCurrentUser
        let excludedSet = excludedPaths.map { URL(fileURLWithPath: $0).standardizedFileURL.path }

        let targets: [(relPath: String, label: String)] = [
            ("Downloads", "Descargas"),
            ("Documents", "Documentos"),
            ("Desktop", "Escritorio"),
            ("Movies", "Videos"),
            ("Pictures", "Imágenes"),
            ("Music", "Música")
        ]

        let keys: Set<URLResourceKey> = [
            .isRegularFileKey,
            .isSymbolicLinkKey,
            .fileSizeKey,
            .contentModificationDateKey
        ]

        onProgress(DuplicateScanProgress(message: "Indexando archivos por tamaño...", fraction: 0.08))

        var bySize: [Int64: [CandidateFile]] = [:]

        for (index, target) in targets.enumerated() {
            let root = home.appendingPathComponent(target.relPath, isDirectory: true)
            guard fm.fileExists(atPath: root.path) else { continue }

            guard let enumerator = fm.enumerator(
                at: root,
                includingPropertiesForKeys: Array(keys),
                options: [.skipsHiddenFiles, .skipsPackageDescendants],
                errorHandler: { _, _ in true }
            ) else { continue }

            for case let fileURL as URL in enumerator {
                let stdPath = fileURL.standardizedFileURL.path
                if excludedSet.contains(where: { stdPath == $0 || stdPath.hasPrefix($0 + "/") }) {
                    enumerator.skipDescendants()
                    continue
                }

                guard let values = try? fileURL.resourceValues(forKeys: keys) else { continue }
                if values.isSymbolicLink == true {
                    enumerator.skipDescendants()
                    continue
                }
                guard values.isRegularFile == true else { continue }

                let size = Int64(values.fileSize ?? 0)
                guard size >= minimumBytes, size > 0 else { continue }

                let candidate = CandidateFile(
                    url: fileURL,
                    stdPath: stdPath,
                    folderLabel: target.label,
                    sizeBytes: size,
                    modifiedDate: values.contentModificationDate
                )
                bySize[size, default: []].append(candidate)
            }

            let frac = 0.08 + 0.32 * (Double(index + 1) / Double(targets.count))
            onProgress(DuplicateScanProgress(message: "Revisando \(target.label)...", fraction: frac))
        }

        // Stage 1: only sizes with at least 2 files can have duplicates
        let sizeBuckets = bySize.values.filter { $0.count >= 2 }
        guard !sizeBuckets.isEmpty else {
            onProgress(DuplicateScanProgress(message: "No se encontraron duplicados exactos.", fraction: 1.0))
            return []
        }

        // Stage 2: fast partial hash pre-filter for larger files
        onProgress(DuplicateScanProgress(message: "Pre-filtrando coincidencias...", fraction: 0.45))
        var candidatesForFullHash: [CandidateFile] = []

        for bucket in sizeBuckets {
            let fileSize = bucket[0].sizeBytes
            if fileSize <= Int64(partialHashSampleSize * 2) {
                candidatesForFullHash.append(contentsOf: bucket)
                continue
            }

            var byPartial: [String: [CandidateFile]] = [:]
            for file in bucket {
                if let partial = partialSHA256(for: file.url, fileSize: file.sizeBytes) {
                    byPartial[partial, default: []].append(file)
                }
            }
            for matched in byPartial.values where matched.count >= 2 {
                candidatesForFullHash.append(contentsOf: matched)
            }
        }

        guard !candidatesForFullHash.isEmpty else {
            onProgress(DuplicateScanProgress(message: "No se encontraron duplicados exactos.", fraction: 1.0))
            return []
        }

        // Stage 3: exact full SHA-256 hash
        var byFullHash: [String: [CandidateFile]] = [:]
        let totalToHash = candidatesForFullHash.count

        for (idx, file) in candidatesForFullHash.enumerated() {
            if let digest = fullSHA256(for: file.url) {
                byFullHash[digest, default: []].append(file)
            }

            if idx % 4 == 0 || idx == totalToHash - 1 {
                let frac = 0.50 + 0.48 * (Double(idx + 1) / Double(max(1, totalToHash)))
                onProgress(DuplicateScanProgress(
                    message: "Verificando hash SHA-256 (\(idx + 1)/\(totalToHash))...",
                    fraction: frac
                ))
            }
        }

        var groups: [DuplicateGroup] = []
        for (hash, files) in byFullHash where files.count >= 2 {
            // Double-check exact size consistency inside the hash group
            let ordered = files.sorted {
                let d1 = $0.modifiedDate ?? .distantFuture
                let d2 = $1.modifiedDate ?? .distantFuture
                if d1 != d2 { return d1 < d2 }
                return $0.stdPath < $1.stdPath
            }

            let items = ordered.map { f in
                DuplicateFileItem(
                    id: f.stdPath,
                    url: f.url,
                    name: f.url.lastPathComponent,
                    folderLabel: f.folderLabel,
                    sizeBytes: f.sizeBytes,
                    modifiedDate: f.modifiedDate,
                    isSelected: false
                )
            }

            groups.append(DuplicateGroup(
                id: hash,
                hash: hash,
                fileSizeBytes: ordered[0].sizeBytes,
                files: items
            ))
        }

        let sortedGroups = groups.sorted {
            if $0.reclaimableBytes != $1.reclaimableBytes {
                return $0.reclaimableBytes > $1.reclaimableBytes
            }
            return $0.fileSizeBytes > $1.fileSizeBytes
        }

        onProgress(DuplicateScanProgress(message: "Análisis SHA-256 completado.", fraction: 1.0))
        return sortedGroups
    }

    func moveToTrash(items: [DuplicateFileItem]) async -> (freedBytes: Int64, removedCount: Int, failures: [String]) {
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

    // MARK: - SHA-256 Helpers

    private func partialSHA256(for url: URL, fileSize: Int64) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }

        var hasher = SHA256()
        do {
            if let head = try handle.read(upToCount: partialHashSampleSize), !head.isEmpty {
                hasher.update(data: head)
            }
            let tailOffset = UInt64(max(0, fileSize - Int64(partialHashSampleSize)))
            try handle.seek(toOffset: tailOffset)
            if let tail = try handle.read(upToCount: partialHashSampleSize), !tail.isEmpty {
                hasher.update(data: tail)
            }
            return hexString(from: hasher.finalize())
        } catch {
            return nil
        }
    }

    private func fullSHA256(for url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }

        var hasher = SHA256()
        do {
            while true {
                let shouldBreak: Bool = try autoreleasepool {
                    guard let chunk = try handle.read(upToCount: chunkSize), !chunk.isEmpty else {
                        return true
                    }
                    hasher.update(data: chunk)
                    return false
                }
                if shouldBreak { break }
            }
            return hexString(from: hasher.finalize())
        } catch {
            return nil
        }
    }

    private func hexString(from digest: SHA256.Digest) -> String {
        digest.map { String(format: "%02x", $0) }.joined()
    }
}
