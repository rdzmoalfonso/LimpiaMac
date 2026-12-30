import Foundation
import SwiftUI

enum SidebarSection: String, Identifiable, CaseIterable {
    case smartCare
    case caches
    case logsAndJunk
    case trash
    case developer
    case uninstaller
    case largeFiles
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
        case .largeFiles: return "Archivos Grandes"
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
        case .largeFiles: return "Grandes"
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
        case .largeFiles: return "externaldrive.badge.timemachine"
        case .settings: return "gearshape.fill"
        }
    }

    var category: CleaningCategory? {
        switch self {
        case .caches: return .caches
        case .logsAndJunk: return .logsAndJunk
        case .trash: return .trash
        case .developer: return .developer
        case .smartCare, .uninstaller, .largeFiles, .settings: return nil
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
