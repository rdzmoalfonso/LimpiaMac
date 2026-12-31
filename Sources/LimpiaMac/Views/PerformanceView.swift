import SwiftUI
import AppKit

struct PerformanceView: View {
    @EnvironmentObject private var viewModel: AppViewModel
    @State private var selectedTab: PerformanceTab = .launchAgents
    @State private var processSort: ProcessSort = .cpu
    @State private var processToTerminate: ProcessUsageItem?
    @AppStorage("limpiamac.processRefreshIntervalSeconds") private var refreshIntervalSeconds: Int = ProcessRefreshInterval.threeSeconds.rawValue

    private enum PerformanceTab: String, CaseIterable, Identifiable {
        case launchAgents = "Inicio"
        case processes = "Procesos"
        case maintenance = "Mantenimiento"
        var id: String { rawValue }
    }

    private enum ProcessSort: String, CaseIterable, Identifiable {
        case cpu = "CPU"
        case ram = "RAM"
        case name = "A-Z"
        var id: String { rawValue }
    }

    private enum ProcessRefreshInterval: Int, CaseIterable, Identifiable {
        case paused = 0
        case twoSeconds = 2
        case threeSeconds = 3
        case fiveSeconds = 5
        case tenSeconds = 10

        var id: Int { rawValue }

        var shortLabel: String {
            self == .paused ? "Pausado" : "\(rawValue) s"
        }

        var menuLabel: String {
            self == .paused ? "Pausar actualización" : "Cada \(rawValue) segundos"
        }
    }

    private var activeRefreshInterval: ProcessRefreshInterval {
        ProcessRefreshInterval(rawValue: refreshIntervalSeconds) ?? .threeSeconds
    }

    private struct ProcessPollingKey: Equatable {
        let isProcessesTab: Bool
        let intervalSeconds: Int
        let isAlertOpen: Bool
    }

