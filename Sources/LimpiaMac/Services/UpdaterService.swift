import Foundation
import AppKit

struct AppUpdateInfo: Identifiable, Equatable, Sendable {
    let id: String
    let tagName: String
    let title: String
    let releaseNotes: String
    let pageURL: URL
    let zipAssetURL: URL?
    let zipAssetAPIURL: URL?
}

enum UpdateCheckOutcome: Sendable {
    case upToDate(currentLabel: String)
    case updateAvailable(AppUpdateInfo)
    case failed(String)
}

actor UpdaterService {
    private let latestReleaseURL = URL(string: "https://api.github.com/repos/rdzmoalfonso/LimpiaMac/releases/latest")!
    private let fm = FileManager.default

    private struct GitHubRelease: Decodable {
        let tag_name: String
        let name: String?
        let body: String?
        let html_url: String
        let assets: [GitHubAsset]
    }

    private struct GitHubAsset: Decodable {
        let name: String
        let url: String?
        let browser_download_url: String
    }

    nonisolated static var currentVersionString: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0.0"
    }

    nonisolated static var currentBuildString: String {
        (Bundle.main.infoDictionary?["CFBundleVersion"] as? String) ?? "1"
    }

    nonisolated static var currentDisplayLabel: String {
        "v\(currentVersionString) (build \(currentBuildString))"
    }

    func checkForUpdates(token: String? = nil) async -> UpdateCheckOutcome {
        var request = URLRequest(url: latestReleaseURL)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("LimpiaMac/\(Self.currentVersionString)", forHTTPHeaderField: "User-Agent")
        let cleanToken = token?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !cleanToken.isEmpty {
            request.setValue("Bearer \(cleanToken)", forHTTPHeaderField: "Authorization")
        }
        request.timeoutInterval = 12

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                return .failed("Respuesta inválida del servidor de GitHub.")
            }
            if http.statusCode == 404 {
                if cleanToken.isEmpty {
                    return .failed("El repositorio es privado (HTTP 404). Agrega un token de lectura de GitHub abajo o haz público el repositorio.")
                } else {
                    return .failed("No se encontró el release (HTTP 404). Revisa que el token tenga permiso «Contents: Read» sobre rdzmoalfonso/LimpiaMac.")
                }
            }
            if http.statusCode == 401 || http.statusCode == 403 {
                return .failed("Token de GitHub inválido o sin permisos (HTTP \(http.statusCode)).")
            }
            guard (200...299).contains(http.statusCode) else {
                return .failed("No se pudo comprobar actualizaciones (HTTP \(http.statusCode)).")
            }

            let release = try JSONDecoder().decode(GitHubRelease.self, from: data)
            guard let pageURL = URL(string: release.html_url) else {
                return .failed("URL de release inválida.")
            }

            if isRemoteNewer(
                remoteTag: release.tag_name,
                localVersion: Self.currentVersionString,
                localBuild: Self.currentBuildString
            ) {
                let zipAsset = release.assets.first(where: { $0.name.lowercased().hasSuffix(".zip") })
                let zipURL = zipAsset.flatMap { URL(string: $0.browser_download_url) }
                let zipAPIURL = zipAsset.flatMap { $0.url }.flatMap { URL(string: $0) }

                let info = AppUpdateInfo(
                    id: release.tag_name,
                    tagName: release.tag_name,
                    title: (release.name?.isEmpty == false) ? release.name! : release.tag_name,
                    releaseNotes: (release.body ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                    pageURL: pageURL,
                    zipAssetURL: zipURL,
                    zipAssetAPIURL: zipAPIURL
                )
                return .updateAvailable(info)
            }

            return .upToDate(currentLabel: Self.currentDisplayLabel)
        } catch {
            return .failed("Error al buscar actualizaciones: \(error.localizedDescription)")
        }
    }

    func downloadAndPrepareUpdate(update: AppUpdateInfo, token: String? = nil) async -> Result<(appURL: URL, tempRoot: URL), UpdaterError> {
        let cleanToken = token?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let targetURL: URL?
        if !cleanToken.isEmpty, let apiURL = update.zipAssetAPIURL {
            targetURL = apiURL
        } else {
            targetURL = update.zipAssetURL
        }
        guard let downloadTarget = targetURL else {
            return .failure(UpdaterError(message: "Este release no contiene un archivo .zip descargable."))
        }

        let tempRoot = fm.temporaryDirectory.appendingPathComponent("LimpiaMacUpdate-\(UUID().uuidString)", isDirectory: true)
        let zipDest = tempRoot.appendingPathComponent("LimpiaMac-Universal.zip")
        let extractDir = tempRoot.appendingPathComponent("extracted", isDirectory: true)

        do {
            try fm.createDirectory(at: extractDir, withIntermediateDirectories: true)

            var request = URLRequest(url: downloadTarget)
            request.setValue("LimpiaMac/\(Self.currentVersionString)", forHTTPHeaderField: "User-Agent")
            if !cleanToken.isEmpty {
                request.setValue("Bearer \(cleanToken)", forHTTPHeaderField: "Authorization")
                request.setValue("application/octet-stream", forHTTPHeaderField: "Accept")
            }
            request.timeoutInterval = 120

            let (downloadedURL, response) = try await URLSession.shared.download(for: request)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                try? fm.removeItem(at: tempRoot)
                return .failure(UpdaterError(message: "Error descargando la actualización (HTTP \(http.statusCode))."))
            }

            if fm.fileExists(atPath: zipDest.path) {
                try fm.removeItem(at: zipDest)
            }
            try fm.moveItem(at: downloadedURL, to: zipDest)

            // Unzip with ditto to preserve symlinks, permissions, and code signatures
            let unzip = runCommand(executable: "/usr/bin/ditto", arguments: ["-x", "-k", zipDest.path, extractDir.path])
            guard unzip.exitCode == 0 else {
                try? fm.removeItem(at: tempRoot)
                return .failure(UpdaterError(message: "No se pudo descomprimir la actualización: \(unzip.stderr)"))
            }

            let newAppURL = extractDir.appendingPathComponent("LimpiaMac.app", isDirectory: true)
            guard fm.fileExists(atPath: newAppURL.path) else {
                try? fm.removeItem(at: tempRoot)
                return .failure(UpdaterError(message: "El paquete descargado no contiene LimpiaMac.app."))
            }

            // Remove quarantine flag before verifying/launching
            _ = runCommand(executable: "/usr/bin/xattr", arguments: ["-cr", newAppURL.path])

            // Verify signature integrity
            let verify = runCommand(executable: "/usr/bin/codesign", arguments: ["--verify", "--deep", "--strict", newAppURL.path])
            guard verify.exitCode == 0 else {
                try? fm.removeItem(at: tempRoot)
                return .failure(UpdaterError(message: "La verificación de firma falló. Actualización cancelada por seguridad."))
            }

            return .success((appURL: newAppURL, tempRoot: tempRoot))
        } catch {
            try? fm.removeItem(at: tempRoot)
            return .failure(UpdaterError(message: "No se pudo preparar la actualización: \(error.localizedDescription)"))
        }
    }

    nonisolated static func scheduleReplaceAndRelaunch(newAppURL: URL, tempRoot: URL) -> Bool {
        let currentAppURL = Bundle.main.bundleURL.standardizedFileURL
        let homeApps = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Applications", isDirectory: true)
            .standardizedFileURL.path
        let currentPath = currentAppURL.path

        guard currentPath.hasPrefix("/Applications/") || currentPath.hasPrefix(homeApps + "/") else {
            return false
        }

        let pid = ProcessInfo.processInfo.processIdentifier
        let scriptPath = tempRoot.appendingPathComponent("install_update.sh")

        func shQuote(_ s: String) -> String {
            "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
        }

        let script = """
        #!/bin/sh
        PID=\(pid)
        OLD=\(shQuote(currentPath))
        NEW=\(shQuote(newAppURL.path))
        TMP=\(shQuote(tempRoot.path))

        while kill -0 "$PID" 2>/dev/null; do
          sleep 0.2
        done

        if rm -rf "$OLD" 2>/dev/null && mv "$NEW" "$OLD" 2>/dev/null; then
          /usr/bin/xattr -cr "$OLD" 2>/dev/null || true
          open "$OLD"
        else
          osascript -e "do shell script \\"rm -rf '$OLD' && mv '$NEW' '$OLD' && /usr/bin/xattr -cr '$OLD'\\" with administrator privileges" && open "$OLD"
        fi
        rm -rf "$TMP"
        """

        do {
            try script.write(to: scriptPath, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptPath.path)

            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/sh")
            process.arguments = [scriptPath.path]
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            try process.run()
            return true
        } catch {
            return false
        }
    }

    // MARK: - Helpers

    private func isRemoteNewer(remoteTag: String, localVersion: String, localBuild: String) -> Bool {
        let remoteNums = parseVersionComponents(remoteTag)
        let localNums = parseVersionComponents(localVersion)
        let localBuildNum = Int(localBuild) ?? 0

        guard remoteNums.count >= 2, localNums.count >= 2 else {
            return remoteTag.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "v")) != localVersion
        }

        // Compare major and minor first
        if remoteNums[0] != localNums[0] { return remoteNums[0] > localNums[0] }
        if remoteNums[1] != localNums[1] { return remoteNums[1] > localNums[1] }

        // For same major.minor, CI tags follow vMAJOR.MINOR.<run_number>
        let remotePatch = remoteNums.count >= 3 ? remoteNums[2] : 0
        if localBuildNum > 0 {
            return remotePatch > localBuildNum
        }
        let localPatch = localNums.count >= 3 ? localNums[2] : 0
        return remotePatch > localPatch
    }

    private func parseVersionComponents(_ raw: String) -> [Int] {
        let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .trimmingCharacters(in: CharacterSet(charactersIn: "v"))
        return cleaned.split(separator: ".").compactMap { Int($0) }
    }

    private func runCommand(executable: String, arguments: [String]) -> (exitCode: Int32, stderr: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let errPipe = Pipe()
        process.standardOutput = FileHandle.nullDevice
        process.standardError = errPipe
        do {
            try process.run()
            let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            let stderr = String(data: errData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return (process.terminationStatus, stderr)
        } catch {
            return (-1, error.localizedDescription)
        }
    }
}

struct UpdaterError: Error, Sendable {
    let message: String
}
