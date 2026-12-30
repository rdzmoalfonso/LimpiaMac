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
        static let weeklyReminderEnabled = "limpiamac.weeklyReminderEnabled"
        static let appearance = "limpiamac.appearance"
        static let reminderDismissedDate = "limpiamac.reminderDismissedDate"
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

    @Published var weeklyReminderEnabled: Bool {
        didSet {
            defaults.set(weeklyReminderEnabled, forKey: Keys.weeklyReminderEnabled)
        }
    }

    @Published var appearance: AppAppearance {
        didSet {
            defaults.set(appearance.rawValue, forKey: Keys.appearance)
        }
    }

    @Published var reminderDismissedDate: Date? {
        didSet {
            if let date = reminderDismissedDate {
                defaults.set(date, forKey: Keys.reminderDismissedDate)
            } else {
                defaults.removeObject(forKey: Keys.reminderDismissedDate)
            }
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
        self.weeklyReminderEnabled = defaults.bool(forKey: Keys.weeklyReminderEnabled)

        if let rawAppearance = defaults.string(forKey: Keys.appearance),
           let parsedAppearance = AppAppearance(rawValue: rawAppearance) {
            self.appearance = parsedAppearance
        } else {
            self.appearance = .system
        }

        self.reminderDismissedDate = defaults.object(forKey: Keys.reminderDismissedDate) as? Date

        if let data = defaults.data(forKey: Keys.history),
           let decoded = try? JSONDecoder().decode([CleanupHistoryEntry].self, from: data) {
            self.history = decoded
        } else {
            self.history = []
        }
    }

    var daysSinceLastCleanup: Int? {
        guard let last = history.first?.date else { return nil }
        return Calendar.current.dateComponents([.day], from: last, to: Date()).day
    }

    var shouldShowWeeklyReminder: Bool {
        guard weeklyReminderEnabled else { return false }
        if let dismissed = reminderDismissedDate,
           let daysDismissed = Calendar.current.dateComponents([.day], from: dismissed, to: Date()).day,
           daysDismissed < 2 {
            return false
        }
        guard let days = daysSinceLastCleanup else { return true }
        return days >= 7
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
