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
        // v1.4: Scheduling & Notifications
        static let scheduleFrequency = "limpiamac.scheduleFrequency"
        static let scheduleWeekday = "limpiamac.scheduleWeekday"
        static let scheduleHour = "limpiamac.scheduleHour"
        static let scheduleMinute = "limpiamac.scheduleMinute"
        static let scheduleAutoClean = "limpiamac.scheduleAutoClean"
        static let notificationsEnabled = "limpiamac.notificationsEnabled"
        static let notifyWhenCleanupCompletes = "limpiamac.notifyWhenCleanupCompletes"
        static let notifyLowDiskSpace = "limpiamac.notifyLowDiskSpace"
        static let lowDiskThresholdGB = "limpiamac.lowDiskThresholdGB"
        static let lastScheduledRunDate = "limpiamac.lastScheduledRunDate"
        static let lastLowDiskNotificationDate = "limpiamac.lastLowDiskNotificationDate"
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
            if weeklyReminderEnabled && scheduleFrequency == .disabled {
                scheduleFrequency = .weekly
            } else if !weeklyReminderEnabled && scheduleFrequency != .disabled {
                scheduleFrequency = .disabled
            }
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

    // v1.4: Scheduling & Notifications
    @Published var scheduleFrequency: CleanupScheduleFrequency {
        didSet {
            defaults.set(scheduleFrequency.rawValue, forKey: Keys.scheduleFrequency)
            let shouldEnableReminder = scheduleFrequency != .disabled
            if weeklyReminderEnabled != shouldEnableReminder {
                weeklyReminderEnabled = shouldEnableReminder
            }
        }
    }

    @Published var scheduleWeekday: ScheduleWeekday {
        didSet {
            defaults.set(scheduleWeekday.rawValue, forKey: Keys.scheduleWeekday)
        }
    }

    @Published var scheduleHour: Int {
        didSet {
            let clamped = min(23, max(0, scheduleHour))
            if clamped != scheduleHour {
                scheduleHour = clamped
                return
            }
            defaults.set(scheduleHour, forKey: Keys.scheduleHour)
        }
    }

    @Published var scheduleMinute: Int {
        didSet {
            let clamped = min(59, max(0, scheduleMinute))
            if clamped != scheduleMinute {
                scheduleMinute = clamped
                return
            }
            defaults.set(scheduleMinute, forKey: Keys.scheduleMinute)
        }
    }

    @Published var scheduleAutoClean: Bool {
        didSet {
            defaults.set(scheduleAutoClean, forKey: Keys.scheduleAutoClean)
        }
    }

    @Published var notificationsEnabled: Bool {
        didSet {
            defaults.set(notificationsEnabled, forKey: Keys.notificationsEnabled)
        }
    }

    @Published var notifyWhenCleanupCompletes: Bool {
        didSet {
            defaults.set(notifyWhenCleanupCompletes, forKey: Keys.notifyWhenCleanupCompletes)
        }
    }

    @Published var notifyLowDiskSpace: Bool {
        didSet {
            defaults.set(notifyLowDiskSpace, forKey: Keys.notifyLowDiskSpace)
        }
    }

    @Published var lowDiskThresholdGB: Int {
        didSet {
            defaults.set(lowDiskThresholdGB, forKey: Keys.lowDiskThresholdGB)
        }
    }

    @Published var lastScheduledRunDate: Date? {
        didSet {
            if let date = lastScheduledRunDate {
                defaults.set(date, forKey: Keys.lastScheduledRunDate)
            } else {
                defaults.removeObject(forKey: Keys.lastScheduledRunDate)
            }
        }
    }

    var lastLowDiskNotificationDate: Date? {
        get {
            defaults.object(forKey: Keys.lastLowDiskNotificationDate) as? Date
        }
        set {
            if let date = newValue {
                defaults.set(date, forKey: Keys.lastLowDiskNotificationDate)
            } else {
                defaults.removeObject(forKey: Keys.lastLowDiskNotificationDate)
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
        let legacyWeeklyEnabled = defaults.bool(forKey: Keys.weeklyReminderEnabled)
        self.weeklyReminderEnabled = legacyWeeklyEnabled

        if let rawAppearance = defaults.string(forKey: Keys.appearance),
           let parsedAppearance = AppAppearance(rawValue: rawAppearance) {
            self.appearance = parsedAppearance
        } else {
            self.appearance = .system
        }

        self.reminderDismissedDate = defaults.object(forKey: Keys.reminderDismissedDate) as? Date

        // v1.4: Scheduling & Notifications (with seamless migration from v1.3 weekly reminder)
        if let rawFreq = defaults.string(forKey: Keys.scheduleFrequency),
           let parsedFreq = CleanupScheduleFrequency(rawValue: rawFreq) {
            self.scheduleFrequency = parsedFreq
        } else {
            self.scheduleFrequency = legacyWeeklyEnabled ? .weekly : .disabled
        }

        if let rawWeekday = defaults.object(forKey: Keys.scheduleWeekday) as? Int,
           let parsedWeekday = ScheduleWeekday(rawValue: rawWeekday) {
            self.scheduleWeekday = parsedWeekday
        } else {
            self.scheduleWeekday = .monday
        }

        if let storedHour = defaults.object(forKey: Keys.scheduleHour) as? Int {
            self.scheduleHour = min(23, max(0, storedHour))
        } else {
            self.scheduleHour = 10
        }

        if let storedMinute = defaults.object(forKey: Keys.scheduleMinute) as? Int {
            self.scheduleMinute = min(59, max(0, storedMinute))
        } else {
            self.scheduleMinute = 0
        }

        self.scheduleAutoClean = defaults.bool(forKey: Keys.scheduleAutoClean)
        self.notificationsEnabled = defaults.bool(forKey: Keys.notificationsEnabled)

        if defaults.object(forKey: Keys.notifyWhenCleanupCompletes) == nil {
            self.notifyWhenCleanupCompletes = true
        } else {
            self.notifyWhenCleanupCompletes = defaults.bool(forKey: Keys.notifyWhenCleanupCompletes)
        }

        self.notifyLowDiskSpace = defaults.bool(forKey: Keys.notifyLowDiskSpace)

        let storedThreshold = defaults.integer(forKey: Keys.lowDiskThresholdGB)
        self.lowDiskThresholdGB = [10, 20, 50].contains(storedThreshold) ? storedThreshold : 20

        self.lastScheduledRunDate = defaults.object(forKey: Keys.lastScheduledRunDate) as? Date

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

    var activeScheduleIntervalDays: Int {
        if scheduleFrequency != .disabled {
            return scheduleFrequency.intervalDays
        }
        return weeklyReminderEnabled ? 7 : 0
    }

    var shouldShowWeeklyReminder: Bool {
        let interval = activeScheduleIntervalDays
        guard interval > 0 else { return false }
        if let dismissed = reminderDismissedDate,
           let daysDismissed = Calendar.current.dateComponents([.day], from: dismissed, to: Date()).day,
           daysDismissed < min(2, interval) {
            return false
        }
        guard let days = daysSinceLastCleanup else { return true }
        return days >= interval
    }

    var nextScheduledRunDate: Date? {
        guard scheduleFrequency != .disabled else { return nil }
        let calendar = Calendar.current
        let now = Date()
        var components = DateComponents()
        components.hour = scheduleHour
        components.minute = scheduleMinute
        components.second = 0

        switch scheduleFrequency {
        case .disabled:
            return nil
        case .daily:
            return calendar.nextDate(after: now, matching: components, matchingPolicy: .nextTimePreservingSmallerComponents)
        case .weekly:
            components.weekday = scheduleWeekday.rawValue
            return calendar.nextDate(after: now, matching: components, matchingPolicy: .nextTimePreservingSmallerComponents)
        case .monthly:
            components.day = 1
            return calendar.nextDate(after: now, matching: components, matchingPolicy: .nextTimePreservingSmallerComponents)
        }
    }

    var isScheduledRunDue: Bool {
        guard scheduleFrequency != .disabled else { return false }
        let calendar = Calendar.current
        let now = Date()
        let intervalDays = scheduleFrequency.intervalDays

        // If we already ran on the current period, wait until next cycle
        if let lastRun = lastScheduledRunDate {
            if scheduleFrequency == .daily && calendar.isDate(lastRun, inSameDayAs: now) {
                return false
            }
            if let elapsedDays = calendar.dateComponents([.day], from: lastRun, to: now).day,
               elapsedDays < intervalDays {
                return false
            }
        }

        // Respect the user's configured time of day
        let currentHour = calendar.component(.hour, from: now)
        let currentMinute = calendar.component(.minute, from: now)
        let pastConfiguredTime = (currentHour > scheduleHour) || (currentHour == scheduleHour && currentMinute >= scheduleMinute)

        switch scheduleFrequency {
        case .disabled:
            return false
        case .daily:
            return pastConfiguredTime
        case .weekly:
            let todayWeekday = calendar.component(.weekday, from: now)
            if todayWeekday == scheduleWeekday.rawValue && pastConfiguredTime {
                return true
            }
            // Catch up if the Mac was asleep past the scheduled window
            if let lastRun = lastScheduledRunDate,
               let daysSince = calendar.dateComponents([.day], from: lastRun, to: now).day,
               daysSince >= 7 {
                return true
            }
            return false
        case .monthly:
            let dayOfMonth = calendar.component(.day, from: now)
            if dayOfMonth == 1 && pastConfiguredTime {
                return true
            }
            if let lastRun = lastScheduledRunDate,
               let daysSince = calendar.dateComponents([.day], from: lastRun, to: now).day,
               daysSince >= 30 {
                return true
            }
            return false
        }
    }

    var formattedNextScheduledRun: String? {
        guard let next = nextScheduledRunDate else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "es_MX")
        formatter.dateFormat = "EEEE, d MMM · HH:mm"
        return formatter.string(from: next).capitalized
    }

    var formattedScheduleTime: String {
        String(format: "%02d:%02d", scheduleHour, scheduleMinute)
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