    private var sortedProcesses: [ProcessUsageItem] {
        switch processSort {
        case .cpu:
            return viewModel.topProcesses.sorted {
                if $0.cpuPercent != $1.cpuPercent { return $0.cpuPercent > $1.cpuPercent }
                return $0.memoryBytes > $1.memoryBytes
            }
        case .ram:
            return viewModel.topProcesses.sorted {
                if $0.memoryBytes != $1.memoryBytes { return $0.memoryBytes > $1.memoryBytes }
                return $0.cpuPercent > $1.cpuPercent
            }
        case .name:
            return viewModel.topProcesses.sorted {
                let cmp = $0.name.localizedCaseInsensitiveCompare($1.name)
                if cmp != .orderedSame { return cmp == .orderedAscending }
                return $0.pid < $1.pid
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 16) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(LinearGradient(
                            colors: [Color(red: 0.16, green: 0.72, blue: 0.98), Color(red: 0.34, green: 0.42, blue: 0.98)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ))
                        .frame(width: 56, height: 56)
                        .shadow(color: Color(red: 0.22, green: 0.56, blue: 0.98).opacity(0.45), radius: 10, y: 4)
                    Image(systemName: "speedometer")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundColor(.white)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("Rendimiento y Mantenimiento")
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundColor(AppTheme.primaryText)
                    Text("Controla tus agentes de inicio, vigila procesos pesados y ejecuta tareas rápidas de macOS.")
                        .font(.system(size: 12.5))
                        .foregroundColor(AppTheme.mutedText)
                }

                Spacer()

                if selectedTab == .launchAgents {
                    Button {
                        viewModel.refreshLaunchAgents()
                    } label: {
                        Label("Actualizar", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(SecondaryGlassButtonStyle())
                    .disabled(viewModel.isLoadingLaunchAgents)
                } else if selectedTab == .processes {
                    Button {
                        viewModel.refreshTopProcesses()
                    } label: {
                        Label("Actualizar", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(SecondaryGlassButtonStyle())
                    .disabled(viewModel.isLoadingProcesses)
                }
            }
            .padding(.horizontal, 28)
            .padding(.top, 34)
            .padding(.bottom, 16)

            // Tab bar
            HStack(spacing: 12) {
                Picker("Sección", selection: $selectedTab) {
                    ForEach(PerformanceTab.allCases) { tab in
                        Text(tab.rawValue).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 340)

                Spacer()

                if selectedTab == .processes {
                    HStack(spacing: 14) {
                        Menu {
                            ForEach(ProcessRefreshInterval.allCases) { option in
                                Button {
                                    refreshIntervalSeconds = option.rawValue
                                } label: {
                                    if activeRefreshInterval == option {
                                        Label(option.menuLabel, systemImage: "checkmark")
                                    } else {
                                        Text(option.menuLabel)
                                    }
                                }
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(activeRefreshInterval == .paused
                                          ? AppTheme.mutedText.opacity(0.6)
                                          : Color(red: 0.20, green: 0.86, blue: 0.66))
                                    .frame(width: 7, height: 7)
                                Text(activeRefreshInterval == .paused ? "Pausado" : "Auto · \(activeRefreshInterval.shortLabel)")
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundColor(AppTheme.primaryText)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(AppTheme.subtleSurface)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(AppTheme.cardBorder, lineWidth: 1)
                            )
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                        .help("Cambiar frecuencia de actualización automática")

                        HStack(spacing: 8) {
                            Text("Ordenar:")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundColor(AppTheme.mutedText)
                            Picker("Ordenar", selection: $processSort) {
                                ForEach(ProcessSort.allCases) { mode in
                                    Text(mode.rawValue).tag(mode)
                                }
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                            .frame(width: 174)
                        }
                    }
                }
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 12)

            Divider().overlay(AppTheme.dividerColor)

            // Active Tab Content
            switch selectedTab {
            case .launchAgents:
                launchAgentsContent
            case .processes:
                processesContent
            case .maintenance:
                maintenanceContent
            }
        }
        .onAppear {
            if !viewModel.launchAgentsLoadedOnce {
                viewModel.refreshLaunchAgents()
            }
            if viewModel.topProcesses.isEmpty {
                viewModel.refreshTopProcesses()
            }
        }
        .task(id: ProcessPollingKey(
            isProcessesTab: selectedTab == .processes,
            intervalSeconds: activeRefreshInterval.rawValue,
            isAlertOpen: processToTerminate != nil
        )) {
            let interval = activeRefreshInterval.rawValue
            guard selectedTab == .processes,
                  processToTerminate == nil,
                  interval > 0 else { return }

            viewModel.refreshTopProcesses(silent: !viewModel.topProcesses.isEmpty)
            let nanoseconds = UInt64(interval) * 1_000_000_000

            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: nanoseconds)
                guard !Task.isCancelled else { break }
                viewModel.refreshTopProcesses(silent: true)
            }
        }
        .alert(
            "¿Cerrar proceso «\(processToTerminate?.name ?? "")»?",
            isPresented: Binding(
                get: { processToTerminate != nil },
                set: { if !$0 { processToTerminate = nil } }
            )
        ) {
            Button("Cancelar", role: .cancel) {
                processToTerminate = nil
            }
            Button("Cerrar normalmente", role: .destructive) {
                if let proc = processToTerminate {
                    viewModel.terminateProcess(proc, force: false)
                }
                processToTerminate = nil
            }
            Button("Forzar cierre", role: .destructive) {
                if let proc = processToTerminate {
                    viewModel.terminateProcess(proc, force: true)
                }
                processToTerminate = nil
            }
        } message: {
            Text("Cerrar un proceso abruptamente puede hacer que pierdas cambios sin guardar. PID: \(processToTerminate?.pid ?? 0).")
        }
    }

    // MARK: - LaunchAgents Tab

    @ViewBuilder
    private var launchAgentsContent: some View {
        VStack(spacing: 0) {
            if let msg = viewModel.launchAgentMessage {
                statusBanner(message: msg, isError: viewModel.launchAgentHadError)
                    .padding(.horizontal, 28)
                    .padding(.top, 12)
            }

            if viewModel.isLoadingLaunchAgents && viewModel.launchAgents.isEmpty {
                VStack(spacing: 12) {
                    Spacer()
                    ProgressView().scaleEffect(1.15)
                    Text("Leyendo ~/Library/LaunchAgents...")
                        .font(.system(size: 13.5, weight: .medium, design: .rounded))
                        .foregroundColor(AppTheme.mutedText)
                    Spacer()
                }
            } else if viewModel.launchAgents.isEmpty {
                VStack(spacing: 10) {
                    Spacer()
                    Image(systemName: "bolt.shield.fill")
                        .font(.system(size: 44))
                        .foregroundStyle(AppTheme.successGradient)
                    Text("Sin agentes de inicio de usuario")
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundColor(AppTheme.primaryText)
                    Text("No se encontraron archivos .plist en ~/Library/LaunchAgents.")
                        .font(.system(size: 12.5))
                        .foregroundColor(AppTheme.mutedText)
                    Spacer()
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(viewModel.launchAgents) { agent in
                            launchAgentRow(agent)
                        }
                    }
                    .padding(.horizontal, 28)
                    .padding(.vertical, 14)
                }
            }
        }
    }

    private func launchAgentRow(_ agent: LaunchAgentItem) -> some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(agent.isEnabled
                          ? Color(red: 0.22, green: 0.70, blue: 0.98).opacity(0.22)
                          : Color.white.opacity(0.06))
                    .frame(width: 36, height: 36)
                Image(systemName: agent.isEnabled ? "bolt.fill" : "pause.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(agent.isEnabled ? Color(red: 0.36, green: 0.80, blue: 1.0) : .white.opacity(0.45))
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(agent.label)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundColor(agent.isEnabled ? .white : .white.opacity(0.65))
                        .lineLimit(1)

                    if agent.runAtLoad {
                        tagPill("Al iniciar", color: Color(red: 0.26, green: 0.78, blue: 0.98))
                    }
                    if agent.keepAlive {
                        tagPill("Persistente", color: Color(red: 0.98, green: 0.64, blue: 0.24))
                    }
                    if !agent.isEnabled {
                        tagPill("Desactivado", color: Color.white.opacity(0.5))
                    }
                }

                Text(agent.programDescription)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundColor(AppTheme.mutedText)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer()

            Button {
                NSWorkspace.shared.activateFileViewerSelecting([agent.plistURL])
            } label: {
                Image(systemName: "magnifyingglass.circle")
                    .font(.system(size: 16))
                    .foregroundColor(AppTheme.mutedText)
            }
            .buttonStyle(.plain)
            .help("Mostrar archivo .plist en Finder")

            Toggle("", isOn: Binding(
                get: { agent.isEnabled },
                set: { _ in viewModel.toggleLaunchAgent(id: agent.id) }
            ))
            .toggleStyle(.switch)
            .labelsHidden()
        }
        .glassCard(cornerRadius: 12, padding: 12)
    }

    // MARK: - Processes Tab

    @ViewBuilder
    private var processesContent: some View {
        VStack(spacing: 0) {
            // Compact system summary strip
            HStack(spacing: 12) {
                metricCard(
                    title: "CPU Total",
                    value: String(format: "%.1f%%", viewModel.systemMetrics.cpuUsagePercent),
                    icon: "cpu",
                    color: Color(red: 0.96, green: 0.38, blue: 0.64)
                )
                metricCard(
                    title: "Memoria RAM",
                    value: "\(ByteFormat.string(from: viewModel.systemMetrics.memoryUsedBytes)) / \(ByteFormat.string(from: viewModel.systemMetrics.memoryTotalBytes))",
                    icon: "memorychip",
                    color: Color(red: 0.28, green: 0.78, blue: 0.98)
                )
                metricCard(
                    title: "Disco Libre",
                    value: ByteFormat.string(from: viewModel.systemMetrics.diskFreeBytes),
                    icon: "internaldrive.fill",
                    color: Color(red: 0.20, green: 0.86, blue: 0.66)
                )
            }
            .padding(.horizontal, 28)
            .padding(.top, 14)

            if let msg = viewModel.processMessage {
                statusBanner(message: msg, isError: viewModel.processHadError)
                    .padding(.horizontal, 28)
                    .padding(.top, 10)
            }

            if viewModel.isLoadingProcesses && viewModel.topProcesses.isEmpty {
                VStack(spacing: 12) {
                    Spacer()
                    ProgressView().scaleEffect(1.15)
                    Text("Consultando procesos activos...")
                        .font(.system(size: 13.5, weight: .medium, design: .rounded))
                        .foregroundColor(AppTheme.mutedText)
                    Spacer()
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: 7) {
                        ForEach(sortedProcesses) { proc in
                            processRow(proc)
                        }
                    }
                    .padding(.horizontal, 28)
                    .padding(.vertical, 14)
                }
            }
        }
    }

