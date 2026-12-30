import SwiftUI
import AppKit

struct UninstallerView: View {
    @EnvironmentObject private var viewModel: AppViewModel
    @State private var searchText: String = ""
    @State private var showConfirmUninstall: Bool = false

    private var filteredApps: [InstalledAppItem] {
        let q = searchText.trimmingCharacters(in: .whitespaces).lowercased()
        if q.isEmpty { return viewModel.installedApps }
        return viewModel.installedApps.filter {
            $0.name.lowercased().contains(q) || $0.bundleID.lowercased().contains(q)
        }
    }

    private var selectedApp: InstalledAppItem? {
        guard let id = viewModel.selectedAppID else { return filteredApps.first }
        return viewModel.installedApps.first(where: { $0.id == id })
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 16) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(LinearGradient(
                            colors: [Color(red: 0.62, green: 0.34, blue: 0.98), Color(red: 0.34, green: 0.56, blue: 0.98)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ))
                        .frame(width: 56, height: 56)
                        .shadow(color: Color(red: 0.56, green: 0.32, blue: 0.96).opacity(0.45), radius: 10, y: 4)
                    Image(systemName: "square.stack.3d.up.fill")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundColor(.white)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("Desinstalador de Apps")
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundColor(AppTheme.primaryText)
                    Text("Elimina aplicaciones completas junto con sus restos en Library enviándolas a la Papelera.")
                        .font(.system(size: 12.5))
                        .foregroundColor(AppTheme.mutedText)
                }

                Spacer()

