package at.leonhorner.impulsegate.core

import java.time.ZoneId

data class PolicyLimits(
    val minPassMinutes: Int,
    val maxPassMinutes: Int,
    val bedtimeMaxPassMinutes: Int,
    val defaultHoldMinutes: Int,
    val maxFollowUps: Int,
) {
    companion object {
        fun forStrictness(level: StrictnessLevel): PolicyLimits =
            when (level) {
                StrictnessLevel.RELAXED ->
                    PolicyLimits(
                        minPassMinutes = 5,
                        maxPassMinutes = 30,
                        bedtimeMaxPassMinutes = 15,
                        defaultHoldMinutes = 5,
                        maxFollowUps = 2,
                    )
                StrictnessLevel.MINDFUL ->
                    PolicyLimits(
                        minPassMinutes = 5,
                        maxPassMinutes = 20,
                        bedtimeMaxPassMinutes = 10,
                        defaultHoldMinutes = 10,
                        maxFollowUps = 2,
                    )
                StrictnessLevel.BALANCED ->
                    PolicyLimits(
                        minPassMinutes = 3,
                        maxPassMinutes = 15,
                        bedtimeMaxPassMinutes = 5,
                        defaultHoldMinutes = 15,
                        maxFollowUps = 2,
                    )
                StrictnessLevel.FIRM ->
                    PolicyLimits(
                        minPassMinutes = 2,
                        maxPassMinutes = 10,
                        bedtimeMaxPassMinutes = 3,
                        defaultHoldMinutes = 20,
                        maxFollowUps = 2,
                    )
                StrictnessLevel.FORTRESS ->
                    PolicyLimits(
                        minPassMinutes = 2,
                        maxPassMinutes = 5,
                        bedtimeMaxPassMinutes = 0,
                        defaultHoldMinutes = 30,
                        maxFollowUps = 1,
                    )
            }
    }
}

sealed interface RuleUpdateOutcome {
    data class Unchanged(val config: AppRuleConfig) : RuleUpdateOutcome

    data class AppliedImmediately(val config: AppRuleConfig) : RuleUpdateOutcome

    data class ScheduledCoolingOff(val current: AppRuleConfig, val pending: PendingRuleChange) :
        RuleUpdateOutcome
}

data class ResolvedPendingChange(val config: AppRuleConfig, val pending: PendingRuleChange?)

object PolicyEngine {
    const val DEFAULT_COOLING_OFF_MILLIS: Long = 24L * 60L * 60L * 1000L
    val EMERGENCY_PASS_RANGE_MINUTES: IntRange = 30..1440

    fun isLoosening(current: AppRuleConfig, proposed: AppRuleConfig): Boolean {
        if (proposed.gatekeeper.strictness.level < current.gatekeeper.strictness.level) {
            return true
        }
        if (proposed.dailyLimitMinutes > current.dailyLimitMinutes) {
            return true
        }
        if (current.bedtime.isEnabled && !proposed.bedtime.isEnabled) {
            return true
        }
        if (
            current.bedtime.isEnabled &&
                proposed.bedtime.isEnabled &&
                proposed.bedtime.durationMinutes < current.bedtime.durationMinutes
        ) {
            return true
        }
        if (current.protection.denyAppRemoval && !proposed.protection.denyAppRemoval) {
            return true
        }
        if (
            current.protection.requireAutomaticDateAndTime &&
                !proposed.protection.requireAutomaticDateAndTime
        ) {
            return true
        }
        return false
    }

    fun requestRuleUpdate(
        current: AppRuleConfig,
        proposed: AppRuleConfig,
        nowEpochMillis: Long,
        coolingOffMillis: Long = DEFAULT_COOLING_OFF_MILLIS,
    ): RuleUpdateOutcome {
        val normalizedProposed = proposed.normalized()
        if (current == normalizedProposed) {
            return RuleUpdateOutcome.Unchanged(current)
        }
        if (isLoosening(current, normalizedProposed)) {
            val pending =
                PendingRuleChange(
                    proposed = normalizedProposed,
                    requestedAtEpochMillis = nowEpochMillis,
                    effectiveAtEpochMillis =
                        nowEpochMillis + coolingOffMillis.coerceAtLeast(60_000L),
                )
            return RuleUpdateOutcome.ScheduledCoolingOff(current = current, pending = pending)
        }
        return RuleUpdateOutcome.AppliedImmediately(normalizedProposed)
    }

