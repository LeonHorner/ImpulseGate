import Foundation

public enum StrictnessLevel: Int, Codable, Sendable, CaseIterable, Comparable, Identifiable {
    case relaxed = 1
    case mindful = 2
    case balanced = 3
    case firm = 4
    case fortress = 5

    public var id: Int { rawValue }

    public static func < (lhs: StrictnessLevel, rhs: StrictnessLevel) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

public enum GatekeeperPersonality: String, Codable, Sendable, CaseIterable, Identifiable {
    case gentle
    case direct
    case humorous

    public var id: String { rawValue }
}

public struct GatekeeperProfile: Codable, Sendable, Equatable {
    public var name: String
    public var personality: GatekeeperPersonality
    public var strictness: StrictnessLevel
    public var personalGoal: String
    public var suggestedAlternatives: [String]

    public init(
        name: String = "Atlas",
        personality: GatekeeperPersonality = .direct,
        strictness: StrictnessLevel = .balanced,
        personalGoal: String = "",
        suggestedAlternatives: [String] = []
    ) {
        self.name = name
        self.personality = personality
        self.strictness = strictness
        self.personalGoal = personalGoal
        self.suggestedAlternatives = suggestedAlternatives
    }
}

public struct TimeOfDay: Codable, Sendable, Equatable {
    public var hour: Int
    public var minute: Int

    public init(hour: Int, minute: Int) {
        self.hour = min(max(hour, 0), 23)
        self.minute = min(max(minute, 0), 59)
    }

    public var minutesSinceMidnight: Int {
        hour * 60 + minute
    }
}

public struct BedtimeRule: Codable, Sendable, Equatable {
    public var isEnabled: Bool
    public var start: TimeOfDay
    public var end: TimeOfDay

    public init(
        isEnabled: Bool = true,
        start: TimeOfDay = TimeOfDay(hour: 22, minute: 30),
        end: TimeOfDay = TimeOfDay(hour: 7, minute: 0)
    ) {
        self.isEnabled = isEnabled
        self.start = start
        self.end = end
    }

    public var durationMinutes: Int {
        let startMinutes = start.minutesSinceMidnight
        let endMinutes = end.minutesSinceMidnight
        if startMinutes == endMinutes {
            return 0
        }
        if startMinutes < endMinutes {
            return endMinutes - startMinutes
        }
        return (24 * 60 - startMinutes) + endMinutes
    }

    public func contains(_ date: Date, calendar: Calendar = .current) -> Bool {
        guard isEnabled else { return false }
        let components = calendar.dateComponents([.hour, .minute], from: date)
        let current = (components.hour ?? 0) * 60 + (components.minute ?? 0)
        let startMinutes = start.minutesSinceMidnight
        let endMinutes = end.minutesSinceMidnight
        if startMinutes == endMinutes {
            return false
        }
        if startMinutes < endMinutes {
            return current >= startMinutes && current < endMinutes
        }
        return current >= startMinutes || current < endMinutes
    }
}

public struct ProtectionSettings: Codable, Sendable, Equatable {
    public var denyAppRemoval: Bool
    public var requireAutomaticDateAndTime: Bool

    public init(
        denyAppRemoval: Bool = true,
        requireAutomaticDateAndTime: Bool = true
    ) {
        self.denyAppRemoval = denyAppRemoval
        self.requireAutomaticDateAndTime = requireAutomaticDateAndTime
    }
}

public struct AppRuleConfig: Codable, Sendable, Equatable {
    public var dailyLimitMinutes: Int
    public var bedtime: BedtimeRule
    public var gatekeeper: GatekeeperProfile
    public var protection: ProtectionSettings

