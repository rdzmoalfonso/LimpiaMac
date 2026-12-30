import SwiftUI
import AppKit

struct DuplicatesView: View {
    @EnvironmentObject private var viewModel: AppViewModel
    @State private var showConfirmTrash: Bool = false

    private let minSizes: [(kb: Int, label: String)] = [
        (100, "100 KB"),
        (1024, "1 MB"),
        (5 * 1024, "5 MB"),
        (25 * 1024, "25 MB"),
        (100 * 1024, "100 MB")
    ]

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 16) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(LinearGradient(
                            colors: [Color(red: 0.72, green: 0.28, blue: 0.98), Color(red: 0.96, green: 0.30, blue: 0.64)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ))
                        .frame(width: 56, height: 56)
                        .shadow(color: Color(red: 0.78, green: 0.28, blue: 0.90).opacity(0.45), radius: 10, y: 4)
                    Image(systemName: "doc.on.doc.fill")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundColor(.white)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("Buscador de Duplicados")
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundColor(AppTheme.primaryText)
                    Text("Detecta copias exactas por contenido real usando hash SHA-256 en tus carpetas personales.")
                        .font(.system(size: 12.5))
                        .foregroundColor(AppTheme.mutedText)
                }

                Spacer()

                Button {
                    viewModel.scanDuplicates()
                } label: {
                    Label(viewModel.duplicatesScannedOnce ? "Reanalizar" : "Buscar duplicados", systemImage: "magnifyingglass")
                }
                .buttonStyle(PrimaryGlowButtonStyle(isDisabled: viewModel.isScanningDuplicates))
                .disabled(viewModel.isScanningDuplicates)
            }
            .padding(.horizontal, 28)
            .padding(.top, 34)
            .padding(.bottom, 16)

            // Toolbar
            HStack(spacing: 12) {
                Text("Tamaño mínimo:")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(AppTheme.mutedText)

                Picker("Tamaño mínimo", selection: $viewModel.duplicateMinSizeKB) {
                    ForEach(minSizes, id: \.kb) { option in
                        Text(option.label).tag(option.kb)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 340)

                Spacer()

                if viewModel.duplicatesScannedOnce && !viewModel.duplicateGroups.isEmpty {
                    Button("Seleccionar copias") {
                        viewModel.autoSelectDuplicateCopies()
                    }
                    .buttonStyle(SecondaryGlassButtonStyle())

                    Button("Ninguno") {
                        viewModel.clearDuplicateSelection()
                    }
                    .buttonStyle(SecondaryGlassButtonStyle())
                }
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 12)

            if let msg = viewModel.duplicatesMessage {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(Color(red: 0.22, green: 0.88, blue: 0.62))
                    Text(msg)
                        .font(.system(size: 12))
                        .foregroundColor(AppTheme.primaryText)
                    Spacer()
                }
                .glassCard(cornerRadius: 12, padding: 10)
                .padding(.horizontal, 28)
                .padding(.bottom, 10)
            }

            Divider().overlay(AppTheme.dividerColor)

            if viewModel.isScanningDuplicates {
                VStack(spacing: 16) {
                    Spacer()
                    ProgressView(value: viewModel.duplicateScanProgress)
                        .progressViewStyle(.linear)
                        .tint(Color(red: 0.86, green: 0.34, blue: 0.86))
                        .frame(width: 340)
                    Text(viewModel.duplicateScanStatus)
                        .font(.system(size: 13.5, weight: .medium, design: .rounded))
                        .foregroundColor(AppTheme.mutedText)
                    Spacer()
                }
            } else if !viewModel.duplicatesScannedOnce {
                VStack(spacing: 12) {
                    Spacer()
                    Image(systemName: "doc.on.doc.fill")
                        .font(.system(size: 46))
                        .foregroundStyle(LinearGradient(
                            colors: [Color(red: 0.72, green: 0.28, blue: 0.98), Color(red: 0.96, green: 0.30, blue: 0.64)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ))
                        .opacity(0.85)
                    Text("Encuentra copias exactas con SHA-256")
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundColor(AppTheme.primaryText)
                    Text("Compara Descargas, Documentos, Escritorio, Videos, Imágenes y Música. Ningún archivo se marca automáticamente.")
                        .font(.system(size: 13))
                        .foregroundColor(AppTheme.mutedText)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 460)
                    Spacer()
                }
            } else if viewModel.duplicateGroups.isEmpty {
                VStack(spacing: 10) {
                    Spacer()
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 44))
                        .foregroundStyle(AppTheme.successGradient)
                    Text("No se encontraron archivos duplicados")
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundColor(AppTheme.primaryText)
                    Text("Tus carpetas analizadas no contienen copias exactas mayores al tamaño elegido.")
                        .font(.system(size: 12.5))
                        .foregroundColor(AppTheme.mutedText)
                    Spacer()
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(viewModel.duplicateGroups) { group in
                            groupCard(group)
                        }
                    }
                    .padding(.horizontal, 28)
                    .padding(.vertical, 14)
                }

                Divider().overlay(AppTheme.dividerColor)
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(viewModel.duplicatesSelectedCount) seleccionados · Recuperable hasta \(ByteFormat.string(from: viewModel.duplicatesReclaimableBytes))")
                            .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                            .foregroundColor(AppTheme.primaryText)
                        Text("Los archivos se moverán a la Papelera de forma segura.")
                            .font(.system(size: 11))
                            .foregroundColor(AppTheme.mutedText)
                    }

                    Spacer()

                    Button {
                        showConfirmTrash = true
                    } label: {
                        Label(
                            viewModel.duplicatesSelectedCount > 0
                                ? "Mover a la Papelera (\(ByteFormat.string(from: viewModel.duplicatesSelectedBytes)))"
                                : "Selecciona copias",
                            systemImage: "trash"
                        )
                    }
                    .buttonStyle(PrimaryGlowButtonStyle(
                        gradient: LinearGradient(
                            colors: [Color(red: 0.72, green: 0.28, blue: 0.98), Color(red: 0.96, green: 0.30, blue: 0.64)],
                            startPoint: .leading,
                            endPoint: .trailing
                        ),
                        isDisabled: viewModel.duplicatesSelectedCount == 0
                    ))
                    .disabled(viewModel.duplicatesSelectedCount == 0)
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 14)
                .background(AppTheme.footerBarFill)
            }
        }
        .alert("¿Mover duplicados seleccionados a la Papelera?", isPresented: $showConfirmTrash) {
            Button("Cancelar", role: .cancel) {}
            Button("Mover a la Papelera", role: .destructive) {
                viewModel.moveSelectedDuplicatesToTrash()
            }
        } message: {
            Text("Se moverán \(viewModel.duplicatesSelectedCount) archivos (\(ByteFormat.string(from: viewModel.duplicatesSelectedBytes))) a la Papelera.")
        }
    }

    private func groupCard(_ group: DuplicateGroup) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "doc.on.doc.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(Color(red: 0.88, green: 0.42, blue: 0.98))

                Text("\(group.files.count) copias idénticas")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundColor(AppTheme.primaryText)

                Text(ByteFormat.string(from: group.fileSizeBytes) + " c/u")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(AppTheme.mutedText)

                Text("SHA-256: \(group.shortHash)…")
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundColor(AppTheme.mutedText)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(AppTheme.subtleSurface))

                Spacer()

                Text("Recuperable: \(ByteFormat.string(from: group.reclaimableBytes))")
                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    .foregroundColor(Color(red: 0.98, green: 0.72, blue: 0.36))
            }
            .padding(.bottom, 2)

            ForEach(Array(group.files.enumerated()), id: \.element.id) { index, file in
                fileRow(groupID: group.id, file: file, isOriginal: index == 0)
            }
        }
        .glassCard(cornerRadius: 14, padding: 12)
    }

    private func fileRow(groupID: String, file: DuplicateFileItem, isOriginal: Bool) -> some View {
        HStack(spacing: 10) {
            Button {
                viewModel.toggleDuplicateFile(groupID: groupID, fileID: file.id)
            } label: {
                Image(systemName: file.isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 18))
                    .foregroundColor(file.isSelected ? Color(red: 0.96, green: 0.34, blue: 0.64) : .white.opacity(0.32))
            }
            .buttonStyle(.plain)

            Image(nsImage: NSWorkspace.shared.icon(forFile: file.url.path))
                .resizable()
                .scaledToFit()
                .frame(width: 24, height: 24)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(file.name)
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                        .foregroundColor(AppTheme.primaryText)
                        .lineLimit(1)

                    Text(file.folderLabel)
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundColor(AppTheme.primaryText.opacity(0.8))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(AppTheme.subtleSurface))

                    if isOriginal {
                        Text("Original sugerido")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundColor(Color(red: 0.24, green: 0.88, blue: 0.66))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(Color(red: 0.20, green: 0.82, blue: 0.62).opacity(0.18)))
                    }
                }

                Text(file.url.path)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(AppTheme.mutedText)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer()

            Button {
                NSWorkspace.shared.activateFileViewerSelecting([file.url])
            } label: {
                Image(systemName: "magnifyingglass.circle")
                    .font(.system(size: 15))
                    .foregroundColor(AppTheme.mutedText)
            }
            .buttonStyle(.plain)
            .help("Mostrar en Finder")
        }
        .padding(.vertical, 5)
        .padding(.horizontal, 8)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(AppTheme.subtleSurface))
    }
}
