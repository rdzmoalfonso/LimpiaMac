import SwiftUI
import AppKit

struct MenuBarView: View {
    @EnvironmentObject private var viewModel: AppViewModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "sparkles")
                    .foregroundStyle(AppTheme.heroGradient)
                Text("LimpiaMac")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                Spacer()
                Text("v1.1")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(.secondary)
            }

            Divider()

            VStack(spacing: 8) {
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

            Divider()

            VStack(spacing: 6) {
                Button {
                    openMainWindow()
                } label: {
                    Label("Abrir LimpiaMac", systemImage: "macwindow")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.borderedProminent)

                Button {
                    openMainWindow()
                    viewModel.selectedSection = .smartCare
                    viewModel.startScan()
                } label: {
                    Label("Analizar ahora", systemImage: "magnifyingglass")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.bordered)

                Button {
                    viewModel.refreshSystemStatus()
                } label: {
                    Label("Actualizar métricas", systemImage: "arrow.clockwise")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.borderless)
                .font(.system(size: 12))
                .padding(.top, 2)

                Divider()

                Button("Salir de LimpiaMac") {
                    NSApplication.shared.terminate(nil)
                }
                .buttonStyle(.borderless)
                .font(.system(size: 12))
                .foregroundColor(.secondary)
            }
        }
        .padding(14)
        .frame(width: 260)
    }

    private func metricRow(title: String, value: String, fraction: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .font(.system(size: 11.5, weight: .semibold))
                Spacer()
                Text(value)
                    .font(.system(size: 11, design: .rounded))
                    .foregroundColor(.secondary)
            }
            ProgressView(value: min(1.0, max(0.0, fraction)))
                .tint(color)
        }
    }

    private func openMainWindow() {
        openWindow(id: "main")
        NSApplication.shared.activate(ignoringOtherApps: true)
    }
}
