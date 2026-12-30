import Foundation
import SwiftUI

enum SidebarSection: String, Identifiable, CaseIterable {
    case smartCare
    case caches
    case logsAndJunk
    case trash
    case developer
    case uninstaller
    case orphanedLeftovers
    case largeFiles
    case spaceLens
    case performance
    case duplicates
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .smartCare: return "Cuidado Inteligente"
        case .caches: return "Cachés"
        case .logsAndJunk: return "Registros y Basura"
        case .trash: return "Papelera"
        case .developer: return "Desarrollador"
        case .uninstaller: return "Aplicaciones"
        case .orphanedLeftovers: return "Restos de Apps"
        case .largeFiles: return "Archivos Grandes"
        case .spaceLens: return "Space Lens"
        case .performance: return "Rendimiento"
        case .duplicates: return "Duplicados"
        case .settings: return "Ajustes"
        }
    }

    var shortTitle: String {
        switch self {
        case .smartCare: return "Smart Care"
        case .caches: return "Cachés"
        case .logsAndJunk: return "Registros"
        case .trash: return "Papelera"
        case .developer: return "Desarrollador"
        case .uninstaller: return "Apps"
        case .orphanedLeftovers: return "Restos"
        case .largeFiles: return "Grandes"
        case .spaceLens: return "Space Lens"
        case .performance: return "Rendimiento"
        case .duplicates: return "Duplicados"
        case .settings: return "Ajustes"
        }
    }

    var iconName: String {
        switch self {
        case .smartCare: return "sparkles"
        case .caches: return "shippingbox.fill"
        case .logsAndJunk: return "doc.text.magnifyingglass"
        case .trash: return "trash.fill"
        case .developer: return "hammer.fill"
        case .uninstaller: return "square.stack.3d.up.fill"
        case .orphanedLeftovers: return "trash.slash.fill"
        case .largeFiles: return "externaldrive.badge.timemachine"
        case .spaceLens: return "circle.grid.cross.fill"
        case .performance: return "speedometer"
        case .duplicates: return "doc.on.doc.fill"
        case .settings: return "gearshape.fill"
        }
    }

    var category: CleaningCategory? {
        switch self {
        case .caches: return .caches
        case .logsAndJunk: return .logsAndJunk
        case .trash: return .trash
        case .developer: return .developer
        case .smartCare, .uninstaller, .orphanedLeftovers, .largeFiles, .spaceLens, .performance, .duplicates, .settings: return nil
        }
    }
}

enum CleaningCategory: String, Identifiable, CaseIterable, Codable {
    case caches
    case logsAndJunk
    case trash
    case developer

    var id: String { rawValue }

    var title: String {
        switch self {
        case .caches: return "Cachés de Apps y Navegadores"
        case .logsAndJunk: return "Registros y Basura del Sistema"
        case .trash: return "Papelera"
        case .developer: return "Restos de Desarrollador"
        }
    }

    var subtitle: String {
        switch self {
        case .caches:
            return "Archivos temporales creados por apps y navegadores para cargar más rápido. Es seguro limpiarlos."
        case .logsAndJunk:
            return "Registros de actividad, informes de fallos y descargas incompletas que ya no necesitas."
        case .trash:
            return "Elementos ya enviados a la Papelera que siguen ocupando espacio en tu disco."
        case .developer:
            return "DerivedData, cachés de Homebrew, npm, pnpm, Yarn, pip, CocoaPods, Gradle, Cargo y Go."
        }
    }

    var iconName: String {
        switch self {
        case .caches: return "shippingbox.fill"
        case .logsAndJunk: return "doc.text.magnifyingglass"
        case .trash: return "trash.fill"
        case .developer: return "hammer.fill"
        }
    }

