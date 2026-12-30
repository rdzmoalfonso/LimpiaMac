import SwiftUI

struct CategoryDetailView: View {
    @EnvironmentObject private var viewModel: AppViewModel
    let category: CleaningCategory

    @State private var searchText: String = ""
    @State private var sortBySizeDescending: Bool = true

    private var categoryItems: [CleanableItem] {
        var list = viewModel.items(for: category)
        if !searchText.trimmingCharacters(in: .whitespaces).isEmpty {
            let query = searchText.lowercased()
            list = list.filter {
                $0.name.lowercased().contains(query) ||
                $0.groupName.lowercased().contains(query) ||
                $0.path.path.lowercased().contains(query)
            }
        }
        return list.sorted { a, b in
            if sortBySizeDescending {
                return a.sizeBytes > b.sizeBytes
            } else {
                return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
            }
        }
    }

    private var selectedBytes: Int64 {
        viewModel.selectedBytes(for: category)
    }

    private var selectedCount: Int {
        viewModel.selectedCount(for: category)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 16) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(LinearGradient(colors: category.accentColors, startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 56, height: 56)
                        .shadow(color: category.accentColors[0].opacity(0.45), radius: 10, y: 4)
                    Image(systemName: category.iconName)
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundColor(.white)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(category.title)
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundColor(AppTheme.primaryText)
                    Text(category.subtitle)
                        .font(.system(size: 12.5))
                        .foregroundColor(AppTheme.mutedText)
                        .lineLimit(2)
                }

                Spacer()

