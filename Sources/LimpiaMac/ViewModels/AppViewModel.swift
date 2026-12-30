import Foundation
import SwiftUI
import AppKit
import Combine

@MainActor
final class AppViewModel: ObservableObject {
    @Published var selectedSection: SidebarSection = .smartCare
    @Published var phase: AppPhase = .idle
    @Published var items: [CleanableItem] = []

    @Published var diskSnapshot: DiskUsageSnapshot = DiskUsageSnapshot(totalBytes: 0, freeBytes: 0)
    @Published var hasFullDiskAccess: Bool = false
    @Published var systemMetrics: SystemMetricsSnapshot = SystemMetricsSnapshot()

    @Published var scanStatusMessage: String = "Listo para analizar tu Mac"
    @Published var scanProgress: Double = 0
    @Published var completedCategories: Set<CleaningCategory> = []

    @Published var cleanStatusMessage: String = ""
    @Published var cleanProgress: Double = 0
    @Published var lastSummary: CleanupSummary?
    @Published var showConfirmPermanentDelete: Bool = false

    // v1.1: Uninstaller state
    @Published var installedApps: [InstalledAppItem] = []
    @Published var isScanningApps: Bool = false
    @Published var appsScannedOnce: Bool = false
    @Published var selectedAppID: String?
    @Published var uninstallMessage: String?
    @Published var uninstallHadFailures: Bool = false
    @Published var uninstallNeedsPermissions: Bool = false

    // v1.1: Large Files state
    @Published var largeFiles: [LargeFileItem] = []
    @Published var isScanningLargeFiles: Bool = false
    @Published var largeFilesScannedOnce: Bool = false
    @Published var largeFileThresholdMB: Int = 100
    @Published var largeFilesMessage: String?

    let settings: SettingsStore
    private let scanner = ScannerService()
    private let cleaner = CleanerService()
    private let uninstaller = UninstallerService()
    private let largeFilesService = LargeFilesService()
    private let monitor = SystemMonitorService()
    private var monitorTimer: Timer?
    private var menuBarController: MenuBarController?
    private var menuBarCancellable: AnyCancellable?

    init(settings: SettingsStore) {
        self.settings = settings
    }