    var accentColors: [Color] {
        switch self {
        case .caches:
            return [Color(red: 0.94, green: 0.28, blue: 0.56), Color(red: 0.68, green: 0.24, blue: 0.96)]
        case .logsAndJunk:
            return [Color(red: 0.20, green: 0.65, blue: 0.98), Color(red: 0.30, green: 0.42, blue: 0.98)]
        case .trash:
            return [Color(red: 0.98, green: 0.52, blue: 0.22), Color(red: 0.95, green: 0.24, blue: 0.44)]
        case .developer:
            return [Color(red: 0.14, green: 0.80, blue: 0.68), Color(red: 0.16, green: 0.56, blue: 0.94)]
        }
    }
}

struct CleanableItem: Identifiable, Hashable {
    let id: String
    let name: String
    let path: URL
    let category: CleaningCategory
    let groupName: String
    let sizeBytes: Int64
    let fileCount: Int
    let modifiedDate: Date?
    let requiresReview: Bool
    let descriptionNote: String
    var isSelected: Bool

    init(
        name: String,
        path: URL,
        category: CleaningCategory,
        groupName: String,
        sizeBytes: Int64,
        fileCount: Int,
        modifiedDate: Date?,
        requiresReview: Bool = false,
        descriptionNote: String = "",
        isSelected: Bool = true
    ) {
        self.id = path.path
        self.name = name
        self.path = path
        self.category = category
        self.groupName = groupName
        self.sizeBytes = sizeBytes
        self.fileCount = fileCount
        self.modifiedDate = modifiedDate
        self.requiresReview = requiresReview
        self.descriptionNote = descriptionNote
        self.isSelected = isSelected
    }
}

// MARK: - v1.1 Uninstaller Models

struct AppLeftoverItem: Identifiable, Hashable {
    let id: String
    let url: URL
    let kind: String
    let sizeBytes: Int64
    var isSelected: Bool

    init(url: URL, kind: String, sizeBytes: Int64, isSelected: Bool = true) {
        self.id = url.path
        self.url = url
        self.kind = kind
        self.sizeBytes = sizeBytes
        self.isSelected = isSelected
    }
}

struct InstalledAppItem: Identifiable, Hashable {
    let id: String
    let name: String
    let bundleID: String
    let version: String
    let appURL: URL
    let appSizeBytes: Int64
    var leftovers: [AppLeftoverItem]
    var removeBundle: Bool = true

    var leftoversTotalBytes: Int64 {
        leftovers.reduce(0) { $0 + $1.sizeBytes }
    }

    var totalSizeBytes: Int64 {
        appSizeBytes + leftoversTotalBytes
    }

    var selectedBytes: Int64 {
        let base = removeBundle ? appSizeBytes : 0
        let rest = leftovers.filter(\.isSelected).reduce(Int64(0)) { $0 + $1.sizeBytes }
        return base + rest
    }
}

// MARK: - Orphaned App Leftovers Models

struct OrphanedLeftoverItem: Identifiable, Hashable {
    let id: String
    let url: URL
    let name: String
    let kind: String
    let sizeBytes: Int64
    let isHighConfidence: Bool
    var isSelected: Bool = false
}

struct OrphanedAppGroup: Identifiable, Hashable {
    let id: String
    let displayName: String
    let bundleKey: String
    var items: [OrphanedLeftoverItem]

    var totalSizeBytes: Int64 {
        items.reduce(0) { $0 + $1.sizeBytes }
    }

    var selectedBytes: Int64 {
        items.filter(\.isSelected).reduce(0) { $0 + $1.sizeBytes }
    }

    var allSelected: Bool {
        !items.isEmpty && items.allSatisfy(\.isSelected)
    }

    var isHighConfidence: Bool {
        items.contains(where: \.isHighConfidence)
    }
}

// MARK: - v1.1 Large Files Models

struct LargeFileItem: Identifiable, Hashable {
    let id: String
    let name: String
    let url: URL
    let folderLabel: String
    let sizeBytes: Int64
    let modifiedDate: Date?
    let fileExtension: String
    var isSelected: Bool = false

    var ageLabel: String? {
        guard let date = modifiedDate else { return nil }
        let days = Calendar.current.dateComponents([.day], from: date, to: Date()).day ?? 0
        if days >= 365 {
            let years = days / 365
            return years == 1 ? "> 1 año" : "> \(years) años"
        } else if days >= 180 {
            return "> 6 meses"
        } else if days >= 90 {
            return "> 3 meses"
        }
        return nil
    }
}

