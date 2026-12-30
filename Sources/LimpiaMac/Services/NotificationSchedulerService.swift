import Foundation
import AppKit
import UserNotifications

enum NotificationActionID {
    static let categoryReminder = "LIMPIAMAC_SCHEDULED_REMINDER"
    static let scanNow = "LIMPIAMAC_ACTION_SCAN_NOW"
    static let dismiss = "LIMPIAMAC_ACTION_DISMISS"
    static let scheduledRequestID = "limpiamac.scheduled.cleanup"
    static let lowDiskRequestID = "limpiamac.low.disk"
}

final class NotificationSchedulerService: NSObject, UNUserNotificationCenterDelegate {
    var onRequestScan: (() -> Void)?
    var onRequestOpenApp: (() -> Void)?

    private var isBundledApp: Bool {
        Bundle.main.bundleURL.pathExtension == "app" && Bundle.main.bundleIdentifier != nil
    }

    private var center: UNUserNotificationCenter? {
        guard isBundledApp else { return nil }
        return UNUserNotificationCenter.current()
    }

    func configure() {
        guard let center = center else { return }
        center.delegate = self

        let scanAction = UNNotificationAction(
            identifier: NotificationActionID.scanNow,
            title: "Analizar ahora",
            options: [.foreground]
        )
        let dismissAction = UNNotificationAction(
            identifier: NotificationActionID.dismiss,
            title: "Ahora no",
            options: []
        )
        let reminderCategory = UNNotificationCategory(
            identifier: NotificationActionID.categoryReminder,
            actions: [scanAction, dismissAction],
            intentIdentifiers: [],
            options: []
        )
        center.setNotificationCategories([reminderCategory])
    }

    func refreshAuthorizationStatus() async -> UNAuthorizationStatus {
        guard let center = center else { return .denied }
        let settings = await center.notificationSettings()
        return settings.authorizationStatus
    }

    func requestAuthorization() async -> Bool {
        guard let center = center else { return false }
        do {
            return try await center.requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    func syncScheduledReminder(
        frequency: CleanupScheduleFrequency,
        weekday: ScheduleWeekday,
        hour: Int,
        minute: Int,
        notificationsEnabled: Bool
    ) {
        guard let center = center else { return }
        center.removePendingNotificationRequests(withIdentifiers: [NotificationActionID.scheduledRequestID])

        guard notificationsEnabled, frequency != .disabled else { return }

        let content = UNMutableNotificationContent()
        content.title = frequency.reminderLabel
        content.body = "Es momento de revisar cachés, registros y archivos temporales para mantener tu Mac ágil."
        content.sound = .default
        content.categoryIdentifier = NotificationActionID.categoryReminder

        var components = DateComponents()
        components.hour = min(23, max(0, hour))
        components.minute = min(59, max(0, minute))

        switch frequency {
        case .disabled:
            return
        case .daily:
            break
        case .weekly:
            components.weekday = weekday.rawValue
        case .monthly:
            components.day = 1
        }

        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        let request = UNNotificationRequest(
            identifier: NotificationActionID.scheduledRequestID,
            content: content,
            trigger: trigger
        )
        center.add(request)
    }

    func sendCleanupCompletedNotification(freedBytes: Int64, itemsCount: Int, isScheduled: Bool) {
        guard let center = center else { return }
        let content = UNMutableNotificationContent()
        content.title = isScheduled ? "Limpieza programada completada" : "Limpieza completada"
        let itemLabel = itemsCount == 1 ? "1 elemento" : "\(itemsCount) elementos"
        content.body = "Se movieron \(itemLabel) a la Papelera (\(ByteFormat.string(from: freedBytes)))."
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "limpiamac.cleanup.\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        center.add(request)
    }

    func sendLowDiskSpaceNotification(freeBytes: Int64, thresholdGB: Int) {
        guard let center = center else { return }
        let content = UNMutableNotificationContent()
        content.title = "Poco espacio libre en tu Mac"
        content.body = "Te quedan \(ByteFormat.string(from: freeBytes)) libres (umbral: \(thresholdGB) GB). Toca para iniciar un análisis rápido."
        content.sound = .default
        content.categoryIdentifier = NotificationActionID.categoryReminder

        let request = UNNotificationRequest(
            identifier: NotificationActionID.lowDiskRequestID,
            content: content,
            trigger: nil
        )
        center.add(request)
    }

    func sendTestNotification() {
        guard let center = center else { return }
        let content = UNMutableNotificationContent()
        content.title = "LimpiaMac · Notificaciones activas"
        content.body = "Las alertas de limpieza programada y espacio libre están funcionando correctamente."
        content.sound = .default
        content.categoryIdentifier = NotificationActionID.categoryReminder

        let request = UNNotificationRequest(
            identifier: "limpiamac.test.\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        center.add(request)
    }

    static func openNotificationSystemSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - UNUserNotificationCenterDelegate

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        switch response.actionIdentifier {
        case NotificationActionID.scanNow:
            DispatchQueue.main.async { [weak self] in
                self?.onRequestScan?()
            }
        case UNNotificationDefaultActionIdentifier:
            DispatchQueue.main.async { [weak self] in
                self?.onRequestOpenApp?()
            }
        default:
            break
        }
        completionHandler()
    }
}
