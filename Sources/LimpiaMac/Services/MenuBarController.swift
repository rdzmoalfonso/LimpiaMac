import AppKit
import SwiftUI

@MainActor
final class MenuBarController: NSObject, NSMenuDelegate {
    private var statusItem: NSStatusItem?
    private weak var viewModel: AppViewModel?
    private weak var settings: SettingsStore?
    private let monitor = SystemMonitorService()

    private let menu = NSMenu()
    private let cpuItem = NSMenuItem(title: "CPU: —", action: nil, keyEquivalent: "")
    private let ramItem = NSMenuItem(title: "RAM: —", action: nil, keyEquivalent: "")
    private let diskItem = NSMenuItem(title: "Disco libre: —", action: nil, keyEquivalent: "")
    private let scheduleItem = NSMenuItem(title: "Limpieza programada: Desactivada", action: nil, keyEquivalent: "")

    init(viewModel: AppViewModel, settings: SettingsStore) {
        self.viewModel = viewModel
        self.settings = settings
        super.init()
        setupMenu()
        updateVisibility(show: settings.showMenuBarIcon)
    }

    func updateVisibility(show: Bool) {
        if show {
            if statusItem == nil {
                let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
                if let button = item.button {
                    button.image = NSImage(systemSymbolName: "sparkles", accessibilityDescription: "LimpiaMac")
                    button.imagePosition = .imageLeading
                    button.title = " \(ByteFormat.string(from: viewModel?.diskSnapshot.freeBytes ?? 0))"
                }
                item.menu = menu
                statusItem = item
            }
            refreshLabel()
        } else {
            if let item = statusItem {
                NSStatusBar.system.removeStatusItem(item)
                statusItem = nil
            }
        }
    }

    func refreshLabel() {
        guard let button = statusItem?.button, let vm = viewModel else { return }
        button.title = " \(ByteFormat.string(from: vm.diskSnapshot.freeBytes))"
    }

    private func setupMenu() {
        menu.delegate = self

        let header = NSMenuItem(title: "LimpiaMac v1.4", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        menu.addItem(.separator())

        cpuItem.isEnabled = false
        ramItem.isEnabled = false
        diskItem.isEnabled = false
        scheduleItem.isEnabled = false
        menu.addItem(cpuItem)
        menu.addItem(ramItem)
        menu.addItem(diskItem)
        menu.addItem(scheduleItem)

        menu.addItem(.separator())

        let openItem = NSMenuItem(title: "Abrir LimpiaMac", action: #selector(openMainWindow), keyEquivalent: "o")
        openItem.target = self
        menu.addItem(openItem)

        let scanItem = NSMenuItem(title: "Analizar ahora", action: #selector(startScan), keyEquivalent: "r")
        scanItem.target = self
        menu.addItem(scanItem)

        menu.addItem(.separator())

        let hideItem = NSMenuItem(title: "Ocultar de la barra de menú", action: #selector(hideMenuBar), keyEquivalent: "")
        hideItem.target = self
        menu.addItem(hideItem)

        let quitItem = NSMenuItem(title: "Salir de LimpiaMac", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
    }

    // NSMenuDelegate — updates CPU/RAM/Disk live only when the user actually opens the menu!
    func menuWillOpen(_ menu: NSMenu) {
        let metrics = monitor.sample()
        cpuItem.title = String(format: "CPU: %.0f%%", metrics.cpuUsagePercent)
        ramItem.title = "RAM: \(ByteFormat.string(from: metrics.memoryUsedBytes)) / \(ByteFormat.string(from: metrics.memoryTotalBytes))"
        diskItem.title = "Disco libre: \(ByteFormat.string(from: metrics.diskFreeBytes))"
        if let settings = settings, settings.scheduleFrequency != .disabled,
           let next = settings.formattedNextScheduledRun {
            scheduleItem.title = "Próxima: \(next)"
            scheduleItem.isHidden = false
        } else {
            scheduleItem.isHidden = true
        }
        viewModel?.systemMetrics = metrics
        viewModel?.diskSnapshot = DiskUsageSnapshot(totalBytes: metrics.diskTotalBytes, freeBytes: metrics.diskFreeBytes)
        refreshLabel()
    }

    @objc private func openMainWindow() {
        NSApp.activate(ignoringOtherApps: true)
        if let window = NSApp.windows.first(where: { $0.canBecomeMain && $0.isVisible })
            ?? NSApp.windows.first(where: { $0.canBecomeMain }) {
            window.deminiaturize(nil)
            window.makeKeyAndOrderFront(nil)
        }
    }

    @objc private func startScan() {
        openMainWindow()
        viewModel?.selectedSection = .smartCare
        viewModel?.startScan()
    }

    @objc private func hideMenuBar() {
        settings?.showMenuBarIcon = false
        updateVisibility(show: false)
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}