// MARK: - v1.2 Performance Models

struct LaunchAgentItem: Identifiable, Hashable {
    let id: String
    let label: String
    let programDescription: String
    let plistURL: URL
    let runAtLoad: Bool
    let keepAlive: Bool
    var isEnabled: Bool
}

struct ProcessUsageItem: Identifiable, Hashable {
    let id: Int32
    let pid: Int32
    let name: String
    let cpuPercent: Double
    let memoryBytes: Int64
    let memoryPercent: Double
    let command: String
}

enum MaintenanceTaskKind: String, CaseIterable, Identifiable {
    case flushDNS
    case rebuildLaunchServices
    case resetQuickLook

    var id: String { rawValue }

    var title: String {
        switch self {
        case .flushDNS:
            return "Vaciar caché DNS"
        case .rebuildLaunchServices:
            return "Reconstruir Launch Services"
        case .resetQuickLook:
            return "Reiniciar Quick Look"
        }
    }

    var subtitle: String {
        switch self {
        case .flushDNS:
            return "Limpia la resolución local de dominios para solucionar problemas de conexión o sitios desactualizados."
        case .rebuildLaunchServices:
            return "Refresca el registro de aplicaciones y asociaciones de archivo («Abrir con...» y duplicados en el menú)."
        case .resetQuickLook:
            return "Reinicia el servidor de vista previa rápida y reconstruye las miniaturas en Finder."
        }
    }

    var iconName: String {
        switch self {
        case .flushDNS: return "network"
        case .rebuildLaunchServices: return "arrow.triangle.2.circlepath"
        case .resetQuickLook: return "eye.fill"
        }
    }

    var requiresAdmin: Bool {
        switch self {
        case .flushDNS: return true
        case .rebuildLaunchServices, .resetQuickLook: return false
        }
    }
}

struct MaintenanceTaskResult: Identifiable, Hashable {
    let id: String
    let success: Bool
    let message: String
    let timestamp: Date
}

// MARK: - v1.2 Duplicates Models

struct DuplicateFileItem: Identifiable, Hashable {
    let id: String
    let url: URL
    let name: String
    let folderLabel: String
    let sizeBytes: Int64
    let modifiedDate: Date?
    var isSelected: Bool = false
}

struct DuplicateGroup: Identifiable, Hashable {
    let id: String
    let hash: String
    let fileSizeBytes: Int64
    var files: [DuplicateFileItem]

    var reclaimableBytes: Int64 {
        Int64(max(0, files.count - 1)) * fileSizeBytes
    }

    var selectedBytes: Int64 {
        files.filter(\.isSelected).reduce(0) { $0 + $1.sizeBytes }
    }

    var shortHash: String {
        String(hash.prefix(12))
    }
}

// MARK: - v1.3 Space Lens & Appearance Models

struct SpaceLensNode: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let url: URL
    let isDirectory: Bool
    let sizeBytes: Int64
    let fractionOfParent: Double
}

enum AppAppearance: String, CaseIterable, Identifiable, Codable {
    case system
    case dark
    case light

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "Automático"
        case .dark: return "Oscuro"
        case .light: return "Claro"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .dark: return .dark
        case .light: return .light
        }
    }
}

// MARK: - System Metrics for Menu Bar

struct SystemMetricsSnapshot: Equatable {
    var cpuUsagePercent: Double = 0
    var memoryUsedBytes: Int64 = 0
    var memoryTotalBytes: Int64 = 0
    var diskFreeBytes: Int64 = 0
    var diskTotalBytes: Int64 = 0

    var memoryUsedFraction: Double {
        guard memoryTotalBytes > 0 else { return 0 }
        return min(1.0, max(0.0, Double(memoryUsedBytes) / Double(memoryTotalBytes)))
    }

    var diskUsedFraction: Double {
        guard diskTotalBytes > 0 else { return 0 }
        return min(1.0, max(0.0, Double(diskTotalBytes - diskFreeBytes) / Double(diskTotalBytes)))
    }
}

