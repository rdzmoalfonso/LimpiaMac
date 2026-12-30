import Foundation
import Darwin

actor PerformanceService {
    private let fm = FileManager.default

    // MARK: - LaunchAgents (User Login Items)

    func scanLaunchAgents() -> [LaunchAgentItem] {
        let home = fm.homeDirectoryForCurrentUser
        let agentsDir = home.appendingPathComponent("Library/LaunchAgents", isDirectory: true)
        guard fm.fileExists(atPath: agentsDir.path),
              let contents = try? fm.contentsOfDirectory(
                at: agentsDir,
                includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey],
                options: [.skipsHiddenFiles]
              ) else {
            return []
        }

        var items: [LaunchAgentItem] = []

        for url in contents {
            let name = url.lastPathComponent
            let isEnabled: Bool
            if name.hasSuffix(".plist") {
                isEnabled = true
            } else if name.hasSuffix(".plist.disabled") {
                isEnabled = false
            } else {
                continue
            }

            let dict = readPlist(at: url)
            let fallbackLabel = name
                .replacingOccurrences(of: ".plist.disabled", with: "")
                .replacingOccurrences(of: ".plist", with: "")
            let label = (dict["Label"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedLabel = (label?.isEmpty == false) ? label! : fallbackLabel

            let program: String
            if let prog = dict["Program"] as? String, !prog.isEmpty {
                program = prog
            } else if let args = dict["ProgramArguments"] as? [String], let first = args.first, !first.isEmpty {
                program = first
            } else {
                program = url.path
            }

            let runAtLoad = (dict["RunAtLoad"] as? Bool) ?? false
            let keepAlive: Bool
            if let ka = dict["KeepAlive"] as? Bool {
                keepAlive = ka
            } else if dict["KeepAlive"] != nil {
                keepAlive = true
            } else {
                keepAlive = false
            }

            items.append(LaunchAgentItem(
                id: url.standardizedFileURL.path,
                label: resolvedLabel,
                programDescription: program,
                plistURL: url,
                runAtLoad: runAtLoad,
                keepAlive: keepAlive,
                isEnabled: isEnabled
            ))
        }

        return items.sorted {
            if $0.isEnabled != $1.isEnabled { return $0.isEnabled && !$1.isEnabled }
            return $0.label.localizedCaseInsensitiveCompare($1.label) == .orderedAscending
        }
    }

    func toggleLaunchAgent(_ item: LaunchAgentItem) -> (updated: LaunchAgentItem?, errorMessage: String?) {
        let currentURL = item.plistURL
        guard fm.fileExists(atPath: currentURL.path) else {
            return (nil, "No se encontró el archivo del agente en \(currentURL.lastPathComponent).")
        }

        let uid = getuid()
        let dir = currentURL.deletingLastPathComponent()

        if item.isEnabled {
            // Unload from launchd first (ignore errors if it wasn't currently running)
            _ = runCommand(
                executable: "/bin/launchctl",
                arguments: ["bootout", "gui/\(uid)", currentURL.path]
            )
            let targetURL = dir.appendingPathComponent(currentURL.lastPathComponent + ".disabled")
            do {
                if fm.fileExists(atPath: targetURL.path) {
                    try fm.removeItem(at: targetURL)
                }
                try fm.moveItem(at: currentURL, to: targetURL)
                let updated = LaunchAgentItem(
                    id: targetURL.standardizedFileURL.path,
                    label: item.label,
                    programDescription: item.programDescription,
                    plistURL: targetURL,
                    runAtLoad: item.runAtLoad,
                    keepAlive: item.keepAlive,
                    isEnabled: false
                )
                return (updated, nil)
            } catch {
                return (nil, "No se pudo desactivar \(item.label): \(error.localizedDescription)")
            }
        } else {
            let fileName = currentURL.lastPathComponent
            let restoredName = fileName.hasSuffix(".disabled")
                ? String(fileName.dropLast(".disabled".count))
                : fileName
            let targetURL = dir.appendingPathComponent(restoredName)
            do {
                if fm.fileExists(atPath: targetURL.path) {
                    try fm.removeItem(at: targetURL)
                }
                try fm.moveItem(at: currentURL, to: targetURL)
                let loadResult = runCommand(
                    executable: "/bin/launchctl",
                    arguments: ["bootstrap", "gui/\(uid)", targetURL.path]
                )
                let updated = LaunchAgentItem(
                    id: targetURL.standardizedFileURL.path,
                    label: item.label,
                    programDescription: item.programDescription,
                    plistURL: targetURL,
                    runAtLoad: item.runAtLoad,
                    keepAlive: item.keepAlive,
                    isEnabled: true
                )
                if loadResult.exitCode != 0 {
                    // Still enabled for next login; notify softly
                    return (updated, "Activado para el próximo inicio de sesión (launchctl: \(loadResult.stderr.isEmpty ? "no cargado aún" : loadResult.stderr)).")
                }
                return (updated, nil)
            } catch {
                return (nil, "No se pudo activar \(item.label): \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Top Processes

    func sampleTopProcesses(limit: Int = 35) -> [ProcessUsageItem] {
        let result = runCommand(
            executable: "/bin/ps",
            arguments: ["-axo", "pid=,pcpu=,pmem=,rss=,comm="]
        )
        guard result.exitCode == 0 else { return [] }

        var processes: [ProcessUsageItem] = []
        let lines = result.stdout.split(separator: "\n", omittingEmptySubsequences: true)

        for rawLine in lines {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            let parts = line.split(separator: " ", maxSplits: 4, omittingEmptySubsequences: true)
            guard parts.count == 5,
                  let pid = Int32(parts[0]),
                  let cpu = Double(parts[1]),
                  let memPct = Double(parts[2]),
                  let rssKB = Int64(parts[3]) else {
                continue
            }

            let command = String(parts[4]).trimmingCharacters(in: .whitespaces)
            let name = URL(fileURLWithPath: command).lastPathComponent
            let displayName = name.isEmpty ? command : name
            let memBytes = rssKB * 1024

            processes.append(ProcessUsageItem(
                id: pid,
                pid: pid,
                name: displayName,
                cpuPercent: cpu,
                memoryBytes: memBytes,
                memoryPercent: memPct,
                command: command
            ))
        }

        // Keep top consumers by combined CPU/memory impact, then let the UI sort as chosen
        let sorted = processes.sorted {
            if $0.cpuPercent != $1.cpuPercent { return $0.cpuPercent > $1.cpuPercent }
            return $0.memoryBytes > $1.memoryBytes
        }
        return Array(sorted.prefix(max(1, limit)))
    }

    func terminateProcess(pid: Int32, force: Bool = false) -> (success: Bool, message: String) {
        let myPID = getpid()
        if pid <= 1 || pid == myPID {
            return (false, "Por seguridad, no se permite finalizar este proceso.")
        }

        let sig: Int32 = force ? SIGKILL : SIGTERM
        let rc = kill(pid, sig)
        if rc == 0 {
            return (true, force ? "Se forzó el cierre del proceso (PID \(pid))." : "Se solicitó el cierre del proceso (PID \(pid)).")
        }

        let errCode = errno
        let reason: String
        switch errCode {
        case EPERM:
            reason = "No tienes permisos suficientes para cerrar este proceso."
        case ESRCH:
            reason = "El proceso ya no está en ejecución."
        default:
            reason = String(cString: strerror(errCode))
        }
        return (false, reason)
    }

    // MARK: - Quick Maintenance Tasks

    func runMaintenanceTask(_ kind: MaintenanceTaskKind) -> MaintenanceTaskResult {
        switch kind {
        case .flushDNS:
            let cmd = "/usr/bin/dscacheutil -flushcache && /usr/bin/killall -HUP mDNSResponder"
            let res = runPrivilegedShell(cmd)
            return MaintenanceTaskResult(
                id: kind.rawValue,
                success: res.success,
                message: res.success
                    ? "Caché DNS vaciada correctamente."
                    : (res.errorMessage ?? "No se pudo vaciar la caché DNS."),
                timestamp: Date()
            )

        case .rebuildLaunchServices:
            let lsregister = "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
            let res = runCommand(
                executable: lsregister,
                arguments: ["-kill", "-r", "-domain", "local", "-domain", "system", "-domain", "user"]
            )
            let ok = res.exitCode == 0
            return MaintenanceTaskResult(
                id: kind.rawValue,
                success: ok,
                message: ok
                    ? "Launch Services reconstruido correctamente."
                    : (res.stderr.isEmpty ? "Error al reconstruir Launch Services (código \(res.exitCode))." : res.stderr),
                timestamp: Date()
            )

        case .resetQuickLook:
            let r1 = runCommand(executable: "/usr/bin/qlmanage", arguments: ["-r", "cache"])
            let r2 = runCommand(executable: "/usr/bin/qlmanage", arguments: ["-r"])
            let ok = r1.exitCode == 0 && r2.exitCode == 0
            return MaintenanceTaskResult(
                id: kind.rawValue,
                success: ok,
                message: ok
                    ? "Caché de Quick Look reiniciada correctamente."
                    : "Se ejecutó con avisos: \(r1.stderr.isEmpty ? r2.stderr : r1.stderr)",
                timestamp: Date()
            )
        }
    }

    // MARK: - Helpers

    private func readPlist(at url: URL) -> [String: Any] {
        guard let data = try? Data(contentsOf: url),
              let dict = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any] else {
            return [:]
        }
        return dict
    }

    private func runCommand(executable: String, arguments: [String]) -> (exitCode: Int32, stdout: String, stderr: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments

        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe

        do {
            try process.run()
            let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
            let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            let stdout = String(data: outData, encoding: .utf8) ?? ""
            let stderr = String(data: errData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return (process.terminationStatus, stdout, stderr)
        } catch {
            return (-1, "", error.localizedDescription)
        }
    }

    private func appleScriptStringEscape(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }

    private func runPrivilegedShell(_ command: String) -> (success: Bool, errorMessage: String?) {
        let scriptSource = "do shell script \"\(appleScriptStringEscape(command))\" with administrator privileges"
        let res = runCommand(executable: "/usr/bin/osascript", arguments: ["-e", scriptSource])
        if res.exitCode == 0 {
            return (true, nil)
        }
        if res.stderr.contains("-128") {
            return (false, "Autenticación cancelada por el usuario.")
        }
        return (false, res.stderr.isEmpty ? "No se pudieron obtener permisos de administrador." : res.stderr)
    }
}
