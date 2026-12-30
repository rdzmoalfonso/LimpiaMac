import SwiftUI
import AppKit

struct MenuBarView: View {
    @EnvironmentObject private var viewModel: AppViewModel
    @EnvironmentObject private var settings: SettingsStore
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismiss) private var dismiss

    @State private var hoveredAction: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header with explicit Close button
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(AppTheme.heroGradient)
                Text("LimpiaMac")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                Text("v1.1")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(.white.opacity(0.5))
                Spacer()
                Button {
                    closePopover()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundColor(.white.opacity(hoveredAction == "close" ? 0.9 : 0.45))
                }
                .buttonStyle(.plain)
                .onHover { hovering in hoveredAction = hovering ? "close" : nil }
                .help("Cerrar panel")
            }

            Divider().overlay(Color.white.opacity(0.12))

            // Live Metrics
            VStack(spacing: 9) {
                metricRow(
                    title: "CPU",
                    value: String(format: "%.0f%%", viewModel.systemMetrics.cpuUsagePercent),
                    fraction: viewModel.systemMetrics.cpuUsagePercent / 100.0,
                    color: Color(red: 0.94, green: 0.34, blue: 0.62)
                )

                metricRow(
                    title: "RAM",
                    value: "\(ByteFormat.string(from: viewModel.systemMetrics.memoryUsedBytes)) / \(ByteFormat.string(from: viewModel.systemMetrics.memoryTotalBytes))",
                    fraction: viewModel.systemMetrics.memoryUsedFraction,
                    color: Color(red: 0.56, green: 0.34, blue: 0.96)
                )

                metricRow(
                    title: "Disco libre",
                    value: ByteFormat.string(from: viewModel.systemMetrics.diskFreeBytes),
                    fraction: viewModel.systemMetrics.diskUsedFraction,
                    color: Color(red: 0.16, green: 0.78, blue: 0.94)
                )
            }

            Divider().overlay(Color.white.opacity(0.12))

            // Action Buttons (plain style with full hit target for 100% reliable clicks in MenuBarExtra)
            VStack(spacing: 6) {
                actionButton(
                    id: "open",
                    title: "Abrir LimpiaMac",
                    icon: "macwindow",
                    isPrimary: true
                ) {
                    openMainWindow()
                }

                actionButton(
                    id: "scan",
                    title: "Analizar ahora",
                    icon: "magnifyingglass"
                ) {
                    openMainWindow()
                    viewModel.selectedSection = .smartCare
                    viewModel.startScan()
                }

                actionButton(
                    id: "refresh",
                    title: "Actualizar métricas",
                    icon: "arrow.clockwise"
                ) {
                    viewModel.refreshSystemStatus()
                }

                Divider().overlay(Color.white.opacity(0.10)).padding(.vertical, 2)

                actionButton(
                    id: "hide",
                    title: "Ocultar de la barra de menú",
                    icon: "eye.slash"
                ) {
                    closePopover()
                    settings.showMenuBarIcon = false
                }

                actionButton(
                    id: "quit",
                    title: "Salir de LimpiaMac",
                    icon: "power",
                    isDestructive: true
                ) {
                    NSApp.terminate(nil)
                }
            }
        }
        .padding(14)
        .frame(width: 276)
        .background(
            LinearGradient(
                colors: [
                    Color(red: 0.13, green: 0.10, blue: 0.24),
                    Color(red: 0.09, green: 0.10, blue: 0.20)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .preferredColorScheme(.dark)
        .onAppear {
            viewModel.refreshSystemStatus()
        }
    }

    private func metricRow(title: String, value: String, fraction: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    .foregroundColor(.white.opacity(0.9))
                Spacer()
                Text(value)
                    .font(.system(size: 11, design: .rounded))
                    .foregroundColor(.white.opacity(0.65))
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.12))
                        .frame(height: 5)
                    Capsule()
                        .fill(color)
                        .frame(width: max(4, geo.size.width * min(1.0, max(0.0, fraction))), height: 5)
                }
            }
            .frame(height: 5)
        }
    }

    private func actionButton(
        id: String,
        title: String,
        icon: String,
        isPrimary: Bool = false,
        isDestructive: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        let isHovered = hoveredAction == id
        let textColor: Color = {
            if isPrimary { return .white }
            if isDestructive { return Color(red: 1.0, green: 0.50, blue: 0.52) }
            return .white.opacity(0.9)
        }()

        return Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: icon)
                    .font(.system(size: 12.5, weight: .semibold))
                    .frame(width: 18)
                Text(title)
                    .font(.system(size: 12.5, weight: isPrimary ? .semibold : .medium, design: .rounded))
                Spacer()
            }
            .foregroundColor(textColor)
            .padding(.horizontal, 10)
            .padding(.vertical, 7.5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(
                        isPrimary
                            ? AnyShapeStyle(AppTheme.heroGradient)
                            : AnyShapeStyle(Color.white.opacity(isHovered ? 0.14 : 0.06))
                    )
                    .opacity(isPrimary && isHovered ? 0.92 : 1.0)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            hoveredAction = hovering ? id : nil
        }
    }

    private func closePopover() {
        dismiss()
        if let keyWin = NSApp.keyWindow, keyWin.title != "LimpiaMac" {
            keyWin.orderOut(nil)
        }
    }

    private func openMainWindow() {
        closePopover()

        DispatchQueue.main.async {
            if let existing = NSApp.windows.first(where: { $0.title == "LimpiaMac" && $0.canBecomeMain }) {
                existing.deminiaturize(nil)
                existing.makeKeyAndOrderFront(nil)
                existing.orderFrontRegardless()
            } else {
                openWindow(id: "main")
            }
            NSApp.activate(ignoringOtherApps: true)
        }
    }
}
