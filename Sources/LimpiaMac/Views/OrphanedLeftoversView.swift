import SwiftUI
import AppKit

struct OrphanedLeftoversView: View {
    @EnvironmentObject private var viewModel: AppViewModel
    @State private var searchText: String = ""
    @State private var showConfirmTrash: Bool = false

    private let minSizes: [(mb: Int, label: String)] = [
        (0, "Todo"),
        (1, "1 MB"),
        (10, "10 MB"),
        (50, "50 MB"),
        (100, "100 MB")
    ]

    private var filteredGroups: [OrphanedAppGroup] {
        let q = searchText.trimmingCharacters(in: .whitespaces).lowercased()
        if q.isEmpty { return viewModel.orphanedGroups }
        return viewModel.orphanedGroups.filter { group in
            group.displayName.lowercased().contains(q) ||
                group.bundleKey.lowercased().contains(q) ||
                group.items.contains(where: { $0.name.lowercased().contains(q) || $0.kind.lowercased().contains(q) })
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 16) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(LinearGradient(
                            colors: [Color(red: 0.98, green: 0.36, blue: 0.44), Color(red: 0.98, green: 0.58, blue: 0.24)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ))
                        .frame(width: 56, height: 56)
                        .shadow(color: Color(red: 0.98, green: 0.42, blue: 0.34).opacity(0.45), radius: 10, y: 4)
                    Image(systemName: "trash.slash.fill")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundColor(.white)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("Restos de Apps Eliminadas")
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundColor(AppTheme.primaryText)
                    Text("Encuentra datos huérfanos en Application Support, Containers, Group Containers y Caches de apps que ya borraste.")
                        .font(.system(size: 12.5))
                        .foregroundColor(AppTheme.mutedText)
                }

                Spacer()

                Button {
                    viewModel.scanOrphanedLeftovers()
                } label: {
                    Label(viewModel.orphanedScannedOnce ? "Reanalizar" : "Buscar restos", systemImage: "magnifyingglass")
                }
                .buttonStyle(PrimaryGlowButtonStyle(isDisabled: viewModel.isScanningOrphaned))
                .disabled(viewModel.isScanningOrphaned)
            }
            .padding(.horizontal, 28)
            .padding(.top, 34)
            .padding(.bottom, 16)

