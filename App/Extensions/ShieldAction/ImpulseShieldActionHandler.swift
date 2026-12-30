import Foundation
import ManagedSettings
import UserNotifications

final class ImpulseShieldActionHandler: ShieldActionDelegate {
    private let store = SharedStateStore()

    override func handle(
        action: ShieldAction,
        for application: ApplicationToken,
        completionHandler: @escaping (ShieldActionResponse) -> Void
    ) {
        handleAction(action, completionHandler: completionHandler)
    }

    override func handle(
        action: ShieldAction,
        for webDomain: WebDomainToken,
        completionHandler: @escaping (ShieldActionResponse) -> Void
    ) {
        handleAction(action, completionHandler: completionHandler)
    }

    override func handle(
        action: ShieldAction,
        for category: ActivityCategoryToken,
        completionHandler: @escaping (ShieldActionResponse) -> Void
    ) {
        handleAction(action, completionHandler: completionHandler)
    }

    private func handleAction(
        _ action: ShieldAction,
        completionHandler: @escaping (ShieldActionResponse) -> Void
    ) {
        switch action {
        case .primaryButtonPressed:
            var snapshot = store.load()
            snapshot.pendingCheckInRequestedAt = Date()
            store.save(snapshot)
            scheduleCheckInNotification(gatekeeperName: snapshot.config.gatekeeper.name)
            completionHandler(.defer)
        case .secondaryButtonPressed:
            completionHandler(.close)
        @unknown default:
            completionHandler(.close)
        }
    }

    private func scheduleCheckInNotification(gatekeeperName: String) {
        let content = UNMutableNotificationContent()
        content.title = "ImpulseGate"
        content.body = "Tap to check in with \(gatekeeperName) for a temporary pass."
        content.sound = .default
        content.userInfo = ["url": ImpulseGateSharedConstants.checkInURLString]
        content.categoryIdentifier = ImpulseGateSharedConstants.notificationCategoryIdentifier

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        let request = UNNotificationRequest(
            identifier: "impulsegate.checkin.\(UUID().uuidString)",
            content: content,
            trigger: trigger
        )
        UNUserNotificationCenter.current().add(request)
    }
}