                Button {
                    viewModel.scanInstalledApps()
                } label: {
                    Label(viewModel.appsScannedOnce ? "Reanalizar" : "Escanear apps", systemImage: "arrow.clockwise")
                }
                .buttonStyle(PrimaryGlowButtonStyle(isDisabled: viewModel.isScanningApps))
                .disabled(viewModel.isScanningApps)
            }
            .padding(.horizontal, 28)
            .padding(.top, 34)
            .padding(.bottom, 16)

            if let msg = viewModel.uninstallMessage {
                HStack(spacing: 10) {
                    Image(systemName: viewModel.uninstallHadFailures ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .foregroundColor(viewModel.uninstallHadFailures
                                         ? Color(red: 1.0, green: 0.76, blue: 0.28)
                                         : Color(red: 0.22, green: 0.88, blue: 0.62))
                    Text(msg)
                        .font(.system(size: 12))
                        .foregroundColor(AppTheme.primaryText.opacity(0.92))
                    Spacer()
                    if viewModel.uninstallNeedsPermissions {
                        Button("Gestión de apps") {
                            DiskInfoService.openAppManagementSettings()
                        }
                        .buttonStyle(SecondaryGlassButtonStyle())
                    }
                    Button("Cerrar") {
                        viewModel.uninstallMessage = nil
                        viewModel.uninstallHadFailures = false
                        viewModel.uninstallNeedsPermissions = false
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(AppTheme.mutedText)
                }
                .glassCard(cornerRadius: 12, padding: 10)
                .padding(.horizontal, 28)
                .padding(.bottom, 12)
            }

            Divider().overlay(AppTheme.dividerColor)

            if viewModel.isScanningApps {
                VStack(spacing: 14) {
                    Spacer()
                    ProgressView()
                        .scaleEffect(1.2)
                    Text("Analizando aplicaciones y sus restos en Library...")
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .foregroundColor(AppTheme.mutedText)
                    Spacer()
                }
            } else if !viewModel.appsScannedOnce {
                VStack(spacing: 12) {
                    Spacer()
                    Image(systemName: "square.stack.3d.up.fill")
                        .font(.system(size: 46))
                        .foregroundStyle(AppTheme.heroGradient)
                        .opacity(0.85)
                    Text("Descubre qué apps ocupan más espacio")
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundColor(AppTheme.primaryText)
                    Text("Pulsa «Escanear apps» para inventariar /Applications y ~/Applications junto con sus archivos asociados.")
                        .font(.system(size: 13))
                        .foregroundColor(AppTheme.mutedText)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 440)
                    Spacer()
                }
            } else {
                HStack(spacing: 0) {
                    // Left App List
                    VStack(spacing: 8) {
                        HStack(spacing: 6) {
                            Image(systemName: "magnifyingglass")
                                .foregroundColor(AppTheme.mutedText)
                                .font(.system(size: 12))
                            TextField("Buscar aplicación...", text: $searchText)
                                .textFieldStyle(.plain)
                                .font(.system(size: 12.5))
                                .foregroundColor(AppTheme.primaryText)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 8).fill(AppTheme.subtleSurface))
                        .padding(.horizontal, 14)
                        .padding(.top, 12)

                        ScrollView {
                            LazyVStack(spacing: 6) {
                                ForEach(filteredApps) { app in
                                    appRow(app)
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.bottom, 14)
                        }
                    }
                    .frame(width: 310)

                    Divider().overlay(AppTheme.dividerColor)

                    // Right App Detail
                    if let app = selectedApp {
                        appDetailPane(app)
                    } else {
                        Spacer()
                    }
                }
            }
        }
        .alert("¿Mover \(selectedApp?.name ?? "esta app") a la Papelera?", isPresented: $showConfirmUninstall) {
            Button("Cancelar", role: .cancel) {}
            Button("Mover a la Papelera", role: .destructive) {
                if let app = selectedApp {
                    viewModel.uninstallApp(id: app.id)
                }
            }
        } message: {
            Text("La aplicación y los restos seleccionados se enviarán a la Papelera para que puedas recuperarlos si cambias de opinión.")
        }
    }

    private func appRow(_ app: InstalledAppItem) -> some View {
        let isSelected = viewModel.selectedAppID == app.id
        return Button {
            viewModel.selectedAppID = app.id
        } label: {
            HStack(spacing: 10) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: app.appURL.path))
                    .resizable()
                    .scaledToFit()
                    .frame(width: 32, height: 32)

                VStack(alignment: .leading, spacing: 2) {
                    Text(app.name)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundColor(AppTheme.primaryText)
                        .lineLimit(1)
                    Text("\(app.leftovers.count) restos · v\(app.version)")
                        .font(.system(size: 10.5))
                        .foregroundColor(AppTheme.mutedText)
                }

                Spacer()

                Text(ByteFormat.string(from: app.totalSizeBytes))
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundColor(AppTheme.primaryText.opacity(0.9))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isSelected ? Color.white.opacity(0.14) : Color.white.opacity(0.04))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(isSelected ? Color.white.opacity(0.24) : Color.clear, lineWidth: 1)
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func appDetailPane(_ app: InstalledAppItem) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: app.appURL.path))
                    .resizable()
                    .scaledToFit()
                    .frame(width: 56, height: 56)

                VStack(alignment: .leading, spacing: 3) {
                    Text(app.name)
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundColor(AppTheme.primaryText)
                    Text("Versión \(app.version) · \(app.bundleID.isEmpty ? "Sin Bundle ID" : app.bundleID)")
                        .font(.system(size: 11.5))
                        .foregroundColor(AppTheme.mutedText)
                }

                Spacer()

                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([app.appURL])
                } label: {
                    Label("Finder", systemImage: "magnifyingglass.circle")
                }
                .buttonStyle(SecondaryGlassButtonStyle())
            }

            HStack(spacing: 12) {
                metricBox(title: "Aplicación", value: ByteFormat.string(from: app.appSizeBytes))
                metricBox(title: "Restos en Library", value: ByteFormat.string(from: app.leftoversTotalBytes))
                metricBox(title: "Total", value: ByteFormat.string(from: app.totalSizeBytes))
            }

            Text("Elementos asociados encontrados (\(app.leftovers.count))")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundColor(AppTheme.primaryText.opacity(0.9))

            if app.leftovers.isEmpty {
                Text("No se encontraron cachés ni archivos residuales en tu carpeta Library.")
                    .font(.system(size: 12))
                    .foregroundColor(AppTheme.mutedText)
                    .glassCard(cornerRadius: 12, padding: 14)
            } else {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(app.leftovers) { leftover in
                            HStack(spacing: 10) {
                                Button {
                                    viewModel.toggleLeftover(appID: app.id, leftoverID: leftover.id)
                                } label: {
                                    Image(systemName: leftover.isSelected ? "checkmark.circle.fill" : "circle")
                                        .font(.system(size: 17))
                                        .foregroundColor(leftover.isSelected ? Color(red: 0.48, green: 0.72, blue: 0.98) : .white.opacity(0.3))
                                }
                                .buttonStyle(.plain)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(leftover.kind)
                                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                                        .foregroundColor(AppTheme.primaryText)
                                    Text(leftover.url.path)
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundColor(AppTheme.mutedText)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                }

                                Spacer()

                                Text(ByteFormat.string(from: leftover.sizeBytes))
                                    .font(.system(size: 12, weight: .bold, design: .rounded))
                                    .foregroundColor(AppTheme.primaryText)

                                Button {
                                    NSWorkspace.shared.activateFileViewerSelecting([leftover.url])
                                } label: {
                                    Image(systemName: "magnifyingglass.circle")
                                        .foregroundColor(AppTheme.mutedText)
                                }
                                .buttonStyle(.plain)
                            }
                            .glassCard(cornerRadius: 10, padding: 10)
                        }
                    }
                }
            }

            Spacer()

            HStack {
                Text("Se moverá a la Papelera: \(ByteFormat.string(from: app.selectedBytes))")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(AppTheme.mutedText)
                Spacer()
                Button {
                    showConfirmUninstall = true
                } label: {
                    Label("Desinstalar", systemImage: "trash")
                }
                .buttonStyle(PrimaryGlowButtonStyle(
                    gradient: LinearGradient(
                        colors: [Color(red: 0.96, green: 0.34, blue: 0.46), Color(red: 0.76, green: 0.24, blue: 0.92)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                ))
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func metricBox(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 10.5))
                .foregroundColor(AppTheme.mutedText)
            Text(value)
                .font(.system(size: 14.5, weight: .bold, design: .rounded))
                .foregroundColor(AppTheme.primaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: 12, padding: 12)
    }
}
