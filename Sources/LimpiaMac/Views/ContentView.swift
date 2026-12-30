import SwiftUI
import AppKit

struct ContentView: View {
    @EnvironmentObject private var viewModel: AppViewModel

    var body: some View {
        ZStack {
            AppTheme.windowBackground
                .ignoresSafeArea()

            // Subtle ambient color orbs for depth
            GeometryReader { proxy in
                Circle()
                    .fill(Color(red: 0.94, green: 0.24, blue: 0.58).opacity(0.16))
                    .frame(width: 420, height: 420)
                    .blur(radius: 90)
                    .offset(x: proxy.size.width * 0.58, y: -120)

                Circle()
                    .fill(Color(red: 0.22, green: 0.62, blue: 0.98).opacity(0.14))
                    .frame(width: 380, height: 380)
                    .blur(radius: 100)
                    .offset(x: proxy.size.width * 0.15, y: proxy.size.height * 0.65)
            }
            .allowsHitTesting(false)

            HStack(spacing: 0) {
                SidebarView()
                    .frame(width: 260)
                    .frame(maxHeight: .infinity)

                Divider()
                    .overlay(AppTheme.dividerColor)

                Group {
                    switch viewModel.selectedSection {
                    case .smartCare:
                        SmartCareView()
                    case .caches:
                        CategoryDetailView(category: .caches)
                    case .logsAndJunk:
                        CategoryDetailView(category: .logsAndJunk)
                    case .trash:
                        CategoryDetailView(category: .trash)
                    case .developer:
                        CategoryDetailView(category: .developer)
                    case .uninstaller:
                        UninstallerView()
                    case .orphanedLeftovers:
                        OrphanedLeftoversView()
                    case .largeFiles:
                        LargeFilesView()
                    case .spaceLens:
                        SpaceLensView()
                    case .performance:
                        PerformanceView()
                    case .duplicates:
                        DuplicatesView()
                    case .settings:
                        SettingsView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .animation(.easeInOut(duration: 0.2), value: viewModel.selectedSection)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
        }
        .onAppear {
            viewModel.refreshSystemStatus()
            viewModel.checkForDownloadedInstallersIfNeeded()
            viewModel.autoCheckForUpdatesIfNeeded()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            viewModel.checkForDownloadedInstallersIfNeeded()
            Task {
                await viewModel.refreshNotificationStatus()
                viewModel.evaluateScheduledTasksIfNeeded()
            }
        }
        .alert("¿Eliminar permanentemente?", isPresented: $viewModel.showConfirmPermanentDelete) {
            Button("Cancelar", role: .cancel) {
                viewModel.cancelPermanentDelete()
            }
            Button("Eliminar definitivamente", role: .destructive) {
                viewModel.confirmPermanentDelete()
            }
        } message: {
            Text("Los elementos seleccionados se borrarán de forma permanente y no podrán recuperarse desde la Papelera.")
        }
    }
}
