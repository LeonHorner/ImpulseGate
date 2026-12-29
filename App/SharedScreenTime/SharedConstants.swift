import DeviceActivity
import Foundation
import ManagedSettings

public enum ImpulseGateSharedConstants {
    public static let appGroupIdentifier = "group.at.leonhorner.impulsegate"
    public static let checkInURLString = "impulsegate://checkin"
    public static let notificationCategoryIdentifier = "IMPULSEGATE_CHECKIN"
}

extension ManagedSettingsStore.Name {
    public static var limits: Self { Self("impulsegate.limits") }
    public static var bedtime: Self { Self("impulsegate.bedtime") }
    public static var focus: Self { Self("impulsegate.focus") }
    public static var protection: Self { Self("impulsegate.protection") }
}

extension DeviceActivityName {
    public static var dailyLimits: Self { Self("impulsegate.dailyLimits") }
    public static var bedtime: Self { Self("impulsegate.bedtime") }
    public static var activePass: Self { Self("impulsegate.activePass") }
    public static var focusSession: Self { Self("impulsegate.focusSession") }
}

extension DeviceActivityEvent.Name {
    public static var dailyLimitReached: Self { Self("impulsegate.dailyLimitReached") }
}
