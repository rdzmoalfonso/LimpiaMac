import Foundation

@MainActor
final class SettingsStore: ObservableObject {
    private let defaults = UserDefaults.standard

    private enum Keys {
        static let deleteMode = "limpiamac.deleteMode"
        static let excludedPaths = "limpiamac.excludedPaths"
        static let history = "limpiamac.cleanupHistory"
        static let minimumItemSizeBytes = "limpiamac.minimumItemSizeBytes"
        static let showMenuBarIcon = "limpiamac.showMenuBarIcon"
        static let autoCheckUpdates = "limpiamac.autoCheckUpdates"
        static let githubUpdateToken = "limpiamac.githubUpdateToken"
    }

    @Published var deleteMode: DeleteMode {
        didSet {
            defaults.set(deleteMode.rawValue, forKey: Keys.deleteMode)
        }
    }

    @Published var excludedPaths: [String] {
        didSet {
            defaults.set(excludedPaths, forKey: Keys.excludedPaths)
        }
    }

    @Published var history: [CleanupHistoryEntry] {
        didSet {
            saveHistory()
        }
    }

    @Published var minimumItemSizeBytes: Int64 {
        didSet {
            defaults.set(minimumItemSizeBytes, forKey: Keys.minimumItemSizeBytes)
        }
    }

    @Published var showMenuBarIcon: Bool {
        didSet {
            defaults.set(showMenuBarIcon, forKey: Keys.showMenuBarIcon)
        }
    }

    @Published var autoCheckUpdates: Bool {
        didSet {
            defaults.set(autoCheckUpdates, forKey: Keys.autoCheckUpdates)
        }
    }

    @Published var githubUpdateToken: String {
        didSet {
            defaults.set(githubUpdateToken, forKey: Keys.githubUpdateToken)
        }
    }

    init() {
        if let raw = defaults.string(forKey: Keys.deleteMode),
           let parsed = DeleteMode(rawValue: raw) {
            self.deleteMode = parsed
        } else {
            self.deleteMode = .moveToTrash
        }

        self.excludedPaths = defaults.stringArray(forKey: Keys.excludedPaths) ?? []

        let storedMin = defaults.object(forKey: Keys.minimumItemSizeBytes) as? Int64
        self.minimumItemSizeBytes = storedMin ?? (1024 * 64) // 64 KB default threshold to avoid noise

        if defaults.object(forKey: Keys.showMenuBarIcon) == nil {
            self.showMenuBarIcon = true
        } else {
            self.showMenuBarIcon = defaults.bool(forKey: Keys.showMenuBarIcon)
        }

        if defaults.object(forKey: Keys.autoCheckUpdates) == nil {
            self.autoCheckUpdates = true
        } else {
            self.autoCheckUpdates = defaults.bool(forKey: Keys.autoCheckUpdates)
        }

        self.githubUpdateToken = defaults.string(forKey: Keys.githubUpdateToken) ?? ""

        if let data = defaults.data(forKey: Keys.history),
           let decoded = try? JSONDecoder().decode([CleanupHistoryEntry].self, from: data) {
            self.history = decoded
        } else {
            self.history = []
        }
    }

    var totalEverFreedBytes: Int64 {
        history.reduce(0) { $0 + $1.freedBytes }
    }

    func addExclusion(_ path: String) {
        let normalized = (path as NSString).expandingTildeInPath
        guard !normalized.isEmpty, !excludedPaths.contains(normalized) else { return }
        excludedPaths.append(normalized)
        excludedPaths.sort()
    }

    func removeExclusion(_ path: String) {
        excludedPaths.removeAll { $0 == path }
    }

    func isExcluded(_ url: URL) -> Bool {
        let target = url.standardizedFileURL.path
        return excludedPaths.contains { excluded in
            let normalized = URL(fileURLWithPath: excluded).standardizedFileURL.path
            return target == normalized || target.hasPrefix(normalized + "/")
        }
    }

    func recordCleanup(freedBytes: Int64, itemsCount: Int, mode: DeleteMode) {
        guard freedBytes > 0 || itemsCount > 0 else { return }
        let entry = CleanupHistoryEntry(freedBytes: freedBytes, itemsCount: itemsCount, mode: mode)
        history.insert(entry, at: 0)
        if history.count > 50 {
            history = Array(history.prefix(50))
        }
    }

    func clearHistory() {
        history.removeAll()
    }

    private func saveHistory() {
        if let encoded = try? JSONEncoder().encode(history) {
            defaults.set(encoded, forKey: Keys.history)
        }
    }
}
