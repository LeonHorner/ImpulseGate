package at.leonhorner.impulsegate.ui

import at.leonhorner.impulsegate.ai.GatekeeperAvailability
import at.leonhorner.impulsegate.ai.LocalGatekeeperEngine
import at.leonhorner.impulsegate.core.AppRuleConfig
import at.leonhorner.impulsegate.core.ChatMessage
import at.leonhorner.impulsegate.core.GatekeeperDecision
import at.leonhorner.impulsegate.core.GatekeeperDecisionKind
import at.leonhorner.impulsegate.core.ImpulseGateState
import at.leonhorner.impulsegate.core.RuleUpdateOutcome
import at.leonhorner.impulsegate.core.StrictnessLevel
import at.leonhorner.impulsegate.data.StateStore
import kotlinx.coroutines.runBlocking
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNotNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

private class InMemoryStateStore(initial: ImpulseGateState = ImpulseGateState()) : StateStore {
    private var state = initial

    override fun load(): ImpulseGateState = state

    override fun save(state: ImpulseGateState) {
        this.state = state
    }
}

private class StubEngine(private val decision: GatekeeperDecision? = null) : LocalGatekeeperEngine {
    override suspend fun checkAvailability(): GatekeeperAvailability =
        GatekeeperAvailability.AVAILABLE

    override suspend fun downloadModel(onProgress: (Long) -> Unit): Boolean = true

    override suspend fun evaluate(
        messages: List<ChatMessage>,
        config: AppRuleConfig,
        nowEpochMillis: Long,
        followUpsUsed: Int,
        languageCode: String,
    ): GatekeeperDecision = decision ?: throw IllegalStateException("Unavailable")
}

class AppControllerTest {
    @Test
    fun checkInGrantsClampedPassAndRecordsHistory() = runBlocking {
        val now = 1_800_000_000_000L
        val controller =
            AppController(
                store = InMemoryStateStore(),
                aiEngine =
                    StubEngine(
                        GatekeeperDecision(GatekeeperDecisionKind.GRANT_PASS, 90, "Short pass.")
                    ),
                nowProvider = { now },
            )

        val ok = controller.submitCheckInMessage("Reply to urgent message")
        assertTrue(ok)
        assertNotNull(controller.state.activePass)
        assertFalse(controller.state.activePass!!.isEmergency)
        val durationMillis = controller.state.activePass!!.expiresAtEpochMillis - now
        assertTrue(durationMillis <= 15 * 60_000L)
        assertEquals(1, controller.state.history.size)
    }

    @Test
    fun failedCheckInKeepsChatCleanAndSetsError() = runBlocking {
        val controller =
            AppController(
                store = InMemoryStateStore(),
                aiEngine = StubEngine(decision = null),
                nowProvider = { 1_800_000_000_000L },
            )

        val ok = controller.submitCheckInMessage("Check calendar")
        assertFalse(ok)
        assertTrue(controller.chatMessages.isEmpty())
        assertNotNull(controller.lastErrorMessage)
    }

    @Test
    fun looseningStrictnessSchedulesCoolingOff() {
        val controller =
            AppController(
                store = InMemoryStateStore(),
                aiEngine = StubEngine(),
                nowProvider = { 1_800_000_000_000L },
            )
        val proposed =
            controller.state.config.copy(
                gatekeeper =
                    controller.state.config.gatekeeper.copy(strictness = StrictnessLevel.RELAXED)
            )

        val outcome = controller.proposeRuleConfig(proposed)
        assertTrue(outcome is RuleUpdateOutcome.ScheduledCoolingOff)
        assertEquals(StrictnessLevel.BALANCED, controller.state.config.gatekeeper.strictness)
        assertNotNull(controller.state.pendingRuleChange)
    }

    @Test
    fun emergencyPassPreservesProtection() {
        val controller =
            AppController(
                store = InMemoryStateStore(),
                aiEngine = StubEngine(),
                nowProvider = { 1_800_000_000_000L },
            )
        controller.activateEmergencyPass(60)
        assertTrue(controller.state.activePass?.isEmergency == true)
        assertTrue(controller.state.config.protection.denyAppRemoval)
        assertTrue(controller.state.config.protection.requireAutomaticDateAndTime)
    }
}
