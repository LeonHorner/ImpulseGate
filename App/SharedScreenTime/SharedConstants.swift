import DeviceActivity
import Foundation
import ManagedSettings

public enum ImpulseGateSharedConstants {
    public static let appGroupIdentifier = "group.at.leonhorner.impulsegate"
    public static let checkInURLString = "impulsegate://checkin"
    public static let notificationCategoryIdentifier = "IMPULSEGATE_CHECKIN"
}

extension ManagedSettingsStore.Name {
    public static let limits = Self("impulsegate.limits")
    public static let bedtime = Self("impulsegate.bedtime")
    public static let focus = Self("impulsegate.focus")
    public static let protection = Self("impulsegate.protection")
}

extension DeviceActivityName {
    public static let dailyLimits = Self("impulsegate.dailyLimits")
    public static let bedtime = Self("impulsegate.bedtime")
    public static let activePass = Self("impulsegate.activePass")
    public static let focusSession = Self("impulsegate.focusSession")
}

extension DeviceActivityEvent.Name {
    public static let dailyLimitReached = Self("impulsegate.dailyLimitReached")
}