// MARK: - Settings & Summary Models

enum DeleteMode: String, CaseIterable, Identifiable, Codable {
    case moveToTrash
    case deletePermanently

    var id: String { rawValue }

    var title: String {
        switch self {
        case .moveToTrash: return "Mover a la Papelera (Recomendado)"
        case .deletePermanently: return "Eliminar permanentemente"
        }
    }

    var description: String {
        switch self {
        case .moveToTrash:
            return "Los archivos de cachés, registros y desarrollador se mueven a la Papelera para que puedas recuperarlos si lo necesitas. Los elementos ya dentro de la Papelera se borran definitivamente."
        case .deletePermanently:
            return "Libera espacio de disco al instante borrando los archivos sin pasar por la Papelera. Esta acción no se puede deshacer."
        }
    }
}

struct CleanupSummary: Identifiable {
    let id = UUID()
    let date: Date
    let freedBytes: Int64
    let cleanedItemsCount: Int
    let failedItems: [String]
    let freeSpaceAfterBytes: Int64
    let movedToTrashCount: Int
    let permanentlyDeletedCount: Int
}

struct CleanupHistoryEntry: Identifiable, Codable {
    let id: UUID
    let date: Date
    let freedBytes: Int64
    let itemsCount: Int
    let mode: DeleteMode

    init(id: UUID = UUID(), date: Date = Date(), freedBytes: Int64, itemsCount: Int, mode: DeleteMode) {
        self.id = id
        self.date = date
        self.freedBytes = freedBytes
        self.itemsCount = itemsCount
        self.mode = mode
    }
}

struct DiskUsageSnapshot {
    let totalBytes: Int64
    let freeBytes: Int64

    var usedBytes: Int64 {
        max(0, totalBytes - freeBytes)
    }

    var usedFraction: Double {
        guard totalBytes > 0 else { return 0 }
        return min(1.0, max(0.0, Double(usedBytes) / Double(totalBytes)))
    }
}

enum AppPhase: Equatable {
    case idle
    case scanning
    case results
    case cleaning
    case completed
}

enum ByteFormat {
    static func string(from bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        formatter.allowsNonnumericFormatting = false
        return formatter.string(fromByteCount: max(0, bytes))
    }
}

// MARK: - v1.4 Scheduling & Notifications Models

enum CleanupScheduleFrequency: String, Identifiable, CaseIterable, Codable {
    case disabled
    case daily
    case weekly
    case monthly

    var id: String { rawValue }

    var title: String {
        switch self {
        case .disabled: return "Desactivada"
        case .daily: return "Diaria"
        case .weekly: return "Semanal"
        case .monthly: return "Mensual"
        }
    }

    var reminderLabel: String {
        switch self {
        case .disabled: return "Recordatorio de limpieza"
        case .daily: return "Recordatorio de limpieza diaria"
        case .weekly: return "Recordatorio de limpieza semanal"
        case .monthly: return "Recordatorio de limpieza mensual"
        }
    }

    var intervalDays: Int {
        switch self {
        case .disabled: return 0
        case .daily: return 1
        case .weekly: return 7
        case .monthly: return 30
        }
    }
}

enum ScheduleWeekday: Int, Identifiable, CaseIterable, Codable {
    case monday = 2
    case tuesday = 3
    case wednesday = 4
    case thursday = 5
    case friday = 6
    case saturday = 7
    case sunday = 1

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .monday: return "Lunes"
        case .tuesday: return "Martes"
        case .wednesday: return "Miércoles"
        case .thursday: return "Jueves"
        case .friday: return "Viernes"
        case .saturday: return "Sábado"
        case .sunday: return "Domingo"
        }
    }

    var shortTitle: String {
        switch self {
        case .monday: return "Lun"
        case .tuesday: return "Mar"
        case .wednesday: return "Mié"
        case .thursday: return "Jue"
        case .friday: return "Vie"
        case .saturday: return "Sáb"
        case .sunday: return "Dom"
        }
    }
}