    func attachMenuBarIfNeeded() {
        guard menuBarController == nil else { return }
        let controller = MenuBarController(viewModel: self, settings: settings)
        menuBarController = controller
        menuBarCancellable = settings.$showMenuBarIcon
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak controller] show in
                controller?.updateVisibility(show: show)
            }
        startMetricsTimer()
    }

    // MARK: - Computed Metrics

    var totalFoundBytes: Int64 {
        items.reduce(0) { $0 + $1.sizeBytes }
    }

    var totalSelectedBytes: Int64 {
        items.filter(\.isSelected).reduce(0) { $0 + $1.sizeBytes }
    }

    var totalSelectedCount: Int {
        items.filter(\.isSelected).count
    }

    var largeFilesSelectedBytes: Int64 {
        largeFiles.filter(\.isSelected).reduce(0) { $0 + $1.sizeBytes }
    }

    var largeFilesSelectedCount: Int {
        largeFiles.filter(\.isSelected).count
    }

    func items(for category: CleaningCategory) -> [CleanableItem] {
        items.filter { $0.category == category }
    }

    func foundBytes(for category: CleaningCategory) -> Int64 {
        items(for: category).reduce(0) { $0 + $1.sizeBytes }
    }

    func selectedBytes(for category: CleaningCategory) -> Int64 {
        items(for: category).filter(\.isSelected).reduce(0) { $0 + $1.sizeBytes }
    }

    func selectedCount(for category: CleaningCategory) -> Int {
        items(for: category).filter(\.isSelected).count
    }

    // MARK: - System Metrics

    func refreshSystemStatus() {
        diskSnapshot = DiskInfoService.currentSnapshot()
        hasFullDiskAccess = DiskInfoService.hasFullDiskAccess()
        systemMetrics = monitor.sample()
        menuBarController?.refreshLabel()
    }

    private func startMetricsTimer() {
        monitorTimer?.invalidate()
        monitorTimer = Timer.scheduledTimer(withTimeInterval: 15.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self = self else { return }
                let snap = DiskInfoService.currentSnapshot()
                self.diskSnapshot = snap
                self.menuBarController?.refreshLabel()
            }
        }
    }

    // MARK: - Smart Care Actions

    func startScan() {
        guard phase != .scanning && phase != .cleaning else { return }
        refreshSystemStatus()
        phase = .scanning
        items = []
        lastSummary = nil
        completedCategories = []
        scanProgress = 0.08
        scanStatusMessage = "Iniciando análisis de tu Mac..."

        let excluded = settings.excludedPaths
        let minSize = settings.minimumItemSizeBytes
        let totalCategories = Double(CleaningCategory.allCases.count)

        Task {
            let found = await scanner.scanAll(
                excludedPaths: excluded,
                minimumItemSizeBytes: minSize
            ) { [weak self] update in
                Task { @MainActor in
                    guard let self = self else { return }
                    self.scanStatusMessage = update.message
                    if update.partialItemsCount > 0 || update.message.contains(":") {
                        self.completedCategories.insert(update.category)
                        self.scanProgress = max(
                            self.scanProgress,
                            min(0.95, Double(self.completedCategories.count) / totalCategories)
                        )
                    }
                }
            }

            self.scanProgress = 1.0
            self.items = found
            self.scanStatusMessage = found.isEmpty
                ? "Tu Mac está impecable"
                : "Se encontraron \(ByteFormat.string(from: self.totalFoundBytes)) para revisar"
            self.phase = .results
        }
    }

    func requestCleanAll() {
        let targets = items.filter(\.isSelected)
        guard !targets.isEmpty else { return }
        if settings.deleteMode == .deletePermanently {
            showConfirmPermanentDelete = true
        } else {
            executeClean(targets: targets)
        }
    }

    func requestClean(category: CleaningCategory) {
        let targets = items.filter { $0.category == category && $0.isSelected }
        guard !targets.isEmpty else { return }
        if settings.deleteMode == .deletePermanently || category == .trash {
            showConfirmPermanentDelete = true
            pendingCategoryForPermanentDelete = category
        } else {
            executeClean(targets: targets)
        }
    }

    private var pendingCategoryForPermanentDelete: CleaningCategory?

    func confirmPermanentDelete() {
        let targets: [CleanableItem]
        if let cat = pendingCategoryForPermanentDelete {
            targets = items.filter { $0.category == cat && $0.isSelected }
        } else {
            targets = items.filter(\.isSelected)
        }
        pendingCategoryForPermanentDelete = nil
        executeClean(targets: targets)
    }

    func cancelPermanentDelete() {
        pendingCategoryForPermanentDelete = nil
    }

    private func executeClean(targets: [CleanableItem]) {
        guard !targets.isEmpty, phase != .cleaning else { return }
        phase = .cleaning
        cleanProgress = 0.02
        cleanStatusMessage = "Preparando limpieza segura..."
        let mode = settings.deleteMode

        Task {
            let summary = await cleaner.clean(items: targets, mode: mode) { [weak self] update in
                Task { @MainActor in
                    guard let self = self else { return }
                    self.cleanProgress = Double(update.currentIndex) / Double(max(1, update.totalCount))
                    self.cleanStatusMessage = "Limpiando \(update.currentItemName)..."
                }
            }

            let cleanedIDs = Set(targets.map(\.id))
            self.items.removeAll { item in
                cleanedIDs.contains(item.id) && !FileManager.default.fileExists(atPath: item.path.path)
            }
            self.lastSummary = summary
            self.refreshSystemStatus()
            self.settings.recordCleanup(
                freedBytes: summary.freedBytes,
                itemsCount: summary.cleanedItemsCount,
                mode: mode
            )
            self.cleanProgress = 1.0
            self.phase = .completed
            self.selectedSection = .smartCare
        }
    }

    func toggleItemSelection(id: String) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        items[idx].isSelected.toggle()
    }

    func setCategorySelection(_ category: CleaningCategory, selected: Bool) {
        for idx in items.indices where items[idx].category == category {
            items[idx].isSelected = selected
        }
    }

    func revealInFinder(_ item: CleanableItem) {
        NSWorkspace.shared.activateFileViewerSelecting([item.path])
    }

    func excludeItem(_ item: CleanableItem) {
        settings.addExclusion(item.path.path)
        items.removeAll { $0.id == item.id }
    }

    // MARK: - v1.1 Uninstaller Actions

    func scanInstalledApps() {
        guard !isScanningApps else { return }
        isScanningApps = true
        uninstallMessage = nil
        uninstallHadFailures = false
        uninstallNeedsPermissions = false
        let excluded = settings.excludedPaths

        Task {
            let apps = await uninstaller.scanInstalledApps(excludedPaths: excluded)
            self.installedApps = apps
            self.appsScannedOnce = true
            self.isScanningApps = false
            if self.selectedAppID == nil || !apps.contains(where: { $0.id == self.selectedAppID }) {
                self.selectedAppID = apps.first?.id
            }
        }
    }

    func toggleLeftover(appID: String, leftoverID: String) {
        guard let appIdx = installedApps.firstIndex(where: { $0.id == appID }),
              let leftIdx = installedApps[appIdx].leftovers.firstIndex(where: { $0.id == leftoverID }) else {
            return
        }
        installedApps[appIdx].leftovers[leftIdx].isSelected.toggle()
    }

    func uninstallApp(id: String) {
        guard let app = installedApps.first(where: { $0.id == id }) else { return }
        Task {
            let result = await uninstaller.uninstall(app: app)
            self.refreshSystemStatus()
            if result.removedCount > 0 {
                self.settings.recordCleanup(
                    freedBytes: result.freedBytes,
                    itemsCount: result.removedCount,
                    mode: .moveToTrash
                )
            }
            if !FileManager.default.fileExists(atPath: app.appURL.path) {
                self.installedApps.removeAll { $0.id == app.id }
                if self.selectedAppID == app.id {
                    self.selectedAppID = self.installedApps.first?.id
                }
            }
            if result.failures.isEmpty {
                self.uninstallHadFailures = false
                self.uninstallNeedsPermissions = false
                let adminNote = result.usedAdminElevation ? " (con autorización de administrador)" : ""
                self.uninstallMessage = "Se movió \(app.name) y sus restos a la Papelera (\(ByteFormat.string(from: result.freedBytes)))\(adminNote)."
            } else {
                self.uninstallHadFailures = true
                self.uninstallNeedsPermissions = result.needsPrivacyPermission
                let prefix = result.removedCount > 0
                    ? "Se movieron \(result.removedCount) elementos, pero algunos quedaron protegidos: "
                    : "No se pudieron mover algunos elementos: "
                self.uninstallMessage = prefix + result.failures.joined(separator: "; ")
            }
        }
    }

    // MARK: - v1.1 Large Files Actions

    func scanLargeFiles() {
        guard !isScanningLargeFiles else { return }
        isScanningLargeFiles = true
        largeFilesMessage = nil
        let minBytes = Int64(largeFileThresholdMB) * 1024 * 1024
        let excluded = settings.excludedPaths

        Task {
            let files = await largeFilesService.scan(minimumBytes: minBytes, excludedPaths: excluded)
            self.largeFiles = files
            self.largeFilesScannedOnce = true
            self.isScanningLargeFiles = false
        }
    }

    func toggleLargeFileSelection(id: String) {
        guard let idx = largeFiles.firstIndex(where: { $0.id == id }) else { return }
        largeFiles[idx].isSelected.toggle()
    }

    func moveSelectedLargeFilesToTrash() {
        let targets = largeFiles.filter(\.isSelected)
        guard !targets.isEmpty else { return }

        Task {
            let result = await largeFilesService.moveToTrash(items: targets)
            let targetIDs = Set(targets.map(\.id))
            self.largeFiles.removeAll { item in
                targetIDs.contains(item.id) && !FileManager.default.fileExists(atPath: item.url.path)
            }
            self.refreshSystemStatus()
            if result.removedCount > 0 {
                self.settings.recordCleanup(
                    freedBytes: result.freedBytes,
                    itemsCount: result.removedCount,
                    mode: .moveToTrash
                )
            }
            self.largeFilesMessage = result.failures.isEmpty
                ? "Se movieron \(result.removedCount) archivos a la Papelera (\(ByteFormat.string(from: result.freedBytes)))."
                : "Algunos archivos no pudieron moverse: \(result.failures.count)."
        }
    }

    func resetToIdle() {
        phase = .idle
        items = []
        lastSummary = nil
        scanProgress = 0
        cleanProgress = 0
        scanStatusMessage = "Listo para analizar tu Mac"
        refreshSystemStatus()
    }
}