    private func metricCard(title: String, value: String, icon: String, color: Color) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(color)
                .frame(width: 28, height: 28)
                .background(Circle().fill(color.opacity(0.16)))

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(AppTheme.mutedText)
                Text(value)
                    .font(.system(size: 12.5, weight: .bold, design: .rounded))
                    .foregroundColor(AppTheme.primaryText)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .glassCard(cornerRadius: 12, padding: 10)
    }

    private func processRow(_ proc: ProcessUsageItem) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(proc.name)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundColor(AppTheme.primaryText)
                        .lineLimit(1)
                    Text("PID \(proc.pid)")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(AppTheme.mutedText)
                }
                Text(proc.command)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(AppTheme.mutedText)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 1) {
                Text(String(format: "%.1f%%", proc.cpuPercent))
                    .font(.system(size: 12.5, weight: .bold, design: .rounded))
                    .foregroundColor(proc.cpuPercent >= 20 ? Color(red: 1.0, green: 0.48, blue: 0.42) : .white)
                Text("CPU")
                    .font(.system(size: 9.5))
                    .foregroundColor(AppTheme.mutedText)
            }
            .frame(width: 58, alignment: .trailing)

            VStack(alignment: .trailing, spacing: 1) {
                Text(ByteFormat.string(from: proc.memoryBytes))
                    .font(.system(size: 12.5, weight: .bold, design: .rounded))
                    .foregroundColor(AppTheme.primaryText)
                Text("RAM")
                    .font(.system(size: 9.5))
                    .foregroundColor(AppTheme.mutedText)
            }
            .frame(width: 78, alignment: .trailing)

            Button {
                processToTerminate = proc
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 16))
                    .foregroundColor(AppTheme.mutedText)
            }
            .buttonStyle(.plain)
            .help("Cerrar proceso")
        }
        .glassCard(cornerRadius: 11, padding: 10)
    }

    // MARK: - Maintenance Tab

    private var maintenanceContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Ejecuta tareas nativas de mantenimiento de macOS sin abrir la Terminal.")
                    .font(.system(size: 12.5))
                    .foregroundColor(AppTheme.mutedText)
                    .padding(.bottom, 4)

                ForEach(MaintenanceTaskKind.allCases) { task in
                    maintenanceCard(task)
                }
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 16)
        }
    }

    private func maintenanceCard(_ task: MaintenanceTaskKind) -> some View {
        let isRunning = viewModel.runningMaintenanceTasks.contains(task)
        let result = viewModel.maintenanceResults[task]

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(LinearGradient(
                            colors: [Color(red: 0.16, green: 0.72, blue: 0.98).opacity(0.32), Color(red: 0.42, green: 0.36, blue: 0.98).opacity(0.32)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ))
                        .frame(width: 44, height: 44)
                    Image(systemName: task.iconName)
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundColor(.white)
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text(task.title)
                            .font(.system(size: 14.5, weight: .bold, design: .rounded))
                            .foregroundColor(AppTheme.primaryText)
                        if task.requiresAdmin {
                            tagPill("Requiere admin", color: Color(red: 1.0, green: 0.72, blue: 0.24))
                        }
                    }
                    Text(task.subtitle)
                        .font(.system(size: 12))
                        .foregroundColor(AppTheme.mutedText)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer()

                Button {
                    viewModel.runMaintenanceTask(task)
                } label: {
                    if isRunning {
                        ProgressView()
                            .controlSize(.small)
                            .frame(width: 72)
                    } else {
                        Text("Ejecutar")
                            .frame(width: 72)
                    }
                }
                .buttonStyle(SecondaryGlassButtonStyle())
                .disabled(isRunning)
            }

            if let result = result {
                HStack(spacing: 8) {
                    Image(systemName: result.success ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .font(.system(size: 12))
                        .foregroundColor(result.success ? Color(red: 0.22, green: 0.88, blue: 0.62) : Color(red: 1.0, green: 0.56, blue: 0.34))
                    Text(result.message)
                        .font(.system(size: 11.5))
                        .foregroundColor(AppTheme.primaryText.opacity(0.88))
                    Spacer()
                }
                .padding(.top, 2)
            }
        }
        .glassCard(cornerRadius: 14, padding: 14)
    }

    // MARK: - Helpers

    private func tagPill(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundColor(color)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(color.opacity(0.18)))
    }

    private func statusBanner(message: String, isError: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundColor(isError ? Color(red: 1.0, green: 0.52, blue: 0.38) : Color(red: 0.22, green: 0.88, blue: 0.62))
            Text(message)
                .font(.system(size: 12))
                .foregroundColor(AppTheme.primaryText)
            Spacer()
        }
        .glassCard(cornerRadius: 12, padding: 10)
    }
}