    public init(
        dailyLimitMinutes: Int = 30,
        bedtime: BedtimeRule = BedtimeRule(),
        gatekeeper: GatekeeperProfile = GatekeeperProfile(),
        protection: ProtectionSettings = ProtectionSettings()
    ) {
        self.dailyLimitMinutes = min(max(dailyLimitMinutes, 1), 720)
        self.bedtime = bedtime
        self.gatekeeper = gatekeeper
        self.protection = protection
    }
}

public struct PendingRuleChange: Codable, Sendable, Equatable {
    public var proposed: AppRuleConfig
    public var requestedAt: Date
    public var effectiveAt: Date

    public init(proposed: AppRuleConfig, requestedAt: Date, effectiveAt: Date) {
        self.proposed = proposed
        self.requestedAt = requestedAt
        self.effectiveAt = effectiveAt
    }
}

public struct ActivePass: Codable, Sendable, Equatable {
    public var grantedAt: Date
    public var expiresAt: Date
    public var reason: String
    public var isEmergency: Bool

    public init(
        grantedAt: Date,
        expiresAt: Date,
        reason: String,
        isEmergency: Bool
    ) {
        self.grantedAt = grantedAt
        self.expiresAt = expiresAt
        self.reason = reason
        self.isEmergency = isEmergency
    }

    public func isActive(at date: Date) -> Bool {
        date < expiresAt
    }
}

public struct ActiveHold: Codable, Sendable, Equatable {
    public var startedAt: Date
    public var expiresAt: Date
    public var reason: String

    public init(startedAt: Date, expiresAt: Date, reason: String) {
        self.startedAt = startedAt
        self.expiresAt = expiresAt
        self.reason = reason
    }

    public func isActive(at date: Date) -> Bool {
        date < expiresAt
    }

    public func remainingMinutes(at date: Date) -> Int {
        let remaining = expiresAt.timeIntervalSince(date)
        guard remaining > 0 else { return 0 }
        return Int(ceil(remaining / 60.0))
    }
}

public enum FocusMode: String, Codable, Sendable, CaseIterable, Identifiable {
    case sprint15
    case pomodoro25
    case deepWork50
    case custom

    public var id: String { rawValue }

    public var defaultDurationMinutes: Int {
        switch self {
        case .sprint15: 15
        case .pomodoro25: 25
        case .deepWork50: 50
        case .custom: 30
        }
    }
}

public struct FocusSessionState: Codable, Sendable, Equatable {
    public var startedAt: Date
    public var endsAt: Date
    public var mode: FocusMode
    public var isPaused: Bool
    public var remainingSecondsOnPause: TimeInterval?

    public init(
        startedAt: Date,
        endsAt: Date,
        mode: FocusMode,
        isPaused: Bool = false,
        remainingSecondsOnPause: TimeInterval? = nil
    ) {
        self.startedAt = startedAt
        self.endsAt = endsAt
        self.mode = mode
        self.isPaused = isPaused
        self.remainingSecondsOnPause = remainingSecondsOnPause
    }
}

public enum ChatRole: String, Codable, Sendable {
    case user
    case gatekeeper
}

public struct ChatMessage: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var role: ChatRole
    public var text: String
    public var timestamp: Date

    public init(
        id: UUID = UUID(),
        role: ChatRole,
        text: String,
        timestamp: Date
    ) {
        self.id = id
        self.role = role
        self.text = text
        self.timestamp = timestamp
    }
}

public enum GatekeeperDecisionKind: String, Codable, Sendable {
    case grantPass
    case hold
    case askFollowUp
}

public struct GatekeeperDecision: Codable, Sendable, Equatable {
    public var kind: GatekeeperDecisionKind
    public var minutes: Int
    public var reply: String

    public init(kind: GatekeeperDecisionKind, minutes: Int, reply: String) {
        self.kind = kind
        self.minutes = minutes
        self.reply = reply
    }
}

public struct CheckInHistoryEntry: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var timestamp: Date
    public var userReason: String
    public var decision: GatekeeperDecision

    public init(
        id: UUID = UUID(),
        timestamp: Date,
        userReason: String,
        decision: GatekeeperDecision
    ) {
        self.id = id
        self.timestamp = timestamp
        self.userReason = userReason
        self.decision = decision
    }
}
