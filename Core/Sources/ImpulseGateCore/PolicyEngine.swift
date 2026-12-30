import Foundation

public struct PolicyLimits: Sendable, Equatable {
    public let minPassMinutes: Int
    public let maxPassMinutes: Int
    public let bedtimeMaxPassMinutes: Int
    public let defaultHoldMinutes: Int
    public let maxFollowUps: Int

    public init(
        minPassMinutes: Int,
        maxPassMinutes: Int,
        bedtimeMaxPassMinutes: Int,
        defaultHoldMinutes: Int,
        maxFollowUps: Int
    ) {
        self.minPassMinutes = minPassMinutes
        self.maxPassMinutes = maxPassMinutes
        self.bedtimeMaxPassMinutes = bedtimeMaxPassMinutes
        self.defaultHoldMinutes = defaultHoldMinutes
        self.maxFollowUps = maxFollowUps
    }

    public static func forStrictness(_ level: StrictnessLevel) -> PolicyLimits {
        switch level {
        case .relaxed:
            PolicyLimits(
                minPassMinutes: 5,
                maxPassMinutes: 30,
                bedtimeMaxPassMinutes: 15,
                defaultHoldMinutes: 5,
                maxFollowUps: 2
            )
        case .mindful:
            PolicyLimits(
                minPassMinutes: 5,
                maxPassMinutes: 20,
                bedtimeMaxPassMinutes: 10,
                defaultHoldMinutes: 10,
                maxFollowUps: 2
            )
        case .balanced:
            PolicyLimits(
                minPassMinutes: 3,
                maxPassMinutes: 15,
                bedtimeMaxPassMinutes: 5,
                defaultHoldMinutes: 15,
                maxFollowUps: 2
            )
        case .firm:
            PolicyLimits(
                minPassMinutes: 2,
                maxPassMinutes: 10,
                bedtimeMaxPassMinutes: 3,
                defaultHoldMinutes: 20,
                maxFollowUps: 2
            )
        case .fortress:
            PolicyLimits(
                minPassMinutes: 2,
                maxPassMinutes: 5,
                bedtimeMaxPassMinutes: 0,
                defaultHoldMinutes: 30,
                maxFollowUps: 1
            )
        }
    }
}

public enum RuleUpdateOutcome: Sendable, Equatable {
    case unchanged(AppRuleConfig)
    case appliedImmediately(AppRuleConfig)
    case scheduledCoolingOff(current: AppRuleConfig, pending: PendingRuleChange)
}

public enum PolicyEngine {
    public static let defaultCoolingOffDuration: TimeInterval = 24 * 60 * 60
    public static let emergencyPassRangeMinutes: ClosedRange<Int> = 30...1440

    public static func isLoosening(
        from current: AppRuleConfig,
        to proposed: AppRuleConfig
    ) -> Bool {
        if proposed.gatekeeper.strictness < current.gatekeeper.strictness {
            return true
        }
        if proposed.dailyLimitMinutes > current.dailyLimitMinutes {
            return true
        }
        if current.bedtime.isEnabled && !proposed.bedtime.isEnabled {
            return true
        }
        if current.bedtime.isEnabled
            && proposed.bedtime.isEnabled
            && proposed.bedtime.durationMinutes < current.bedtime.durationMinutes
        {
            return true
        }
        if current.protection.denyAppRemoval && !proposed.protection.denyAppRemoval {
            return true
        }
        if current.protection.requireAutomaticDateAndTime
            && !proposed.protection.requireAutomaticDateAndTime
        {
            return true
        }
        return false
    }

    public static func requestRuleUpdate(
        current: AppRuleConfig,
        proposed: AppRuleConfig,
        now: Date,
        coolingOffDuration: TimeInterval = defaultCoolingOffDuration
    ) -> RuleUpdateOutcome {
        if current == proposed {
            return .unchanged(current)
        }
        if isLoosening(from: current, to: proposed) {
            let pending = PendingRuleChange(
                proposed: proposed,
                requestedAt: now,
                effectiveAt: now.addingTimeInterval(max(coolingOffDuration, 60))
            )
            return .scheduledCoolingOff(current: current, pending: pending)
        }
        return .appliedImmediately(proposed)
    }

    public static func resolvePendingChange(
        current: AppRuleConfig,
        pending: PendingRuleChange?,
        now: Date
    ) -> (config: AppRuleConfig, pending: PendingRuleChange?) {
        guard let pending else {
            return (current, nil)
        }
        if now >= pending.effectiveAt {
            return (pending.proposed, nil)
        }
        return (current, pending)
    }

    public static func enforceGuardrails(
        rawDecision: GatekeeperDecision,
        config: AppRuleConfig,
        now: Date,
        followUpsUsed: Int,
        activeHold: ActiveHold?,
        calendar: Calendar = .current
    ) -> GatekeeperDecision {
        let limits = PolicyLimits.forStrictness(config.gatekeeper.strictness)

        if let activeHold, activeHold.isActive(at: now) {
            let remaining = max(1, activeHold.remainingMinutes(at: now))
            return GatekeeperDecision(
                kind: .hold,
                minutes: remaining,
                reply: rawDecision.reply
            )
        }

        switch rawDecision.kind {
        case .askFollowUp:
            if followUpsUsed >= limits.maxFollowUps {
                return GatekeeperDecision(
                    kind: .hold,
                    minutes: limits.defaultHoldMinutes,
                    reply: rawDecision.reply
                )
            }
            return GatekeeperDecision(
                kind: .askFollowUp,
                minutes: 0,
                reply: rawDecision.reply
            )

        case .grantPass:
            let inBedtime = config.bedtime.contains(now, calendar: calendar)
            let maxAllowed = inBedtime ? limits.bedtimeMaxPassMinutes : limits.maxPassMinutes
            if maxAllowed <= 0 {
                return GatekeeperDecision(
                    kind: .hold,
                    minutes: limits.defaultHoldMinutes,
                    reply: rawDecision.reply
                )
            }
            let clamped = min(max(rawDecision.minutes, limits.minPassMinutes), maxAllowed)
            return GatekeeperDecision(
                kind: .grantPass,
                minutes: clamped,
                reply: rawDecision.reply
            )

        case .hold:
            let clamped = min(max(rawDecision.minutes, limits.defaultHoldMinutes), 120)
            return GatekeeperDecision(
                kind: .hold,
                minutes: clamped,
                reply: rawDecision.reply
            )
        }
    }

    public static func createEmergencyPass(
        durationMinutes: Int,
        now: Date,
        reason: String = "Emergency pass"
    ) -> ActivePass {
        let clamped = min(
            max(durationMinutes, emergencyPassRangeMinutes.lowerBound),
            emergencyPassRangeMinutes.upperBound
        )
        return ActivePass(
            grantedAt: now,
            expiresAt: now.addingTimeInterval(TimeInterval(clamped * 60)),
            reason: reason,
            isEmergency: true
        )
    }
}
