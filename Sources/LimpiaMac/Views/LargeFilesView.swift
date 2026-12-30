import SwiftUI
import AppKit

struct LargeFilesView: View {
    @EnvironmentObject private var viewModel: AppViewModel
    @State private var searchText: String = ""
    @State private var showConfirmTrash: Bool = false

    private let thresholds = [50, 100, 250, 500, 1024]

    private var filteredFiles: [LargeFileItem] {
        let q = searchText.trimmingCharacters(in: .whitespaces).lowercased()
        if q.isEmpty { return viewModel.largeFiles }
        return viewModel.largeFiles.filter {
            $0.name.lowercased().contains(q) || $0.folderLabel.lowercased().contains(q)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 16) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(LinearGradient(
                            colors: [Color(red: 0.98, green: 0.62, blue: 0.22), Color(red: 0.96, green: 0.34, blue: 0.44)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ))
                        .frame(width: 56, height: 56)
                        .shadow(color: Color(red: 0.96, green: 0.48, blue: 0.24).opacity(0.45), radius: 10, y: 4)
                    Image(systemName: "externaldrive.badge.timemachine")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundColor(.white)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("Archivos Grandes y Antiguos")
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundColor(AppTheme.primaryText)
                    Text("Encuentra archivos pesados en Descargas, Documentos, Escritorio, Videos e Imágenes.")
                        .font(.system(size: 12.5))
                        .foregroundColor(AppTheme.mutedText)
                }

                Spacer()

                Button {
                    viewModel.scanLargeFiles()
                } label: {
                    Label(viewModel.largeFilesScannedOnce ? "Reanalizar" : "Buscar archivos", systemImage: "magnifyingglass")
                }
                .buttonStyle(PrimaryGlowButtonStyle(isDisabled: viewModel.isScanningLargeFiles))
                .disabled(viewModel.isScanningLargeFiles)
            }
            .padding(.horizontal, 28)
            .padding(.top, 34)
            .padding(.bottom, 16)

            // Toolbar
            HStack(spacing: 10) {
                Text("Tamaño mínimo:")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(AppTheme.mutedText)

                Picker("Tamaño mínimo", selection: $viewModel.largeFileThresholdMB) {
                    ForEach(thresholds, id: \.self) { mb in
                        Text(mb >= 1024 ? "1 GB" : "\(mb) MB").tag(mb)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 300)

                if viewModel.largeFilesScannedOnce {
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
                    .frame(maxWidth: 200)
                }

                Spacer()
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 12)

            if let msg = viewModel.largeFilesMessage {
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

            if viewModel.isScanningLargeFiles {
                VStack(spacing: 14) {
                    Spacer()
                    ProgressView().scaleEffect(1.2)
                    Text("Buscando archivos mayores a \(viewModel.largeFileThresholdMB >= 1024 ? "1 GB" : "\(viewModel.largeFileThresholdMB) MB")...")
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .foregroundColor(AppTheme.mutedText)
                    Spacer()
                }
            } else if !viewModel.largeFilesScannedOnce {
                VStack(spacing: 12) {
                    Spacer()
                    Image(systemName: "doc.badge.gearshape.fill")
                        .font(.system(size: 46))
                        .foregroundStyle(LinearGradient(
                            colors: [Color(red: 0.98, green: 0.62, blue: 0.22), Color(red: 0.96, green: 0.34, blue: 0.44)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ))
                        .opacity(0.85)
                    Text("Localiza lo que más ocupa espacio")
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundColor(AppTheme.primaryText)
                    Text("Ningún archivo se marca automáticamente: tú decides exactamente qué mover a la Papelera.")
                        .font(.system(size: 13))
                        .foregroundColor(AppTheme.mutedText)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 440)
                    Spacer()
                }
            } else if filteredFiles.isEmpty {
                VStack(spacing: 10) {
                    Spacer()
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 44))
                        .foregroundStyle(AppTheme.successGradient)
                    Text("No se encontraron archivos tan grandes")
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundColor(AppTheme.primaryText)
                    Text("Prueba bajando el tamaño mínimo y pulsa «Reanalizar».")
                        .font(.system(size: 12.5))
                        .foregroundColor(AppTheme.mutedText)
                    Spacer()
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(filteredFiles) { file in
                            fileRow(file)
                        }
                    }
                    .padding(.horizontal, 28)
                    .padding(.vertical, 14)
                }

                Divider().overlay(AppTheme.dividerColor)
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(viewModel.largeFilesSelectedCount) seleccionados")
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
                            viewModel.largeFilesSelectedCount > 0
                                ? "Mover a la Papelera (\(ByteFormat.string(from: viewModel.largeFilesSelectedBytes)))"
                                : "Selecciona archivos",
                            systemImage: "trash"
                        )
                    }
                    .buttonStyle(PrimaryGlowButtonStyle(
                        gradient: LinearGradient(
                            colors: [Color(red: 0.98, green: 0.56, blue: 0.22), Color(red: 0.96, green: 0.30, blue: 0.44)],
                            startPoint: .leading,
                            endPoint: .trailing
                        ),
                        isDisabled: viewModel.largeFilesSelectedCount == 0
                    ))
                    .disabled(viewModel.largeFilesSelectedCount == 0)
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 14)
                .background(AppTheme.footerBarFill)
            }
        }
        .alert("¿Mover archivos seleccionados a la Papelera?", isPresented: $showConfirmTrash) {
            Button("Cancelar", role: .cancel) {}
            Button("Mover a la Papelera", role: .destructive) {
                viewModel.moveSelectedLargeFilesToTrash()
            }
        } message: {
            Text("Se moverán \(viewModel.largeFilesSelectedCount) archivos (\(ByteFormat.string(from: viewModel.largeFilesSelectedBytes))) a la Papelera.")
        }
    }

    private func fileRow(_ file: LargeFileItem) -> some View {
        HStack(spacing: 12) {
            Button {
                viewModel.toggleLargeFileSelection(id: file.id)
            } label: {
                Image(systemName: file.isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 19))
                    .foregroundColor(file.isSelected ? Color(red: 0.98, green: 0.56, blue: 0.26) : .white.opacity(0.32))
            }
            .buttonStyle(.plain)

            Image(nsImage: NSWorkspace.shared.icon(forFile: file.url.path))
                .resizable()
                .scaledToFit()
                .frame(width: 28, height: 28)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(file.name)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundColor(AppTheme.primaryText)
                        .lineLimit(1)

                    Text(file.folderLabel)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(AppTheme.primaryText.opacity(0.8))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(AppTheme.subtleSurface))

                    if let age = file.ageLabel {
                        Text(age)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(Color(red: 1.0, green: 0.78, blue: 0.30))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color(red: 1.0, green: 0.72, blue: 0.20).opacity(0.18)))
                    }
                }

                Text(file.url.path)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundColor(AppTheme.mutedText)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer()

            Text(ByteFormat.string(from: file.sizeBytes))
                .font(.system(size: 13.5, weight: .bold, design: .rounded))
                .foregroundColor(AppTheme.primaryText)

            Button {
                NSWorkspace.shared.activateFileViewerSelecting([file.url])
            } label: {
                Image(systemName: "magnifyingglass.circle")
                    .font(.system(size: 16))
                    .foregroundColor(AppTheme.mutedText)
            }
            .buttonStyle(.plain)
            .help("Mostrar en Finder")
        }
        .glassCard(cornerRadius: 12, padding: 11)
    }
}