            // Toolbar
            HStack(spacing: 10) {
                Text("Mínimo:")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(AppTheme.mutedText)

                Picker("Mínimo", selection: $viewModel.orphanedMinSizeMB) {
                    ForEach(minSizes, id: \.mb) { option in
                        Text(option.label).tag(option.mb)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 300)

                if viewModel.orphanedScannedOnce && !viewModel.orphanedGroups.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(AppTheme.mutedText)
                            .font(.system(size: 12))
                        TextField("Filtrar...", text: $searchText)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12.5))
                            .foregroundColor(AppTheme.primaryText)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 8).fill(AppTheme.subtleSurface))
                    .frame(maxWidth: 180)
                }

                Spacer()
            }
            .padding(.horizontal, 28)
            .padding(.bottom, viewModel.orphanedScannedOnce && !viewModel.orphanedGroups.isEmpty ? 8 : 12)

            if viewModel.orphanedScannedOnce && !viewModel.orphanedGroups.isEmpty {
                HStack(spacing: 8) {
                    Text("\(filteredGroups.count) apps detectadas")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(AppTheme.mutedText)

                    Spacer()

                    Button("Seleccionar todos") {
                        let visibleIDs = Set(filteredGroups.map(\.id))
                        viewModel.selectAllOrphaned(groupIDs: searchText.trimmingCharacters(in: .whitespaces).isEmpty ? nil : visibleIDs)
                    }
                    .buttonStyle(SecondaryGlassButtonStyle())

                    Button("Alta confianza") {
                        viewModel.selectAllOrphanedHighConfidence()
                    }
                    .buttonStyle(SecondaryGlassButtonStyle())

                    Button("Ninguno") {
                        viewModel.clearOrphanedSelection()
                    }
                    .buttonStyle(SecondaryGlassButtonStyle())
                }
                .padding(.horizontal, 28)
                .padding(.bottom, 12)
            }

            if let msg = viewModel.orphanedMessage {
                HStack(spacing: 10) {
                    Image(systemName: viewModel.orphanedHadFailures ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .foregroundColor(viewModel.orphanedHadFailures
                                         ? Color(red: 1.0, green: 0.76, blue: 0.28)
                                         : Color(red: 0.22, green: 0.88, blue: 0.62))
                    Text(msg)
                        .font(.system(size: 12))
                        .foregroundColor(AppTheme.primaryText.opacity(0.92))
                    Spacer()
                    if viewModel.orphanedNeedsPermissions {
                        Button("Gestión de apps") {
                            DiskInfoService.openAppManagementSettings()
                        }
                        .buttonStyle(SecondaryGlassButtonStyle())
                    }
                    Button("Cerrar") {
                        viewModel.orphanedMessage = nil
                        viewModel.orphanedHadFailures = false
                        viewModel.orphanedNeedsPermissions = false
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(AppTheme.mutedText)
                }
                .glassCard(cornerRadius: 12, padding: 10)
                .padding(.horizontal, 28)
                .padding(.bottom, 10)
            }

            Divider().overlay(AppTheme.dividerColor)

            if viewModel.isScanningOrphaned {
                VStack(spacing: 16) {
                    Spacer()
                    ProgressView(value: viewModel.orphanedScanProgress)
                        .progressViewStyle(.linear)
                        .tint(Color(red: 0.98, green: 0.44, blue: 0.36))
                        .frame(width: 340)
                    Text(viewModel.orphanedScanStatus)
                        .font(.system(size: 13.5, weight: .medium, design: .rounded))
                        .foregroundColor(AppTheme.mutedText)
                    Spacer()
                }
            } else if !viewModel.orphanedScannedOnce {
                VStack(spacing: 12) {
                    Spacer()
                    Image(systemName: "trash.slash.fill")
                        .font(.system(size: 46))
                        .foregroundStyle(LinearGradient(
                            colors: [Color(red: 0.98, green: 0.36, blue: 0.44), Color(red: 0.98, green: 0.58, blue: 0.24)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ))
                        .opacity(0.85)
                    Text("Recupera gigabytes de apps que ya no existen")
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundColor(AppTheme.primaryText)
                    Text("Comparamos tu carpeta ~/Library contra todas tus apps instaladas y en ejecución. Ningún archivo se marca automáticamente para que revises con total seguridad.")
                        .font(.system(size: 13))
                        .foregroundColor(AppTheme.mutedText)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 480)
                    Spacer()
                }
            } else if filteredGroups.isEmpty {
                VStack(spacing: 10) {
                    Spacer()
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 44))
                        .foregroundStyle(AppTheme.successGradient)
                    Text("No se encontraron restos huérfanos")
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundColor(AppTheme.primaryText)
                    Text("Prueba bajando el filtro mínimo a «Todo» y pulsa «Reanalizar».")
                        .font(.system(size: 12.5))
                        .foregroundColor(AppTheme.mutedText)
                    Spacer()
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(filteredGroups) { group in
                            groupCard(group)
                        }
                    }
                    .padding(.horizontal, 28)
                    .padding(.vertical, 14)
                }

                Divider().overlay(AppTheme.dividerColor)
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(viewModel.orphanedSelectedCount) seleccionados · Total detectado: \(ByteFormat.string(from: viewModel.orphanedTotalBytes))")
                            .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                            .foregroundColor(AppTheme.primaryText)
                        Text("Se moverán a la Papelera de forma segura para que puedas recuperarlos si lo necesitas.")
                            .font(.system(size: 11))
                            .foregroundColor(AppTheme.mutedText)
                    }

                    Spacer()

                    Button {
                        showConfirmTrash = true
                    } label: {
                        Label(
                            viewModel.orphanedSelectedCount > 0
                                ? "Mover a la Papelera (\(ByteFormat.string(from: viewModel.orphanedSelectedBytes)))"
                                : "Selecciona restos",
                            systemImage: "trash"
                        )
                    }
                    .buttonStyle(PrimaryGlowButtonStyle(
                        gradient: LinearGradient(
                            colors: [Color(red: 0.98, green: 0.36, blue: 0.44), Color(red: 0.98, green: 0.58, blue: 0.24)],
                            startPoint: .leading,
                            endPoint: .trailing
                        ),
                        isDisabled: viewModel.orphanedSelectedCount == 0
                    ))
                    .disabled(viewModel.orphanedSelectedCount == 0)
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 14)
                .background(AppTheme.footerBarFill)
            }
        }
        .alert("¿Mover restos seleccionados a la Papelera?", isPresented: $showConfirmTrash) {
            Button("Cancelar", role: .cancel) {}
            Button("Mover a la Papelera", role: .destructive) {
                viewModel.moveSelectedOrphanedToTrash()
            }
        } message: {
            Text("Se moverán \(viewModel.orphanedSelectedCount) elementos (\(ByteFormat.string(from: viewModel.orphanedSelectedBytes))) a la Papelera.")
        }
    }

    private func groupCard(_ group: OrphanedAppGroup) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Button {
                    viewModel.toggleOrphanedGroup(groupID: group.id)
                } label: {
                    Image(systemName: group.allSelected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 19))
                        .foregroundColor(group.allSelected ? Color(red: 0.98, green: 0.44, blue: 0.36) : .white.opacity(0.35))
                }
                .buttonStyle(.plain)

                Text(group.displayName)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundColor(AppTheme.primaryText)

                if group.isHighConfidence {
                    Text("Alta confianza")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundColor(Color(red: 0.24, green: 0.88, blue: 0.66))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color(red: 0.20, green: 0.82, blue: 0.62).opacity(0.18)))
                } else {
                    Text("Revisar")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundColor(Color(red: 1.0, green: 0.78, blue: 0.30))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color(red: 1.0, green: 0.72, blue: 0.20).opacity(0.18)))
                }

                Text(group.bundleKey)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(AppTheme.mutedText)
                    .lineLimit(1)
                    .truncationMode(.middle)

                Spacer()

                Text(ByteFormat.string(from: group.totalSizeBytes))
                    .font(.system(size: 13.5, weight: .bold, design: .rounded))
                    .foregroundColor(AppTheme.primaryText)
            }
            .padding(.bottom, 2)

            ForEach(group.items) { item in
                itemRow(groupID: group.id, item: item)
            }
        }
        .glassCard(cornerRadius: 14, padding: 12)
    }

    private func itemRow(groupID: String, item: OrphanedLeftoverItem) -> some View {
        HStack(spacing: 10) {
            Button {
                viewModel.toggleOrphanedItem(groupID: groupID, itemID: item.id)
            } label: {
                Image(systemName: item.isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 17))
                    .foregroundColor(item.isSelected ? Color(red: 0.98, green: 0.44, blue: 0.36) : .white.opacity(0.28))
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(item.kind)
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundColor(AppTheme.primaryText.opacity(0.85))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(AppTheme.subtleSurface))

                    Text(item.name)
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundColor(AppTheme.primaryText.opacity(0.92))
                        .lineLimit(1)
                }

                Text(item.url.path)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(AppTheme.mutedText)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer()

            Text(ByteFormat.string(from: item.sizeBytes))
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundColor(AppTheme.primaryText.opacity(0.9))

            Button {
                NSWorkspace.shared.activateFileViewerSelecting([item.url])
            } label: {
                Image(systemName: "magnifyingglass.circle")
                    .font(.system(size: 15))
                    .foregroundColor(AppTheme.mutedText)
            }
            .buttonStyle(.plain)
            .help("Mostrar en Finder")

            Button {
                viewModel.excludeOrphanedItem(groupID: groupID, item: item)
            } label: {
                Image(systemName: "eye.slash")
                    .font(.system(size: 13))
                    .foregroundColor(AppTheme.mutedText)
            }
            .buttonStyle(.plain)
            .help("Excluir esta ruta de futuros análisis")
        }
        .padding(.vertical, 5)
        .padding(.horizontal, 8)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(AppTheme.subtleSurface))
    }
}
