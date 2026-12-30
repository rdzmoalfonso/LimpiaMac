import SwiftUI

@main
struct LimpiaMacApp: App {
    @StateObject private var settings: SettingsStore
    @StateObject private var viewModel: AppViewModel

    init() {
        let store = SettingsStore()
        _settings = StateObject(wrappedValue: store)
        _viewModel = StateObject(wrappedValue: AppViewModel(settings: store))
    }

    var body: some Scene {
        WindowGroup("LimpiaMac", id: "main") {
            ContentView()
                .environmentObject(viewModel)
                .environmentObject(settings)
                .frame(minWidth: 980, minHeight: 650)
                .preferredColorScheme(.dark)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1140, height: 740)
        .commands {
            CommandGroup(after: .appInfo) {
                Button("Analizar ahora") {
                    viewModel.selectedSection = .smartCare
                    viewModel.startScan()
                }
                .keyboardShortcut("r", modifiers: .command)
            }
        }

        MenuBarExtra(isInserted: $settings.showMenuBarIcon) {
            MenuBarView()
                .environmentObject(viewModel)
                .environmentObject(settings)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "sparkles")
                Text(ByteFormat.string(from: viewModel.systemMetrics.diskFreeBytes))
            }
        }
        .menuBarExtraStyle(.window)
    }
}
