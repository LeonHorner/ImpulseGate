package at.leonhorner.impulsegate.core

import java.time.ZoneOffset
import java.time.ZonedDateTime
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class PolicyEngineTest {
    private fun epochMillis(hour: Int, minute: Int, day: Int = 10): Long =
        ZonedDateTime.of(2026, 12, day, hour, minute, 0, 0, ZoneOffset.UTC)
            .toInstant()
            .toEpochMilli()

    @Test
    fun overnightBedtimeContainment() {
        val rule = BedtimeRule(isEnabled = true, start = TimeOfDay(22, 30), end = TimeOfDay(7, 0))
        assertTrue(rule.contains(epochMillis(23, 15), ZoneOffset.UTC))
        assertTrue(rule.contains(epochMillis(6, 59), ZoneOffset.UTC))
        assertFalse(rule.contains(epochMillis(7, 0), ZoneOffset.UTC))
        assertFalse(rule.contains(epochMillis(14, 0), ZoneOffset.UTC))
        assertEquals(510, rule.durationMinutes)
    }

    @Test
    fun tighteningAppliesImmediately() {
        val now = epochMillis(12, 0)
        val current =
            AppRuleConfig(
                dailyLimitMinutes = 45,
                gatekeeper = GatekeeperProfile(strictness = StrictnessLevel.MINDFUL),
                protection = ProtectionSettings(false, false),
            )
        val proposed =
            AppRuleConfig(
                dailyLimitMinutes = 20,
                gatekeeper =
                    GatekeeperProfile(
                        name = "Nova",
                        personality = GatekeeperPersonality.HUMOROUS,
                        strictness = StrictnessLevel.FIRM,
                    ),
                protection = ProtectionSettings(true, true),
            )

        assertEquals(
            RuleUpdateOutcome.AppliedImmediately(proposed),
            PolicyEngine.requestRuleUpdate(current, proposed, now),
        )
    }

    @Test
    fun loweringStrictnessSchedules24HourCoolingOff() {
        val now = epochMillis(12, 0)
        val current =
            AppRuleConfig(gatekeeper = GatekeeperProfile(strictness = StrictnessLevel.FIRM))
        val proposed =
            current.copy(
                gatekeeper = current.gatekeeper.copy(strictness = StrictnessLevel.BALANCED)
            )

        val outcome = PolicyEngine.requestRuleUpdate(current, proposed, now)
        assertTrue(outcome is RuleUpdateOutcome.ScheduledCoolingOff)
        val scheduled = outcome as RuleUpdateOutcome.ScheduledCoolingOff
        assertEquals(current, scheduled.current)
        assertEquals(
            now + PolicyEngine.DEFAULT_COOLING_OFF_MILLIS,
            scheduled.pending.effectiveAtEpochMillis,
        )
    }

    @Test
    fun pendingChangeActivatesAtExactBoundary() {
        val start = epochMillis(12, 0, day = 10)
        val current = AppRuleConfig(dailyLimitMinutes = 20)
        val proposed = current.copy(dailyLimitMinutes = 45)
        val effectiveAt = start + PolicyEngine.DEFAULT_COOLING_OFF_MILLIS
        val pending = PendingRuleChange(proposed, start, effectiveAt)

        val before = PolicyEngine.resolvePendingChange(current, pending, effectiveAt - 1L)
        assertEquals(current, before.config)
        assertEquals(pending, before.pending)

        val atBoundary = PolicyEngine.resolvePendingChange(current, pending, effectiveAt)
        assertEquals(proposed, atBoundary.config)
        assertNull(atBoundary.pending)
    }

    @Test
    fun guardrailsClampPassAndEnforceBedtimeFortress() {
        val config =
            AppRuleConfig(
                bedtime = BedtimeRule(true, TimeOfDay(22, 0), TimeOfDay(7, 0)),
                gatekeeper = GatekeeperProfile(strictness = StrictnessLevel.FORTRESS),
            )

        val daytime =
            PolicyEngine.enforceGuardrails(
                rawDecision = GatekeeperDecision(GatekeeperDecisionKind.GRANT_PASS, 45, "Okay"),
                config = config,
                nowEpochMillis = epochMillis(14, 0),
                followUpsUsed = 0,
                activeHold = null,
                zoneId = ZoneOffset.UTC,
            )
        assertEquals(GatekeeperDecisionKind.GRANT_PASS, daytime.kind)
        assertEquals(5, daytime.minutes)

        val nighttime =
            PolicyEngine.enforceGuardrails(
                rawDecision = GatekeeperDecision(GatekeeperDecisionKind.GRANT_PASS, 10, "Sleep"),
                config = config,
                nowEpochMillis = epochMillis(23, 30),
                followUpsUsed = 0,
                activeHold = null,
                zoneId = ZoneOffset.UTC,
            )
        assertEquals(GatekeeperDecisionKind.HOLD, nighttime.kind)
        assertEquals(30, nighttime.minutes)
    }

    @Test
    fun promptBuilderIncludesGoalAndAlternatives() {
        val config =
            AppRuleConfig(
                gatekeeper =
                    GatekeeperProfile(
                        name = "Klara",
                        personality = GatekeeperPersonality.HUMOROUS,
                        strictness = StrictnessLevel.FIRM,
                        personalGoal = "Read more before sleep",
                        suggestedAlternatives = listOf("Read 10 pages", "Drink water"),
                    )
            )
        val prompt =
            GatekeeperPromptBuilder.buildPrompt(
                messages =
                    listOf(ChatMessage("1", ChatRole.USER, "Check feed", epochMillis(16, 5))),
                config = config,
                nowEpochMillis = epochMillis(16, 5),
                followUpsUsed = 1,
                languageCode = "de",
                zoneId = ZoneOffset.UTC,
            )
        assertTrue(prompt.contains("Klara"))
        assertTrue(prompt.contains("Respond in German."))
        assertTrue(prompt.contains("User's personal goal: Read more before sleep"))
        assertTrue(prompt.contains("Read 10 pages; Drink water"))
    }

    @Test
    fun responseParserExtractsJsonAndFallsBackSafely() {
        val parsed =
            GatekeeperResponseParser.parse(
                "```json\n{\"action\":\"grantPass\",\"minutes\":10,\"reply\":\"Go ahead.\"}\n```",
                fallbackHoldMinutes = 15,
            )
        assertEquals(GatekeeperDecisionKind.GRANT_PASS, parsed.kind)
        assertEquals(10, parsed.minutes)
        assertEquals("Go ahead.", parsed.reply)

        val fallback = GatekeeperResponseParser.parse("Not json at all", fallbackHoldMinutes = 20)
        assertEquals(GatekeeperDecisionKind.HOLD, fallback.kind)
        assertEquals(20, fallback.minutes)
    }

    @Test
    fun shouldBlockRespectsLimitPassBedtimeAndFocus() {
        val now = epochMillis(14, 0)
        val baseState =
            ImpulseGateState(
                config = AppRuleConfig(dailyLimitMinutes = 30),
                blockedPackages = setOf("com.example.social"),
            )
        assertFalse(
            PolicyEngine.shouldBlockPackage(
                "com.example.social",
                baseState,
                20,
                now,
                ZoneOffset.UTC,
            )
        )
        assertTrue(
            PolicyEngine.shouldBlockPackage(
                "com.example.social",
                baseState,
                30,
                now,
                ZoneOffset.UTC,
            )
        )

        val withPass =
            baseState.copy(
                activePass = ActivePass(now, now + 600_000L, "Message", isEmergency = false)
            )
        assertFalse(
            PolicyEngine.shouldBlockPackage("com.example.social", withPass, 40, now, ZoneOffset.UTC)
        )

        val withFocus =
            baseState.copy(
                focusSession = FocusSessionEngine.start(FocusMode.POMODORO_25, null, now)
            )
        assertTrue(
            PolicyEngine.shouldBlockPackage("com.example.social", withFocus, 0, now, ZoneOffset.UTC)
        )
    }

    @Test
    fun emergencyPassClampsRange() {
        val now = epochMillis(10, 0)
        val shortPass = PolicyEngine.createEmergencyPass(5, now)
        assertEquals(now + 30 * 60_000L, shortPass.expiresAtEpochMillis)
        assertTrue(shortPass.isEmergency)

        val longPass = PolicyEngine.createEmergencyPass(5000, now)
        assertEquals(now + 1440 * 60_000L, longPass.expiresAtEpochMillis)
    }
}