    fun resolvePendingChange(
        current: AppRuleConfig,
        pending: PendingRuleChange?,
        nowEpochMillis: Long,
    ): ResolvedPendingChange {
        if (pending == null) return ResolvedPendingChange(current, null)
        return if (nowEpochMillis >= pending.effectiveAtEpochMillis) {
            ResolvedPendingChange(pending.proposed, null)
        } else {
            ResolvedPendingChange(current, pending)
        }
    }

    fun enforceGuardrails(
        rawDecision: GatekeeperDecision,
        config: AppRuleConfig,
        nowEpochMillis: Long,
        followUpsUsed: Int,
        activeHold: ActiveHold?,
        zoneId: ZoneId = ZoneId.systemDefault(),
    ): GatekeeperDecision {
        val limits = PolicyLimits.forStrictness(config.gatekeeper.strictness)

        if (activeHold != null && activeHold.isActive(nowEpochMillis)) {
            val remaining = activeHold.remainingMinutes(nowEpochMillis).coerceAtLeast(1)
            return GatekeeperDecision(
                kind = GatekeeperDecisionKind.HOLD,
                minutes = remaining,
                reply = rawDecision.reply,
            )
        }

        return when (rawDecision.kind) {
            GatekeeperDecisionKind.ASK_FOLLOW_UP -> {
                if (followUpsUsed >= limits.maxFollowUps) {
                    GatekeeperDecision(
                        kind = GatekeeperDecisionKind.HOLD,
                        minutes = limits.defaultHoldMinutes,
                        reply = rawDecision.reply,
                    )
                } else {
                    GatekeeperDecision(
                        kind = GatekeeperDecisionKind.ASK_FOLLOW_UP,
                        minutes = 0,
                        reply = rawDecision.reply,
                    )
                }
            }
            GatekeeperDecisionKind.GRANT_PASS -> {
                val inBedtime = config.bedtime.contains(nowEpochMillis, zoneId)
                val maxAllowed =
                    if (inBedtime) limits.bedtimeMaxPassMinutes else limits.maxPassMinutes
                if (maxAllowed <= 0) {
                    GatekeeperDecision(
                        kind = GatekeeperDecisionKind.HOLD,
                        minutes = limits.defaultHoldMinutes,
                        reply = rawDecision.reply,
                    )
                } else {
                    val clamped = rawDecision.minutes.coerceIn(limits.minPassMinutes, maxAllowed)
                    GatekeeperDecision(
                        kind = GatekeeperDecisionKind.GRANT_PASS,
                        minutes = clamped,
                        reply = rawDecision.reply,
                    )
                }
            }
            GatekeeperDecisionKind.HOLD -> {
                val clamped = rawDecision.minutes.coerceIn(limits.defaultHoldMinutes, 120)
                GatekeeperDecision(
                    kind = GatekeeperDecisionKind.HOLD,
                    minutes = clamped,
                    reply = rawDecision.reply,
                )
            }
        }
    }

    fun createEmergencyPass(
        durationMinutes: Int,
        nowEpochMillis: Long,
        reason: String = "Emergency pass",
    ): ActivePass {
        val clamped = durationMinutes.coerceIn(EMERGENCY_PASS_RANGE_MINUTES)
        return ActivePass(
            grantedAtEpochMillis = nowEpochMillis,
            expiresAtEpochMillis = nowEpochMillis + clamped * 60_000L,
            reason = reason,
            isEmergency = true,
        )
    }

    fun shouldBlockPackage(
        packageName: String,
        state: ImpulseGateState,
        dailyUsageMinutes: Int,
        nowEpochMillis: Long,
        zoneId: ZoneId = ZoneId.systemDefault(),
    ): Boolean {
        val activePass = state.activePass?.takeIf { it.isActive(nowEpochMillis) }
        val hasActivePass = activePass != null
        val hasEmergencyPass = activePass?.isEmergency == true

        val inFocus =
            FocusSessionEngine.isActive(state.focusSession, nowEpochMillis) &&
                state.focusSession?.isPaused != true
        if (inFocus && !hasEmergencyPass) {
            val effectiveFocusPackages = state.focusPackages.ifEmpty { state.blockedPackages }
            if (packageName in effectiveFocusPackages) return true
        }

        if (packageName !in state.blockedPackages) return false
        if (hasActivePass) return false

        if (state.config.bedtime.contains(nowEpochMillis, zoneId)) return true
        if (dailyUsageMinutes >= state.config.dailyLimitMinutes) return true
        return false
    }
}
