import Foundation
#if canImport(UserNotifications)
import UserNotifications
#endif

public protocol NotificationClientProtocol: Sendable {
    func requestAuthorization() async -> Bool
    func authorizationStatusDescription() async -> String
    func send(alert: MinerAlert) async
}

public final class NotificationService: NotificationClientProtocol, Sendable {
    public init() {}

    public func requestAuthorization() async -> Bool {
        #if canImport(UserNotifications)
        do {
            return try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .badge, .sound])
        } catch {
            return false
        }
        #else
        return false
        #endif
    }

    public func authorizationStatusDescription() async -> String {
        #if canImport(UserNotifications)
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return "Allowed"
        case .denied:
            return "Denied (Enable in iOS Settings)"
        case .notDetermined:
            return "Not Requested"
        @unknown default:
            return "Unknown"
        }
        #else
        return "Unavailable"
        #endif
    }

    public func send(alert: MinerAlert) async {
        #if canImport(UserNotifications)
        let content = UNMutableNotificationContent()
        content.title = alert.title
        content.body = alert.body
        content.sound = .default

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        let request = UNNotificationRequest(
            identifier: "\(alert.identifier).\(Int(Date().timeIntervalSince1970))",
            content: content,
            trigger: trigger
        )
        try? await UNUserNotificationCenter.current().add(request)
        #endif
    }
}
