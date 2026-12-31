import Foundation
import SwiftUI
import AppKit
import Combine
import UserNotifications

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

    // v1.2: Performance state
    @Published var launchAgents: [LaunchAgentItem] = []
    @Published var isLoadingLaunchAgents: Bool = false
    @Published var launchAgentsLoadedOnce: Bool = false
    @Published var launchAgentMessage: String?
    @Published var launchAgentHadError: Bool = false

    @Published var topProcesses: [ProcessUsageItem] = []
    @Published var isLoadingProcesses: Bool = false
    @Published var processMessage: String?
    @Published var processHadError: Bool = false

    @Published var runningMaintenanceTasks: Set<MaintenanceTaskKind> = []
    @Published var maintenanceResults: [MaintenanceTaskKind: MaintenanceTaskResult] = [:]

    // v1.2: Duplicates state
    @Published var duplicateGroups: [DuplicateGroup] = []
    @Published var isScanningDuplicates: Bool = false
    @Published var duplicatesScannedOnce: Bool = false
    @Published var duplicateMinSizeKB: Int = 1024 // 1 MB default
    @Published var duplicateScanProgress: Double = 0
    @Published var duplicateScanStatus: String = "Listo para buscar archivos duplicados"
    @Published var duplicatesMessage: String?

    // Orphaned App Leftovers state
    @Published var orphanedGroups: [OrphanedAppGroup] = []
    @Published var isScanningOrphaned: Bool = false
    @Published var orphanedScannedOnce: Bool = false
    @Published var orphanedMinSizeMB: Int = 1 // 1 MB default to cut plist noise
    @Published var orphanedScanProgress: Double = 0
    @Published var orphanedScanStatus: String = "Listo para buscar restos de apps eliminadas"
    @Published var orphanedMessage: String?
    @Published var orphanedHadFailures: Bool = false
    @Published var orphanedNeedsPermissions: Bool = false

    // Post-install installer cleanup prompt
    @Published var pendingInstallerFiles: [DownloadedInstallerItem] = []
    private var didCheckInstallers: Bool = false

    // v1.3: GitHub Releases Updater state
    @Published var availableUpdate: AppUpdateInfo?
    @Published var isCheckingUpdates: Bool = false
    @Published var isInstallingUpdate: Bool = false
    @Published var updateStatusMessage: String?
    @Published var updateHadError: Bool = false
    private var didAutoCheckUpdates: Bool = false

    // v1.3: Space Lens state
    @Published var spaceLensCurrentURL: URL = FileManager.default.homeDirectoryForCurrentUser
    @Published var spaceLensNodes: [SpaceLensNode] = []
    @Published var spaceLensTotalBytes: Int64 = 0
    @Published var isScanningSpaceLens: Bool = false
    @Published var spaceLensScannedOnce: Bool = false
    @Published var spaceLensProgress: Double = 0
    @Published var spaceLensStatus: String = "Listo para mapear tu almacenamiento"
    @Published var spaceLensMessage: String?
    @Published var spaceLensHadError: Bool = false

    // v1.4: Scheduling & Native Notifications state
    @Published var notificationAuthStatus: UNAuthorizationStatus = .notDetermined
    @Published var notificationStatusMessage: String?
    @Published var notificationHadError: Bool = false
    @Published var isRunningScheduledCleanup: Bool = false

    let settings: SettingsStore
    private let scanner = ScannerService()
    private let cleaner = CleanerService()
    private let uninstaller = UninstallerService()
    private let orphanedService = OrphanedLeftoversService()
    private let largeFilesService = LargeFilesService()
    private let spaceLensService = SpaceLensService()
    private let performanceService = PerformanceService()
    private let duplicatesService = DuplicatesService()
    private let updaterService = UpdaterService()
    private let notificationScheduler = NotificationSchedulerService()
    private let monitor = SystemMonitorService()
    private var monitorTimer: Timer?
    private var isSamplingProcesses: Bool = false
    private var menuBarController: MenuBarController?
    private var menuBarCancellable: AnyCancellable?
    private var didConfigureNotifications: Bool = false

    init(settings: SettingsStore) {
        self.settings = settings
    }

    func attachMenuBarIfNeeded() {
        configureNotificationsIfNeeded()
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
                self.evaluateScheduledTasksIfNeeded()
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
            if self.settings.notificationsEnabled && self.settings.notifyWhenCleanupCompletes && summary.cleanedItemsCount > 0 {
                self.notificationScheduler.sendCleanupCompletedNotification(
                    freedBytes: summary.freedBytes,
                    itemsCount: summary.cleanedItemsCount,
                    isScheduled: false
                )
            }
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

    // MARK: - v1.2 Performance Actions

    var enabledLaunchAgentsCount: Int {
        launchAgents.filter(\.isEnabled).count
    }

    func refreshLaunchAgents() {
        guard !isLoadingLaunchAgents else { return }
        isLoadingLaunchAgents = true
        launchAgentMessage = nil
        launchAgentHadError = false

        Task {
            let found = await performanceService.scanLaunchAgents()
            self.launchAgents = found
            self.launchAgentsLoadedOnce = true
            self.isLoadingLaunchAgents = false
        }
    }

    func toggleLaunchAgent(id: String) {
        guard let idx = launchAgents.firstIndex(where: { $0.id == id }) else { return }
        let target = launchAgents[idx]
        launchAgentMessage = nil
        launchAgentHadError = false

        Task {
            let result = await performanceService.toggleLaunchAgent(target)
            if let updated = result.updated,
               let currentIdx = self.launchAgents.firstIndex(where: { $0.id == id }) {
                self.launchAgents[currentIdx] = updated
                self.launchAgents.sort {
                    if $0.isEnabled != $1.isEnabled { return $0.isEnabled && !$1.isEnabled }
                    return $0.label.localizedCaseInsensitiveCompare($1.label) == .orderedAscending
                }
                if let note = result.errorMessage {
                    self.launchAgentHadError = false
                    self.launchAgentMessage = note
                } else {
                    self.launchAgentHadError = false
                    self.launchAgentMessage = updated.isEnabled
                        ? "Se activó «\(updated.label)»."
                        : "Se desactivó «\(updated.label)»."
                }
            } else {
                self.launchAgentHadError = true
                self.launchAgentMessage = result.errorMessage ?? "No se pudo cambiar el estado del agente."
            }
        }
    }

    func refreshTopProcesses(silent: Bool = false) {
        guard !isSamplingProcesses else { return }
        isSamplingProcesses = true
        if !silent {
            isLoadingProcesses = true
            processMessage = nil
            processHadError = false
        }

        Task {
            let list = await performanceService.sampleTopProcesses(limit: 40)
            self.topProcesses = list
            self.systemMetrics = self.monitor.sample()
            self.isLoadingProcesses = false
            self.isSamplingProcesses = false
        }
    }

    func terminateProcess(_ item: ProcessUsageItem, force: Bool = false) {
        Task {
            let res = await performanceService.terminateProcess(pid: item.pid, force: force)
            self.processHadError = !res.success
            self.processMessage = res.message
            if res.success {
                try? await Task.sleep(nanoseconds: 500_000_000)
                self.refreshTopProcesses(silent: true)
            }
        }
    }

    func runMaintenanceTask(_ kind: MaintenanceTaskKind) {
        guard !runningMaintenanceTasks.contains(kind) else { return }
        runningMaintenanceTasks.insert(kind)

        Task {
            let result = await performanceService.runMaintenanceTask(kind)
            self.maintenanceResults[kind] = result
            self.runningMaintenanceTasks.remove(kind)
        }
    }

    // MARK: - v1.2 Duplicates Actions

    var duplicatesReclaimableBytes: Int64 {
        duplicateGroups.reduce(0) { $0 + $1.reclaimableBytes }
    }

    var duplicatesSelectedBytes: Int64 {
        duplicateGroups.reduce(0) { $0 + $1.selectedBytes }
    }

    var duplicatesSelectedCount: Int {
        duplicateGroups.reduce(0) { acc, group in
            acc + group.files.filter(\.isSelected).count
        }
    }

    func scanDuplicates() {
        guard !isScanningDuplicates else { return }
        isScanningDuplicates = true
        duplicatesMessage = nil
        duplicateScanProgress = 0.04
        duplicateScanStatus = "Preparando búsqueda de duplicados..."
        let minBytes = Int64(duplicateMinSizeKB) * 1024
        let excluded = settings.excludedPaths

        Task {
            let groups = await duplicatesService.scan(
                minimumBytes: minBytes,
                excludedPaths: excluded
            ) { [weak self] update in
                Task { @MainActor in
                    guard let self = self else { return }
                    self.duplicateScanStatus = update.message
                    self.duplicateScanProgress = max(self.duplicateScanProgress, update.fraction)
                }
            }

            self.duplicateGroups = groups
            self.duplicatesScannedOnce = true
            self.isScanningDuplicates = false
            self.duplicateScanProgress = 1.0
            self.duplicateScanStatus = groups.isEmpty
                ? "No se encontraron archivos duplicados"
                : "Se encontraron \(groups.count) grupos de duplicados exactos"
        }
    }

    func toggleDuplicateFile(groupID: String, fileID: String) {
        guard let gIdx = duplicateGroups.firstIndex(where: { $0.id == groupID }),
              let fIdx = duplicateGroups[gIdx].files.firstIndex(where: { $0.id == fileID }) else {
            return
        }
        duplicateGroups[gIdx].files[fIdx].isSelected.toggle()
    }

    func autoSelectDuplicateCopies() {
        for gIdx in duplicateGroups.indices {
            // Keep the first file (oldest modified date) unselected, mark the rest
            for fIdx in duplicateGroups[gIdx].files.indices {
                duplicateGroups[gIdx].files[fIdx].isSelected = (fIdx > 0)
            }
        }
    }

    func clearDuplicateSelection() {
        for gIdx in duplicateGroups.indices {
            for fIdx in duplicateGroups[gIdx].files.indices {
                duplicateGroups[gIdx].files[fIdx].isSelected = false
            }
        }
    }

    func moveSelectedDuplicatesToTrash() {
        let targets = duplicateGroups.flatMap { $0.files.filter(\.isSelected) }
        guard !targets.isEmpty else { return }

        Task {
            let result = await duplicatesService.moveToTrash(items: targets)
            let targetIDs = Set(targets.map(\.id))

            for gIdx in self.duplicateGroups.indices {
                self.duplicateGroups[gIdx].files.removeAll { file in
                    targetIDs.contains(file.id) && !FileManager.default.fileExists(atPath: file.url.path)
                }
            }
            self.duplicateGroups.removeAll { $0.files.count < 2 }

            self.refreshSystemStatus()
            if result.removedCount > 0 {
                self.settings.recordCleanup(
                    freedBytes: result.freedBytes,
                    itemsCount: result.removedCount,
                    mode: .moveToTrash
                )
            }

            self.duplicatesMessage = result.failures.isEmpty
                ? "Se movieron \(result.removedCount) duplicados a la Papelera (\(ByteFormat.string(from: result.freedBytes)))."
                : "Se movieron \(result.removedCount) archivos; \(result.failures.count) no pudieron moverse."
        }
    }

    // MARK: - Orphaned App Leftovers Actions

    var orphanedTotalBytes: Int64 {
        orphanedGroups.reduce(0) { $0 + $1.totalSizeBytes }
    }

    var orphanedSelectedBytes: Int64 {
        orphanedGroups.reduce(0) { $0 + $1.selectedBytes }
    }

    var orphanedSelectedCount: Int {
        orphanedGroups.reduce(0) { acc, group in
            acc + group.items.filter(\.isSelected).count
        }
    }

    func scanOrphanedLeftovers() {
        guard !isScanningOrphaned else { return }
        isScanningOrphaned = true
        orphanedMessage = nil
        orphanedHadFailures = false
        orphanedNeedsPermissions = false
        orphanedScanProgress = 0.05
        orphanedScanStatus = "Preparando análisis de restos huérfanos..."

        let minBytes = Int64(orphanedMinSizeMB) * 1024 * 1024
        let excluded = settings.excludedPaths
        let runningApps = NSWorkspace.shared.runningApplications
        let runningBundleIDs = runningApps.compactMap(\.bundleIdentifier)
        let runningAppNames = runningApps.compactMap(\.localizedName)

        Task {
            let groups = await orphanedService.scan(
                minimumBytes: minBytes,
                excludedPaths: excluded,
                runningBundleIDs: runningBundleIDs,
                runningAppNames: runningAppNames
            ) { [weak self] update in
                Task { @MainActor in
                    guard let self = self else { return }
                    self.orphanedScanStatus = update.message
                    self.orphanedScanProgress = max(self.orphanedScanProgress, update.fraction)
                }
            }

            self.orphanedGroups = groups
            self.orphanedScannedOnce = true
            self.isScanningOrphaned = false
            self.orphanedScanProgress = 1.0
            self.orphanedScanStatus = groups.isEmpty
                ? "No se encontraron restos de aplicaciones eliminadas"
                : "Se encontraron \(ByteFormat.string(from: self.orphanedTotalBytes)) en \(groups.count) apps"
        }
    }

    func toggleOrphanedItem(groupID: String, itemID: String) {
        guard let gIdx = orphanedGroups.firstIndex(where: { $0.id == groupID }),
              let iIdx = orphanedGroups[gIdx].items.firstIndex(where: { $0.id == itemID }) else {
            return
        }
        orphanedGroups[gIdx].items[iIdx].isSelected.toggle()
    }

    func toggleOrphanedGroup(groupID: String) {
        guard let gIdx = orphanedGroups.firstIndex(where: { $0.id == groupID }) else { return }
        let targetState = !orphanedGroups[gIdx].allSelected
        for iIdx in orphanedGroups[gIdx].items.indices {
            orphanedGroups[gIdx].items[iIdx].isSelected = targetState
        }
    }

    func selectAllOrphaned(groupIDs: Set<String>? = nil) {
        for gIdx in orphanedGroups.indices {
            if let ids = groupIDs, !ids.contains(orphanedGroups[gIdx].id) {
                continue
            }
            for iIdx in orphanedGroups[gIdx].items.indices {
                orphanedGroups[gIdx].items[iIdx].isSelected = true
            }
        }
    }

    func selectAllOrphanedHighConfidence() {
        for gIdx in orphanedGroups.indices {
            for iIdx in orphanedGroups[gIdx].items.indices {
                if orphanedGroups[gIdx].items[iIdx].isHighConfidence {
                    orphanedGroups[gIdx].items[iIdx].isSelected = true
                }
            }
        }
    }

    func clearOrphanedSelection() {
        for gIdx in orphanedGroups.indices {
            for iIdx in orphanedGroups[gIdx].items.indices {
                orphanedGroups[gIdx].items[iIdx].isSelected = false
            }
        }
    }

    func excludeOrphanedItem(groupID: String, item: OrphanedLeftoverItem) {
        settings.addExclusion(item.url.path)
        guard let gIdx = orphanedGroups.firstIndex(where: { $0.id == groupID }) else { return }
        orphanedGroups[gIdx].items.removeAll { $0.id == item.id }
        if orphanedGroups[gIdx].items.isEmpty {
            orphanedGroups.remove(at: gIdx)
        }
    }

    func moveSelectedOrphanedToTrash() {
        let targets = orphanedGroups.flatMap { $0.items.filter(\.isSelected) }
        guard !targets.isEmpty else { return }

        Task {
            let result = await orphanedService.moveToTrash(items: targets)
            let targetIDs = Set(targets.map(\.id))

            for gIdx in self.orphanedGroups.indices {
                self.orphanedGroups[gIdx].items.removeAll { item in
                    targetIDs.contains(item.id) && !FileManager.default.fileExists(atPath: item.url.path)
                }
            }
            self.orphanedGroups.removeAll { $0.items.isEmpty }

            self.refreshSystemStatus()
            if result.removedCount > 0 {
                self.settings.recordCleanup(
                    freedBytes: result.freedBytes,
                    itemsCount: result.removedCount,
                    mode: .moveToTrash
                )
            }

            if result.failures.isEmpty {
                self.orphanedHadFailures = false
                self.orphanedNeedsPermissions = false
                let adminNote = result.usedAdminElevation ? " (con autorización de administrador)" : ""
                let label = result.removedCount == 1 ? "Se movió 1 resto" : "Se movieron \(result.removedCount) restos"
                self.orphanedMessage = "\(label) a la Papelera (\(ByteFormat.string(from: result.freedBytes)))\(adminNote)."
            } else {
                self.orphanedHadFailures = true
                self.orphanedNeedsPermissions = result.needsPrivacyPermission
                let prefix = result.removedCount > 0
                    ? "Se movieron \(result.removedCount) elementos, pero algunos quedaron protegidos: "
                    : "No se pudieron mover algunos elementos: "
                self.orphanedMessage = prefix + result.failures.joined(separator: "; ")
            }
        }
    }

    // MARK: - Post-Install Installer Cleanup

    var installerCleanupAlertMessage: String {
        let count = pendingInstallerFiles.count
        let total = pendingInstallerFiles.reduce(Int64(0)) { $0 + $1.sizeBytes }
        if count == 1, let first = pendingInstallerFiles.first {
            return "LimpiaMac ya está instalado en Aplicaciones. Se encontró «\(first.name)» (\(ByteFormat.string(from: first.sizeBytes))). ¿Quieres moverlo a la Papelera y expulsar la imagen de disco si está montada?"
        }
        return "LimpiaMac ya está instalado en Aplicaciones. Se encontraron \(count) instaladores descargados (\(ByteFormat.string(from: total))). ¿Quieres moverlos a la Papelera?"
    }

    func checkForDownloadedInstallersIfNeeded() {
        guard !didCheckInstallers else { return }

        Task {
            // Brief delay so the main window is attached and rendered before presenting the prompt
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            let scan = InstallerCleanupService.findPendingInstallers()
            guard scan.hadReadableDirectory else {
                // Downloads/Desktop permission wasn't granted yet; retry next time the app becomes active
                return
            }
            self.didCheckInstallers = true
            guard !scan.items.isEmpty else { return }
            self.pendingInstallerFiles = scan.items
            self.presentNativeInstallerCleanupAlert(items: scan.items)
        }
    }

    private func presentNativeInstallerCleanupAlert(items: [DownloadedInstallerItem]) {
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = items.count == 1
            ? "¿Mover instalador a la Papelera?"
            : "¿Mover instaladores a la Papelera?"
        alert.informativeText = installerCleanupAlertMessage
        alert.addButton(withTitle: "Mover a la Papelera")
        alert.addButton(withTitle: "Ahora no")

        let handleResponse: (NSApplication.ModalResponse) -> Void = { [weak self] response in
            guard let self = self else { return }
            if response == .alertFirstButtonReturn {
                self.movePendingInstallersToTrash()
            } else {
                self.dismissInstallerCleanup()
            }
        }

        if let window = NSApp.mainWindow ?? NSApp.windows.first(where: { $0.isVisible }) {
            alert.beginSheetModal(for: window, completionHandler: handleResponse)
        } else {
            let response = alert.runModal()
            handleResponse(response)
        }
    }

    func movePendingInstallersToTrash() {
        let items = pendingInstallerFiles
        guard !items.isEmpty else { return }
        InstallerCleanupService.markDismissed(items)
        pendingInstallerFiles = []

        Task {
            let result = InstallerCleanupService.moveToTrash(items)
            self.refreshSystemStatus()
            if result.removedCount > 0 {
                self.settings.recordCleanup(
                    freedBytes: result.freedBytes,
                    itemsCount: result.removedCount,
                    mode: .moveToTrash
                )
            }
        }
    }

    func dismissInstallerCleanup() {
        InstallerCleanupService.markDismissed(pendingInstallerFiles)
        pendingInstallerFiles = []
    }

    // MARK: - v1.3 GitHub Releases Updater Actions

    func autoCheckForUpdatesIfNeeded() {
        guard settings.autoCheckUpdates, !didAutoCheckUpdates else { return }
        didAutoCheckUpdates = true
        Task {
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            self.checkForUpdates(silent: true)
        }
    }

    func checkForUpdates(silent: Bool = false) {
        guard !isCheckingUpdates && !isInstallingUpdate else { return }
        isCheckingUpdates = true
        if !silent {
            updateStatusMessage = nil
            updateHadError = false
        }

        let token = settings.githubUpdateToken
        Task {
            let outcome = await updaterService.checkForUpdates(token: token)
            self.isCheckingUpdates = false
            switch outcome {
            case .upToDate(let label):
                self.availableUpdate = nil
                if !silent {
                    self.updateHadError = false
                    self.updateStatusMessage = "Tienes la versión más reciente: \(label)."
                }
            case .updateAvailable(let info):
                self.availableUpdate = info
                self.updateHadError = false
                self.updateStatusMessage = "Nueva versión disponible: \(info.tagName)."
            case .failed(let message):
                if !silent {
                    self.updateHadError = true
                    self.updateStatusMessage = message
                }
            }
        }
    }

    func installAvailableUpdate() {
        guard let update = availableUpdate, !isInstallingUpdate else { return }
        if update.zipAssetURL == nil && update.zipAssetAPIURL == nil {
            NSWorkspace.shared.open(update.pageURL)
            return
        }

        isInstallingUpdate = true
        updateHadError = false
        updateStatusMessage = "Descargando \(update.tagName)..."
        let token = settings.githubUpdateToken

        Task {
            let prep = await updaterService.downloadAndPrepareUpdate(update: update, token: token)
            switch prep {
            case .failure(let err):
                self.isInstallingUpdate = false
                self.updateHadError = true
                self.updateStatusMessage = err.message
            case .success(let payload):
                let scheduled = UpdaterService.scheduleReplaceAndRelaunch(
                    newAppURL: payload.appURL,
                    tempRoot: payload.tempRoot
                )
                if scheduled {
                    self.updateStatusMessage = "Instalando \(update.tagName) y reiniciando..."
                    NSApp.terminate(nil)
                } else {
                    self.isInstallingUpdate = false
                    self.updateHadError = true
                    self.updateStatusMessage = "Para actualizar automáticamente, mueve LimpiaMac.app a la carpeta Aplicaciones."
                    NSWorkspace.shared.open(update.pageURL)
                }
            }
        }
    }

    func openUpdatePage() {
        guard let url = availableUpdate?.pageURL else { return }
        NSWorkspace.shared.open(url)
    }

    // MARK: - v1.3 Space Lens Actions

    var canNavigateSpaceLensUp: Bool {
        let std = spaceLensCurrentURL.standardizedFileURL.path
        return std != "/" && !std.isEmpty
    }

    func scanSpaceLens(url: URL) {
        guard !isScanningSpaceLens else { return }
        spaceLensCurrentURL = url
        isScanningSpaceLens = true
        spaceLensMessage = nil
        spaceLensHadError = false
        spaceLensProgress = 0.04
        spaceLensStatus = "Analizando \(url.lastPathComponent)..."
        let excluded = settings.excludedPaths

        Task {
            let result = await spaceLensService.scanDirectory(
                url: url,
                excludedPaths: excluded
            ) { [weak self] update in
                Task { @MainActor in
                    guard let self = self else { return }
                    self.spaceLensStatus = update.message
                    self.spaceLensProgress = max(self.spaceLensProgress, update.fraction)
                }
            }

            self.spaceLensNodes = result.nodes
            self.spaceLensTotalBytes = result.totalBytes
            self.spaceLensScannedOnce = true
            self.isScanningSpaceLens = false
            self.spaceLensProgress = 1.0
        }
    }

    func navigateSpaceLensUp() {
        guard canNavigateSpaceLensUp else { return }
        let parent = spaceLensCurrentURL.deletingLastPathComponent()
        scanSpaceLens(url: parent)
    }

    func moveSpaceLensNodeToTrash(_ node: SpaceLensNode) {
        Task {
            let res = await spaceLensService.moveToTrash(node: node)
            self.spaceLensHadError = !res.success
            self.spaceLensMessage = res.message
            if res.success {
                self.refreshSystemStatus()
                self.settings.recordCleanup(
                    freedBytes: node.sizeBytes,
                    itemsCount: 1,
                    mode: .moveToTrash
                )
                self.scanSpaceLens(url: self.spaceLensCurrentURL)
            }
        }
    }

    // MARK: - v1.3 Weekly Reminder

    func dismissWeeklyReminder() {
        settings.reminderDismissedDate = Date()
    }

    // MARK: - v1.4 Scheduling & Native Notifications

    func configureNotificationsIfNeeded() {
        guard !didConfigureNotifications else { return }
        didConfigureNotifications = true

        notificationScheduler.onRequestOpenApp = { [weak self] in
            Task { @MainActor in
                self?.bringWindowToFront()
            }
        }
        notificationScheduler.onRequestScan = { [weak self] in
            Task { @MainActor in
                guard let self = self else { return }
                self.bringWindowToFront()
                self.selectedSection = .smartCare
                self.startScan()
            }
        }
        notificationScheduler.configure()

        Task {
            await self.refreshNotificationStatus()
            self.syncScheduledNotifications()
            self.evaluateScheduledTasksIfNeeded()
        }
    }

    func refreshNotificationStatus() async {
        let status = await notificationScheduler.refreshAuthorizationStatus()
        notificationAuthStatus = status
        if status == .denied && settings.notificationsEnabled {
            settings.notificationsEnabled = false
        }
    }

    func setNotificationsEnabled(_ enabled: Bool) {
        notificationStatusMessage = nil
        notificationHadError = false

        if !enabled {
            settings.notificationsEnabled = false
            syncScheduledNotifications()
            return
        }

        Task {
            let status = await notificationScheduler.refreshAuthorizationStatus()
            self.notificationAuthStatus = status

            if status == .authorized || status == .provisional {
                self.settings.notificationsEnabled = true
                self.syncScheduledNotifications()
                self.notificationStatusMessage = "Notificaciones nativas activadas."
                return
            }

            if status == .denied {
                self.settings.notificationsEnabled = false
                self.notificationHadError = true
                self.notificationStatusMessage = "Las notificaciones están desactivadas en Ajustes del Sistema."
                return
            }

            let granted = await notificationScheduler.requestAuthorization()
            self.notificationAuthStatus = await notificationScheduler.refreshAuthorizationStatus()
            if granted {
                self.settings.notificationsEnabled = true
                self.syncScheduledNotifications()
                self.notificationStatusMessage = "Permiso concedido. Ya recibirás avisos de LimpiaMac."
            } else {
                self.settings.notificationsEnabled = false
                self.notificationHadError = true
                self.notificationStatusMessage = "No se concedió el permiso de notificaciones."
            }
        }
    }

    func syncScheduledNotifications() {
        notificationScheduler.syncScheduledReminder(
            frequency: settings.scheduleFrequency,
            weekday: settings.scheduleWeekday,
            hour: settings.scheduleHour,
            minute: settings.scheduleMinute,
            notificationsEnabled: settings.notificationsEnabled
        )
    }

    func sendTestNotification() {
        notificationStatusMessage = nil
        notificationHadError = false
        Task {
            let status = await notificationScheduler.refreshAuthorizationStatus()
            self.notificationAuthStatus = status
            guard status == .authorized || status == .provisional else {
                self.notificationHadError = true
                self.notificationStatusMessage = "Activa los permisos de notificación primero."
                return
            }
            self.notificationScheduler.sendTestNotification()
            self.notificationStatusMessage = "Notificación de prueba enviada."
        }
    }

    func evaluateScheduledTasksIfNeeded() {
        checkLowDiskSpaceNotificationIfNeeded()

        guard settings.scheduleAutoClean,
              settings.scheduleFrequency != .disabled,
              settings.isScheduledRunDue,
              !isRunningScheduledCleanup,
              phase != .scanning,
              phase != .cleaning else {
            return
        }
        runSafeScheduledCleanup()
    }

    private func checkLowDiskSpaceNotificationIfNeeded() {
        guard settings.notificationsEnabled,
              settings.notifyLowDiskSpace,
              diskSnapshot.totalBytes > 0 else {
            return
        }
        let thresholdBytes = Int64(settings.lowDiskThresholdGB) * 1_000_000_000
        guard diskSnapshot.freeBytes > 0, diskSnapshot.freeBytes < thresholdBytes else { return }

        // Throttle to at most once every 24 hours
        if let last = settings.lastLowDiskNotificationDate,
           Date().timeIntervalSince(last) < 86_400 {
            return
        }
        settings.lastLowDiskNotificationDate = Date()
        notificationScheduler.sendLowDiskSpaceNotification(
            freeBytes: diskSnapshot.freeBytes,
            thresholdGB: settings.lowDiskThresholdGB
        )
    }

    private func runSafeScheduledCleanup() {
        isRunningScheduledCleanup = true
        settings.lastScheduledRunDate = Date()
        let excluded = settings.excludedPaths
        let minSize = settings.minimumItemSizeBytes

        Task {
            let found = await scanner.scanAll(
                excludedPaths: excluded,
                minimumItemSizeBytes: minSize
            ) { _ in }

            // Safety guarantee: scheduled cleanup ONLY moves safe caches and logs to Trash.
            // It never empties Trash, never deletes developer archives, and never deletes permanently.
            let safeTargets = found.filter { item in
                item.isSelected
                    && !item.requiresReview
                    && (item.category == .caches || item.category == .logsAndJunk)
            }

            if !safeTargets.isEmpty {
                let summary = await cleaner.clean(items: safeTargets, mode: .moveToTrash) { _ in }
                self.refreshSystemStatus()
                if summary.cleanedItemsCount > 0 {
                    self.settings.recordCleanup(
                        freedBytes: summary.freedBytes,
                        itemsCount: summary.cleanedItemsCount,
                        mode: .moveToTrash
                    )
                    if self.settings.notificationsEnabled && self.settings.notifyWhenCleanupCompletes {
                        self.notificationScheduler.sendCleanupCompletedNotification(
                            freedBytes: summary.freedBytes,
                            itemsCount: summary.cleanedItemsCount,
                            isScheduled: true
                        )
                    }
                }
            }
            self.isRunningScheduledCleanup = false
        }
    }

    private func bringWindowToFront() {
        NSApp.activate(ignoringOtherApps: true)
        if let window = NSApp.windows.first(where: { $0.canBecomeMain && $0.isVisible })
            ?? NSApp.windows.first(where: { $0.canBecomeMain }) {
            window.deminiaturize(nil)
            window.makeKeyAndOrderFront(nil)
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
