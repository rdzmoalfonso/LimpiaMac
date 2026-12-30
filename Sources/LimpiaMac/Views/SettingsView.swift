import SwiftUI
import AppKit

struct SettingsView: View {
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var viewModel: AppViewModel
    @State private var newExclusionPath: String = ""

    private let dateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateStyle = .medium
        df.timeStyle = .short
        df.locale = Locale(identifier: "es_MX")
        return df
    }()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Ajustes y Seguridad")
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                    Text("Configura cómo LimpiaMac protege tus archivos y revisa tu historial.")
                        .font(.system(size: 13))
                        .foregroundColor(AppTheme.mutedText)
                }
                .padding(.top, 18)

                // Actualizaciones (v1.3)
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Label("Actualizaciones", systemImage: "arrow.down.circle.fill")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundColor(.white)
                        Spacer()
                        Text(UpdaterService.currentDisplayLabel)
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundColor(.white.opacity(0.75))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(Color.white.opacity(0.08)))
                    }

                    Toggle(isOn: $settings.autoCheckUpdates) {
                        Text("Comprobar nuevas versiones automáticamente al abrir LimpiaMac")
                            .font(.system(size: 12))
                            .foregroundColor(AppTheme.mutedText)
                    }
                    .toggleStyle(.switch)

                    if let status = viewModel.updateStatusMessage {
                        HStack(spacing: 8) {
                            Image(systemName: viewModel.updateHadError
                                  ? "exclamationmark.triangle.fill"
                                  : (viewModel.availableUpdate != nil ? "sparkles" : "checkmark.circle.fill"))
                                .foregroundColor(viewModel.updateHadError
                                                 ? Color(red: 1.0, green: 0.56, blue: 0.34)
                                                 : (viewModel.availableUpdate != nil
                                                    ? Color(red: 0.36, green: 0.80, blue: 1.0)
                                                    : Color(red: 0.22, green: 0.88, blue: 0.62)))
                            Text(status)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.white.opacity(0.92))
                            Spacer()
                        }
                    }

                    HStack(spacing: 10) {
                        if viewModel.availableUpdate != nil {
                            Button {
                                viewModel.installAvailableUpdate()
                            } label: {
                                if viewModel.isInstallingUpdate {
                                    HStack(spacing: 6) {
                                        ProgressView().controlSize(.small)
                                        Text("Instalando...")
                                    }
                                } else {
                                    Label("Instalar y reiniciar", systemImage: "arrow.down.app.fill")
                                }
                            }
                            .buttonStyle(PrimaryGlowButtonStyle(isDisabled: viewModel.isInstallingUpdate))
                            .disabled(viewModel.isInstallingUpdate)

                            Button("Ver en GitHub") {
                                viewModel.openUpdatePage()
                            }
                            .buttonStyle(SecondaryGlassButtonStyle())
                            .disabled(viewModel.isInstallingUpdate)
                        } else {
                            Button {
                                viewModel.checkForUpdates(silent: false)
                            } label: {
                                if viewModel.isCheckingUpdates {
                                    HStack(spacing: 6) {
                                        ProgressView().controlSize(.small)
                                        Text("Buscando...")
                                    }
                                } else {
                                    Label("Buscar actualizaciones", systemImage: "arrow.clockwise")
                                }
                            }
                            .buttonStyle(SecondaryGlassButtonStyle())
                            .disabled(viewModel.isCheckingUpdates)
                        }
                    }

                    VStack(alignment: .leading, spacing: 5) {
                        Text("Token de GitHub (opcional — solo si el repositorio es privado)")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(AppTheme.mutedText)
                        HStack(spacing: 8) {
                            SecureField("github_pat_... (permiso Contents: Read)", text: $settings.githubUpdateToken)
                                .textFieldStyle(.plain)
                                .font(.system(size: 11.5, design: .monospaced))
                                .foregroundColor(.white)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.07)))
                            if !settings.githubUpdateToken.isEmpty {
                                Button("Borrar") {
                                    settings.githubUpdateToken = ""
                                }
                                .buttonStyle(SecondaryGlassButtonStyle())
                            }
                        }
                    }
                    .padding(.top, 2)
                }
                .glassCard()

                // Menu Bar Monitor
                VStack(alignment: .leading, spacing: 8) {
                    Toggle(isOn: $settings.showMenuBarIcon) {
                        VStack(alignment: .leading, spacing: 2) {
                            Label("Mostrar monitor en la barra de menú", systemImage: "menubar.rectangle")
                                .font(.system(size: 14.5, weight: .semibold, design: .rounded))
                                .foregroundColor(.white)
                            Text("Muestra CPU, RAM y espacio libre junto al reloj. Puedes ocultarlo desde aquí o desde el mismo icono.")
                                .font(.system(size: 11.5))
                                .foregroundColor(AppTheme.mutedText)
                        }
                    }
                    .toggleStyle(.switch)
                }
                .glassCard()

                // Delete Mode
                VStack(alignment: .leading, spacing: 12) {
                    Label("Modo de eliminación", systemImage: "shield.lefthalf.filled")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundColor(.white)

                    ForEach(DeleteMode.allCases) { mode in
                        Button {
                            settings.deleteMode = mode
                        } label: {
                            HStack(alignment: .top, spacing: 12) {
                                Image(systemName: settings.deleteMode == mode ? "largecircle.fill.circle" : "circle")
                                    .font(.system(size: 16))
                                    .foregroundColor(settings.deleteMode == mode ? Color(red: 0.28, green: 0.80, blue: 0.98) : .white.opacity(0.4))
                                    .padding(.top, 2)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(mode.title)
                                        .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                                        .foregroundColor(.white)
                                    Text(mode.description)
                                        .font(.system(size: 11.5))
                                        .foregroundColor(AppTheme.mutedText)
                                        .multilineTextAlignment(.leading)
                                }
                                Spacer()
                            }
                            .padding(10)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(settings.deleteMode == mode ? Color.white.opacity(0.08) : Color.clear)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .glassCard()

                // Full Disk Access
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label("Acceso total al disco", systemImage: "lock.open.fill")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundColor(.white)
                        Spacer()
                        Text(viewModel.hasFullDiskAccess ? "Concedido" : "Pendiente")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(viewModel.hasFullDiskAccess
                                             ? Color(red: 0.20, green: 0.88, blue: 0.62)
                                             : Color(red: 1.0, green: 0.78, blue: 0.28))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(Color.white.opacity(0.08)))
                    }

                    Text("macOS protege carpetas como la Papelera y algunas cachés de apps. Si otorgas Acceso total al disco a LimpiaMac, el análisis será más completo.")
                        .font(.system(size: 12))
                        .foregroundColor(AppTheme.mutedText)

                    HStack(spacing: 10) {
                        Button("Abrir Ajustes del Sistema") {
                            DiskInfoService.openFullDiskAccessSettings()
                        }
                        .buttonStyle(SecondaryGlassButtonStyle())

                        Button("Comprobar de nuevo") {
                            viewModel.refreshSystemStatus()
                        }
                        .buttonStyle(SecondaryGlassButtonStyle())
                    }
                }
                .glassCard()

                // Exclusions
                VStack(alignment: .leading, spacing: 12) {
                    Label("Lista de exclusiones", systemImage: "eye.slash.fill")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundColor(.white)

                    Text("Las carpetas o archivos añadidos aquí nunca se mostrarán ni se eliminarán.")
                        .font(.system(size: 12))
                        .foregroundColor(AppTheme.mutedText)

                    HStack(spacing: 8) {
                        TextField("~/Library/Caches/MiApp", text: $newExclusionPath)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12.5, design: .monospaced))
                            .foregroundColor(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.07)))

                        Button("Añadir") {
                            settings.addExclusion(newExclusionPath)
                            newExclusionPath = ""
                        }
                        .buttonStyle(SecondaryGlassButtonStyle())
                        .disabled(newExclusionPath.trimmingCharacters(in: .whitespaces).isEmpty)

                        Button("Elegir carpeta...") {
                            pickExclusionFolder()
                        }
                        .buttonStyle(SecondaryGlassButtonStyle())
                    }

                    if settings.excludedPaths.isEmpty {
                        Text("No hay exclusiones configuradas.")
                            .font(.system(size: 12))
                            .foregroundColor(Color.white.opacity(0.45))
                    } else {
                        ForEach(settings.excludedPaths, id: \.self) { path in
                            HStack {
                                Text(path)
                                    .font(.system(size: 11.5, design: .monospaced))
                                    .foregroundColor(.white.opacity(0.85))
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                Spacer()
                                Button {
                                    settings.removeExclusion(path)
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundColor(.white.opacity(0.5))
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
                .glassCard()

                // History
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Label("Historial de limpiezas", systemImage: "clock.arrow.circlepath")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundColor(.white)
                        Spacer()
                        Text("Total acumulado: \(ByteFormat.string(from: settings.totalEverFreedBytes))")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(AppTheme.successGradient)
                    }

                    if settings.history.isEmpty {
                        Text("Aún no has realizado ninguna limpieza.")
                            .font(.system(size: 12))
                            .foregroundColor(Color.white.opacity(0.45))
                    } else {
                        ForEach(settings.history.prefix(10)) { entry in
                            HStack {
                                Text(dateFormatter.string(from: entry.date))
                                    .font(.system(size: 12))
                                    .foregroundColor(AppTheme.mutedText)
                                Spacer()
                                Text("\(entry.itemsCount) elem.")
                                    .font(.system(size: 11.5))
                                    .foregroundColor(.white.opacity(0.65))
                                Text(ByteFormat.string(from: entry.freedBytes))
                                    .font(.system(size: 12.5, weight: .bold, design: .rounded))
                                    .foregroundColor(.white)
                                    .frame(width: 82, alignment: .trailing)
                            }
                            .padding(.vertical, 3)
                        }

                        Button("Borrar historial") {
                            settings.clearHistory()
                        }
                        .buttonStyle(SecondaryGlassButtonStyle())
                        .padding(.top, 4)
                    }
                }
                .glassCard()
            }
            .padding(.horizontal, 32)
            .padding(.bottom, 30)
        }
    }

    private func pickExclusionFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Excluir"
        if panel.runModal() == .OK, let url = panel.url {
            settings.addExclusion(url.path)
        }
    }
}
