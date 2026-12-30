import SwiftUI
import AppKit

struct SpaceLensView: View {
    @EnvironmentObject private var viewModel: AppViewModel
    @State private var nodeToTrash: SpaceLensNode?

    private let tilePalette: [LinearGradient] = [
        LinearGradient(colors: [Color(red: 0.96, green: 0.30, blue: 0.58), Color(red: 0.72, green: 0.24, blue: 0.96)], startPoint: .topLeading, endPoint: .bottomTrailing),
        LinearGradient(colors: [Color(red: 0.20, green: 0.66, blue: 0.98), Color(red: 0.32, green: 0.40, blue: 0.98)], startPoint: .topLeading, endPoint: .bottomTrailing),
        LinearGradient(colors: [Color(red: 0.14, green: 0.82, blue: 0.66), Color(red: 0.16, green: 0.56, blue: 0.94)], startPoint: .topLeading, endPoint: .bottomTrailing),
        LinearGradient(colors: [Color(red: 0.98, green: 0.54, blue: 0.22), Color(red: 0.96, green: 0.28, blue: 0.44)], startPoint: .topLeading, endPoint: .bottomTrailing),
        LinearGradient(colors: [Color(red: 0.58, green: 0.34, blue: 0.98), Color(red: 0.34, green: 0.52, blue: 0.98)], startPoint: .topLeading, endPoint: .bottomTrailing),
        LinearGradient(colors: [Color(red: 0.98, green: 0.70, blue: 0.22), Color(red: 0.96, green: 0.44, blue: 0.26)], startPoint: .topLeading, endPoint: .bottomTrailing)
    ]

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 16) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(LinearGradient(
                            colors: [Color(red: 0.18, green: 0.78, blue: 0.88), Color(red: 0.46, green: 0.36, blue: 0.98)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ))
                        .frame(width: 56, height: 56)
                        .shadow(color: Color(red: 0.26, green: 0.62, blue: 0.96).opacity(0.42), radius: 10, y: 4)
                    Image(systemName: "circle.grid.cross.fill")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundColor(.white)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("Space Lens")
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundColor(AppTheme.primaryText)
                    Text("Mapa visual interactivo para explorar qué carpetas ocupan más espacio.")
                        .font(.system(size: 12.5))
                        .foregroundColor(AppTheme.mutedText)
                }

                Spacer()

                Button("Elegir carpeta...") {
                    pickFolder()
                }
                .buttonStyle(SecondaryGlassButtonStyle())
                .disabled(viewModel.isScanningSpaceLens)

                Button {
                    viewModel.scanSpaceLens(url: viewModel.spaceLensCurrentURL)
                } label: {
                    Label(viewModel.spaceLensScannedOnce ? "Reanalizar" : "Escanear", systemImage: "magnifyingglass")
                }
                .buttonStyle(PrimaryGlowButtonStyle(isDisabled: viewModel.isScanningSpaceLens))
                .disabled(viewModel.isScanningSpaceLens)
            }
            .padding(.horizontal, 28)
            .padding(.top, 34)
            .padding(.bottom, 14)

            // Quick shortcuts & Breadcrumb navigation
            HStack(spacing: 8) {
                Button {
                    viewModel.navigateSpaceLensUp()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 12, weight: .semibold))
                }
                .buttonStyle(SecondaryGlassButtonStyle())
                .disabled(!viewModel.canNavigateSpaceLensUp || viewModel.isScanningSpaceLens)

                Text(viewModel.spaceLensCurrentURL.path)
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundColor(AppTheme.primaryText.opacity(0.85))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 8).fill(AppTheme.subtleSurface))

                Spacer()

                quickJumpButton(label: "Inicio", relativePath: nil)
                quickJumpButton(label: "Library", relativePath: "Library")
                quickJumpButton(label: "Descargas", relativePath: "Downloads")
                quickJumpButton(label: "Documentos", relativePath: "Documents")
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 12)

            if let msg = viewModel.spaceLensMessage {
                HStack(spacing: 8) {
                    Image(systemName: viewModel.spaceLensHadError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .foregroundColor(viewModel.spaceLensHadError ? Color(red: 1.0, green: 0.56, blue: 0.34) : Color(red: 0.22, green: 0.88, blue: 0.62))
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

            if viewModel.isScanningSpaceLens {
                VStack(spacing: 16) {
                    Spacer()
                    ProgressView(value: viewModel.spaceLensProgress)
                        .progressViewStyle(.linear)
                        .tint(Color(red: 0.24, green: 0.72, blue: 0.98))
                        .frame(width: 340)
                    Text(viewModel.spaceLensStatus)
                        .font(.system(size: 13.5, weight: .medium, design: .rounded))
                        .foregroundColor(AppTheme.mutedText)
                    Spacer()
                }
            } else if !viewModel.spaceLensScannedOnce {
                VStack(spacing: 12) {
                    Spacer()
                    Image(systemName: "circle.grid.cross.fill")
                        .font(.system(size: 46))
                        .foregroundStyle(LinearGradient(
                            colors: [Color(red: 0.18, green: 0.78, blue: 0.88), Color(red: 0.46, green: 0.36, blue: 0.98)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ))
                        .opacity(0.85)
                    Text("Visualiza tu almacenamiento de un vistazo")
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundColor(AppTheme.primaryText)
                    Text("Pulsa «Escanear» para mapear tu carpeta de inicio o elige cualquier carpeta para inspeccionar su peso.")
                        .font(.system(size: 13))
                        .foregroundColor(AppTheme.mutedText)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 460)
                    Spacer()
                }
            } else if viewModel.spaceLensNodes.isEmpty {
                VStack(spacing: 10) {
                    Spacer()
                    Image(systemName: "folder")
                        .font(.system(size: 42))
                        .foregroundColor(AppTheme.mutedText)
                    Text("Carpeta vacía o sin permisos de lectura")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundColor(AppTheme.primaryText)
                    Spacer()
                }
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        // Visual proportional treemap strip
                        visualMapSection

                        // Detailed list ordered by size
                        VStack(spacing: 8) {
                            ForEach(Array(viewModel.spaceLensNodes.enumerated()), id: \.element.id) { idx, node in
                                nodeRow(node, colorIndex: idx)
                            }
                        }
                    }
                    .padding(.horizontal, 28)
                    .padding(.vertical, 16)
                }
            }
        }
        .alert("¿Mover «\(nodeToTrash?.name ?? "")» a la Papelera?", isPresented: Binding(
            get: { nodeToTrash != nil },
            set: { if !$0 { nodeToTrash = nil } }
        )) {
            Button("Cancelar", role: .cancel) {
                nodeToTrash = nil
            }
            Button("Mover a la Papelera", role: .destructive) {
                if let node = nodeToTrash {
                    viewModel.moveSpaceLensNodeToTrash(node)
                }
                nodeToTrash = nil
            }
        } message: {
            Text("Se moverá este elemento (\(ByteFormat.string(from: nodeToTrash?.sizeBytes ?? 0))) a la Papelera.")
        }
    }

    private var visualMapSection: some View {
        let topNodes = Array(viewModel.spaceLensNodes.prefix(8))
        let topSum = topNodes.reduce(Int64(0)) { $0 + $1.sizeBytes }
        let restBytes = max(0, viewModel.spaceLensTotalBytes - topSum)

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Distribución visual")
                    .font(.system(size: 13.5, weight: .bold, design: .rounded))
                    .foregroundColor(AppTheme.primaryText)
                Spacer()
                Text("Total: \(ByteFormat.string(from: viewModel.spaceLensTotalBytes))")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundColor(AppTheme.mutedText)
            }

            // Proportional stacked bar (strictly constrained to geo.size.width)
            GeometryReader { geo in
                let spacing: CGFloat = 2
                let hasRest = restBytes > 0
                let totalSegments = topNodes.count + (hasRest ? 1 : 0)
                let totalSpacing = CGFloat(max(0, totalSegments - 1)) * spacing
                let availableWidth = max(0, geo.size.width - totalSpacing)
                let weightSum = max(0.0001, topNodes.reduce(0.0) { $0 + $1.fractionOfParent } + (hasRest ? Double(restBytes) / Double(max(1, viewModel.spaceLensTotalBytes)) : 0.0))

                HStack(spacing: spacing) {
                    ForEach(Array(topNodes.enumerated()), id: \.element.id) { idx, node in
                        let ratio = max(0.0, node.fractionOfParent / weightSum)
                        let width = max(0, availableWidth * CGFloat(ratio))
                        if width >= 1 {
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(tilePalette[idx % tilePalette.count])
                                .frame(width: width)
                                .help("\(node.name): \(ByteFormat.string(from: node.sizeBytes))")
                                .onTapGesture {
                                    if node.isDirectory {
                                        viewModel.scanSpaceLens(url: node.url)
                                    }
                                }
                        }
                    }
                    if hasRest {
                        let restRatio = max(0.0, (Double(restBytes) / Double(max(1, viewModel.spaceLensTotalBytes))) / weightSum)
                        let restWidth = max(0, availableWidth * CGFloat(restRatio))
                        if restWidth >= 1 {
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(AppTheme.subtleSurface)
                                .frame(width: restWidth)
                                .help("Otros: \(ByteFormat.string(from: restBytes))")
                        }
                    }
                }
                .frame(width: geo.size.width, height: 28, alignment: .leading)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
            .frame(height: 28)

            // Interactive bubble/tile grid for top folders
            let columns = [GridItem(.adaptive(minimum: 150), spacing: 10)]
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(Array(topNodes.prefix(6).enumerated()), id: \.element.id) { idx, node in
                    Button {
                        if node.isDirectory {
                            viewModel.scanSpaceLens(url: node.url)
                        } else {
                            NSWorkspace.shared.activateFileViewerSelecting([node.url])
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Image(systemName: node.isDirectory ? "folder.fill" : "doc.fill")
                                    .font(.system(size: 15))
                                    .foregroundColor(.white)
                                Spacer()
                                Text("\(Int((node.fractionOfParent * 100).rounded()))%")
                                    .font(.system(size: 10.5, weight: .bold, design: .rounded))
                                    .foregroundColor(.white.opacity(0.9))
                            }
                            Text(node.name)
                                .font(.system(size: 12.5, weight: .bold, design: .rounded))
                                .foregroundColor(.white)
                                .lineLimit(1)
                            Text(ByteFormat.string(from: node.sizeBytes))
                                .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                                .foregroundColor(.white.opacity(0.88))
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(tilePalette[idx % tilePalette.count])
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .glassCard(cornerRadius: 14, padding: 14)
    }

    private func nodeRow(_ node: SpaceLensNode, colorIndex: Int) -> some View {
        HStack(spacing: 12) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: node.url.path))
                .resizable()
                .scaledToFit()
                .frame(width: 24, height: 24)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(node.name)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundColor(AppTheme.primaryText)
                        .lineLimit(1)
                    Text(String(format: "%.1f%%", node.fractionOfParent * 100))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(AppTheme.mutedText)
                }

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(AppTheme.subtleSurface)
                            .frame(height: 5)
                        Capsule()
                            .fill(tilePalette[colorIndex % tilePalette.count])
                            .frame(width: max(4, geo.size.width * CGFloat(node.fractionOfParent)), height: 5)
                    }
                }
                .frame(height: 5)
            }

            Spacer()

            Text(ByteFormat.string(from: node.sizeBytes))
                .font(.system(size: 12.5, weight: .bold, design: .rounded))
                .foregroundColor(AppTheme.primaryText)
                .frame(width: 82, alignment: .trailing)

            if node.isDirectory {
                Button {
                    viewModel.scanSpaceLens(url: node.url)
                } label: {
                    Image(systemName: "arrow.right.circle.fill")
                        .font(.system(size: 16))
                        .foregroundColor(AppTheme.primaryText.opacity(0.65))
                }
                .buttonStyle(.plain)
                .help("Explorar carpeta")
            }

            Button {
                NSWorkspace.shared.activateFileViewerSelecting([node.url])
            } label: {
                Image(systemName: "magnifyingglass.circle")
                    .font(.system(size: 15))
                    .foregroundColor(AppTheme.primaryText.opacity(0.6))
            }
            .buttonStyle(.plain)
            .help("Mostrar en Finder")

            Button {
                nodeToTrash = node
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 13))
                    .foregroundColor(Color(red: 0.96, green: 0.36, blue: 0.44).opacity(0.85))
            }
            .buttonStyle(.plain)
            .help("Mover a la Papelera")
        }
        .glassCard(cornerRadius: 12, padding: 10)
    }

    private func quickJumpButton(label: String, relativePath: String?) -> some View {
        Button(label) {
            let home = FileManager.default.homeDirectoryForCurrentUser
            let target = relativePath.map { home.appendingPathComponent($0, isDirectory: true) } ?? home
            viewModel.scanSpaceLens(url: target)
        }
        .buttonStyle(SecondaryGlassButtonStyle())
        .disabled(viewModel.isScanningSpaceLens)
    }

    private func pickFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Explorar"
        if panel.runModal() == .OK, let url = panel.url {
            viewModel.scanSpaceLens(url: url)
        }
    }
}
