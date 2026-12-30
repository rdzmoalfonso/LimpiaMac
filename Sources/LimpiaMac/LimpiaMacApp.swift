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
        WindowGroup {
            ContentView()
                .environmentObject(viewModel)
                .environmentObject(settings)
                .frame(minWidth: 960, minHeight: 640)
                .preferredColorScheme(.dark)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1120, height: 720)
        .commands {
            CommandGroup(after: .appInfo) {
                Button("Analizar ahora") {
                    viewModel.selectedSection = .smartCare
                    viewModel.startScan()
                }
                .keyboardShortcut("r", modifiers: .command)
            }
        }
    }
}