                if viewModel.phase == .idle {
                    Button {
                        viewModel.startScan()
                    } label: {
                        Label("Analizar", systemImage: "magnifyingglass")
                    }
                    .buttonStyle(PrimaryGlowButtonStyle())
                }
            }
            .padding(.horizontal, 28)
            .padding(.top, 34)
            .padding(.bottom, 18)

            // Toolbar
            if !viewModel.items(for: category).isEmpty {
                HStack(spacing: 10) {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(AppTheme.mutedText)
                            .font(.system(size: 12))
                        TextField("Filtrar por nombre o ruta...", text: $searchText)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12.5))
                            .foregroundColor(AppTheme.primaryText)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(AppTheme.subtleSurface)
                    )
                    .frame(maxWidth: 260)

                    Button("Todo") {
                        viewModel.setCategorySelection(category, selected: true)
                    }
                    .buttonStyle(SecondaryGlassButtonStyle())

                    Button("Ninguno") {
                        viewModel.setCategorySelection(category, selected: false)
                    }
                    .buttonStyle(SecondaryGlassButtonStyle())

                    Spacer()

                    Picker("Orden", selection: $sortBySizeDescending) {
                        Text("Mayor tamaño").tag(true)
                        Text("Nombre A–Z").tag(false)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 210)
                }
                .padding(.horizontal, 28)
                .padding(.bottom, 12)
            }

            Divider().overlay(AppTheme.dividerColor)

            // Body
            if viewModel.phase == .idle {
                emptyState(
                    icon: category.iconName,
                    title: "Aún no se ha analizado esta sección",
                    subtitle: "Pulsa «Analizar» para buscar archivos seguros de limpiar en tu Mac."
                )
            } else if viewModel.phase == .scanning {
                emptyState(
                    icon: "hourglass",
                    title: "Analizando...",
                    subtitle: viewModel.scanStatusMessage
                )
            } else if categoryItems.isEmpty {
                emptyState(
                    icon: "checkmark.seal.fill",
                    title: searchText.isEmpty ? "No se encontraron archivos aquí" : "Sin coincidencias",
                    subtitle: searchText.isEmpty
                        ? "Esta categoría está limpia."
                        : "Prueba con otro término de búsqueda."
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(categoryItems) { item in
                            itemRow(item)
                        }
                    }
                    .padding(.horizontal, 28)
                    .padding(.vertical, 14)
                }
            }

            // Bottom Action Bar
            if !viewModel.items(for: category).isEmpty {
                Divider().overlay(AppTheme.dividerColor)
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(selectedCount) de \(viewModel.items(for: category).count) seleccionados")
                            .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                            .foregroundColor(AppTheme.primaryText)
                        Text(category == .trash
                             ? "Vaciar Papelera elimina definitivamente estos elementos."
                             : (viewModel.settings.deleteMode == .moveToTrash
                                ? "Los elementos se moverán a la Papelera."
                                : "Los elementos se eliminarán definitivamente."))
                            .font(.system(size: 11))
                            .foregroundColor(AppTheme.mutedText)
                    }

                    Spacer()

                    Button {
                        viewModel.requestClean(category: category)
                    } label: {
                        Label(
                            selectedCount > 0
                                ? "Limpiar \(ByteFormat.string(from: selectedBytes))"
                                : "Selecciona elementos",
                            systemImage: category == .trash ? "trash.slash" : "sparkles"
                        )
                    }
                    .buttonStyle(PrimaryGlowButtonStyle(
                        gradient: LinearGradient(colors: category.accentColors, startPoint: .leading, endPoint: .trailing),
                        isDisabled: selectedCount == 0
                    ))
                    .disabled(selectedCount == 0)
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 14)
                .background(AppTheme.footerBarFill)
            }
        }
    }

    private func itemRow(_ item: CleanableItem) -> some View {
        HStack(spacing: 12) {
            Button {
                viewModel.toggleItemSelection(id: item.id)
            } label: {
                Image(systemName: item.isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 19))
                    .foregroundStyle(
                        item.isSelected
                            ? AnyShapeStyle(LinearGradient(colors: category.accentColors, startPoint: .topLeading, endPoint: .bottomTrailing))
                            : AnyShapeStyle(Color.white.opacity(0.32))
                    )
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(item.name)
                        .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                        .foregroundColor(AppTheme.primaryText)
                        .lineLimit(1)

                    Text(item.groupName)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(AppTheme.mutedText)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(AppTheme.subtleSurface))

                    if item.requiresReview {
                        Text("Revisar")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(Color(red: 1.0, green: 0.80, blue: 0.30))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color(red: 1.0, green: 0.72, blue: 0.20).opacity(0.18)))
                    }
                }

                Text(item.path.path)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundColor(AppTheme.mutedText)
                    .lineLimit(1)
                    .truncationMode(.middle)

                if !item.descriptionNote.isEmpty {
                    Text(item.descriptionNote)
                        .font(.system(size: 11))
                        .foregroundColor(AppTheme.mutedText)
                        .lineLimit(1)
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 3) {
                Text(ByteFormat.string(from: item.sizeBytes))
                    .font(.system(size: 13.5, weight: .bold, design: .rounded))
                    .foregroundColor(AppTheme.primaryText)
                Text("\(item.fileCount) arch.")
                    .font(.system(size: 10.5))
                    .foregroundColor(AppTheme.mutedText)
            }

            HStack(spacing: 6) {
                Button {
                    viewModel.revealInFinder(item)
                } label: {
                    Image(systemName: "magnifyingglass.circle")
                        .font(.system(size: 16))
                        .foregroundColor(AppTheme.mutedText)
                }
                .buttonStyle(.plain)
                .help("Mostrar en Finder")

                Button {
                    viewModel.excludeItem(item)
                } label: {
                    Image(systemName: "eye.slash")
                        .font(.system(size: 14))
                        .foregroundColor(AppTheme.mutedText)
                }
                .buttonStyle(.plain)
                .help("Excluir siempre de futuros análisis")
            }
            .padding(.leading, 6)
        }
        .glassCard(cornerRadius: 12, padding: 12)
    }

    private func emptyState(icon: String, title: String, subtitle: String) -> some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: icon)
                .font(.system(size: 46))
                .foregroundStyle(LinearGradient(colors: category.accentColors, startPoint: .topLeading, endPoint: .bottomTrailing))
                .opacity(0.85)
            Text(title)
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundColor(AppTheme.primaryText)
            Text(subtitle)
                .font(.system(size: 13))
                .foregroundColor(AppTheme.mutedText)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
