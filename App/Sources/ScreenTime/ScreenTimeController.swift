import DeviceActivity
import FamilyControls
import Foundation
import ImpulseGateCore
import UserNotifications

@MainActor
public protocol ScreenTimeControlling: Sendable {
    var isAuthorized: Bool { get }
    func requestAuthorization() async throws
    func requestNotificationPermission() async
    func syncSchedules(snapshot: SharedSnapshot, now: Date)
}

@MainActor
public final class ScreenTimeController: ScreenTimeControlling {
    private let activityCenter = DeviceActivityCenter()

    public init() {}

    public var isAuthorized: Bool {
        AuthorizationCenter.shared.authorizationStatus == .approved
    }

    public func requestAuthorization() async throws {
        try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
    }

    public func requestNotificationPermission() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(
            options: [.alert, .sound, .badge]
        )
    }

    public func syncSchedules(snapshot: SharedSnapshot, now: Date) {
        ShieldManager.reconcile(snapshot: snapshot, now: now)
        guard isAuthorized else { return }

        let selection = ShieldManager.decodeSelection(from: snapshot.selectionData)
        let hasSelectedItems =
            !selection.applicationTokens.isEmpty
            || !selection.categoryTokens.isEmpty
            || !selection.webDomainTokens.isEmpty

        if hasSelectedItems {
            let dailySchedule = DeviceActivitySchedule(
                intervalStart: DateComponents(hour: 0, minute: 0),
                intervalEnd: DateComponents(hour: 23, minute: 59),
                repeats: true
            )
            let thresholdEvent = DeviceActivityEvent(
                applications: selection.applicationTokens,
                categories: selection.categoryTokens,
                webDomains: selection.webDomainTokens,
                threshold: DateComponents(minute: snapshot.config.dailyLimitMinutes)
            )
            try? activityCenter.startMonitoring(
                .dailyLimits,
                during: dailySchedule,
                events: [.dailyLimitReached: thresholdEvent]
            )
        } else {
            activityCenter.stopMonitoring([.dailyLimits])
        }

        if snapshot.config.bedtime.isEnabled && hasSelectedItems {
            let bedtimeSchedule = DeviceActivitySchedule(
                intervalStart: DateComponents(
                    hour: snapshot.config.bedtime.start.hour,
                    minute: snapshot.config.bedtime.start.minute
                ),
                intervalEnd: DateComponents(
                    hour: snapshot.config.bedtime.end.hour,
                    minute: snapshot.config.bedtime.end.minute
                ),
                repeats: true
            )
            try? activityCenter.startMonitoring(.bedtime, during: bedtimeSchedule)
        } else {
            activityCenter.stopMonitoring([.bedtime])
        }

        if let pass = snapshot.activePass, pass.isActive(at: now) {
            scheduleOneShot(name: .activePass, start: now, end: pass.expiresAt)
        } else {
            activityCenter.stopMonitoring([.activePass])
        }

        if let focus = snapshot.focusSession,
            !focus.isPaused,
            FocusSessionEngine.isActive(focus, at: now)
        {
            scheduleOneShot(name: .focusSession, start: now, end: focus.endsAt)
        } else {
            activityCenter.stopMonitoring([.focusSession])
        }
    }

    private func scheduleOneShot(name: DeviceActivityName, start: Date, end: Date) {
        let calendar = Calendar.current
        let startComponents = calendar.dateComponents([.hour, .minute, .second], from: start)
        let endComponents = calendar.dateComponents([.hour, .minute, .second], from: end)
        let schedule = DeviceActivitySchedule(
            intervalStart: startComponents,
            intervalEnd: endComponents,
            repeats: false
        )
        try? activityCenter.startMonitoring(name, during: schedule)
    }
}
