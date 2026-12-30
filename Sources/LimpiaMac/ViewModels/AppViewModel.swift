import Foundation
import SwiftUI
import AppKit

@MainActor
final class AppViewModel: ObservableObject {
    @Published var selectedSection: SidebarSection = .smartCare
    @Published var phase: AppPhase = .idle
    @Published var items: [CleanableItem] = []

    @Published var diskSnapshot: DiskUsageSnapshot = DiskInfoService.currentSnapshot()
    @Published var hasFullDiskAccess: Bool = DiskInfoService.hasFullDiskAccess()

    @Published var scanStatusMessage: String = "Listo para analizar tu Mac"
    @Published var scanProgress: Double = 0
    @Published var completedCategories: Set<CleaningCategory> = []

    @Published var cleanStatusMessage: String = ""
    @Published var cleanProgress: Double = 0
    @Published var lastSummary: CleanupSummary?

    @Published var showConfirmPermanentDelete: Bool = false

    let settings: SettingsStore
    private let scanner = ScannerService()
    private let cleaner = CleanerService()

    init(settings: SettingsStore) {
        self.settings = settings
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

    // MARK: - Actions

    func refreshSystemStatus() {
        diskSnapshot = DiskInfoService.currentSnapshot()
        hasFullDiskAccess = DiskInfoService.hasFullDiskAccess()
    }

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

            // Brief pause so user sees 100% smoothly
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
            self.diskSnapshot = DiskInfoService.currentSnapshot()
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
