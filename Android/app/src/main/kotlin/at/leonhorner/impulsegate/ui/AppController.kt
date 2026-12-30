package at.leonhorner.impulsegate.ui

import at.leonhorner.impulsegate.ai.GatekeeperAvailability
import at.leonhorner.impulsegate.ai.LocalGatekeeperEngine
import at.leonhorner.impulsegate.core.ActiveHold
import at.leonhorner.impulsegate.core.ActivePass
import at.leonhorner.impulsegate.core.AppRuleConfig
import at.leonhorner.impulsegate.core.ChatMessage
import at.leonhorner.impulsegate.core.ChatRole
import at.leonhorner.impulsegate.core.CheckInHistoryEntry
import at.leonhorner.impulsegate.core.FocusMode
import at.leonhorner.impulsegate.core.FocusSessionEngine
import at.leonhorner.impulsegate.core.GatekeeperDecision
import at.leonhorner.impulsegate.core.GatekeeperDecisionKind
import at.leonhorner.impulsegate.core.ImpulseGateState
import at.leonhorner.impulsegate.core.PolicyEngine
import at.leonhorner.impulsegate.core.RuleUpdateOutcome
import at.leonhorner.impulsegate.data.StateStore
import java.util.UUID

class AppController(
    private val store: StateStore,
    private val aiEngine: LocalGatekeeperEngine,
    private val nowProvider: () -> Long = { System.currentTimeMillis() },
) {
    var state: ImpulseGateState = store.load()
        private set

    var chatMessages: List<ChatMessage> = emptyList()
        private set

    var followUpsUsed: Int = 0
        private set

    var lastErrorMessage: String? = null
        private set

    var aiAvailability: GatekeeperAvailability = GatekeeperAvailability.UNAVAILABLE
        private set

    init {
        refreshState()
    }

    fun currentTimeMillis(): Long = nowProvider()

    fun refreshState() {
        val now = nowProvider()
        var current = store.load()
        val resolved =
            PolicyEngine.resolvePendingChange(
                current = current.config,
                pending = current.pendingRuleChange,
                nowEpochMillis = now,
            )
        current = current.copy(config = resolved.config, pendingRuleChange = resolved.pending)
        if (current.activePass?.isActive(now) == false) {
            current = current.copy(activePass = null)
        }
        if (current.activeHold?.isActive(now) == false) {
            current = current.copy(activeHold = null)
        }
        if (!FocusSessionEngine.isActive(current.focusSession, now)) {
            current = current.copy(focusSession = null)
        }
        state = current
        store.save(current)
    }

    suspend fun refreshAiAvailability() {
        aiAvailability = aiEngine.checkAvailability()
    }

    suspend fun downloadAiModel(onProgress: (Long) -> Unit = {}): Boolean {
        aiAvailability = GatekeeperAvailability.DOWNLOADING
        val ok = aiEngine.downloadModel(onProgress)
        aiAvailability = aiEngine.checkAvailability()
        return ok
    }

    fun updateBlockedPackages(packages: Set<String>) {
        state = state.copy(blockedPackages = packages)
        store.save(state)
    }

    fun updateFocusPackages(packages: Set<String>) {
        state = state.copy(focusPackages = packages)
        store.save(state)
    }

    fun proposeRuleConfig(proposed: AppRuleConfig): RuleUpdateOutcome {
        val outcome =
            PolicyEngine.requestRuleUpdate(
                current = state.config,
                proposed = proposed,
                nowEpochMillis = nowProvider(),
            )
        when (outcome) {
            is RuleUpdateOutcome.Unchanged -> Unit
            is RuleUpdateOutcome.AppliedImmediately -> {
                state = state.copy(config = outcome.config, pendingRuleChange = null)
                store.save(state)
            }
            is RuleUpdateOutcome.ScheduledCoolingOff -> {
                state = state.copy(pendingRuleChange = outcome.pending)
                store.save(state)
            }
        }
        return outcome
    }

    fun cancelPendingRuleChange() {
        state = state.copy(pendingRuleChange = null)
        store.save(state)
    }

    fun activateEmergencyPass(durationMinutes: Int) {
        val pass = PolicyEngine.createEmergencyPass(durationMinutes, nowProvider())
        state = state.copy(activePass = pass, activeHold = null)
        store.save(state)
    }

    fun endActivePassEarly() {
        state = state.copy(activePass = null)
        store.save(state)
    }

    fun startFocusSession(mode: FocusMode, customMinutes: Int? = null) {
        val session = FocusSessionEngine.start(mode, customMinutes, nowProvider())
        state = state.copy(focusSession = session)
        store.save(state)
    }

    fun toggleFocusPause() {
        val session = state.focusSession ?: return
        val now = nowProvider()
        val updated =
            if (session.isPaused) {
                FocusSessionEngine.resume(session, now)
            } else {
                FocusSessionEngine.pause(session, now)
            }
        state = state.copy(focusSession = updated)
        store.save(state)
    }

    fun stopFocusSession() {
        state = state.copy(focusSession = null)
        store.save(state)
    }

    fun resetCheckInChat() {
        chatMessages = emptyList()
        followUpsUsed = 0
        lastErrorMessage = null
    }

    suspend fun submitCheckInMessage(text: String, languageCode: String = "en"): Boolean {
        val trimmed = text.trim()
        if (trimmed.isEmpty()) return false
        val now = nowProvider()
        val userMessage =
            ChatMessage(
                id = UUID.randomUUID().toString(),
                role = ChatRole.USER,
                text = trimmed,
                timestampEpochMillis = now,
            )
        val previousMessages = chatMessages
        chatMessages = previousMessages + userMessage
        lastErrorMessage = null

        return try {
            val rawDecision =
                aiEngine.evaluate(
                    messages = chatMessages,
                    config = state.config,
                    nowEpochMillis = now,
                    followUpsUsed = followUpsUsed,
                    languageCode = languageCode,
                )
            val decision =
                PolicyEngine.enforceGuardrails(
                    rawDecision = rawDecision,
                    config = state.config,
                    nowEpochMillis = now,
                    followUpsUsed = followUpsUsed,
                    activeHold = state.activeHold,
                )
            chatMessages =
                chatMessages +
                    ChatMessage(
                        id = UUID.randomUUID().toString(),
                        role = ChatRole.GATEKEEPER,
                        text = decision.reply,
                        timestampEpochMillis = now,
                    )
            applyDecision(trimmed, decision, now)
            true
        } catch (error: Throwable) {
            chatMessages = previousMessages
            lastErrorMessage = error.message ?: "On-device AI failed."
            false
        }
    }

    private fun applyDecision(reason: String, decision: GatekeeperDecision, now: Long) {
        when (decision.kind) {
            GatekeeperDecisionKind.ASK_FOLLOW_UP -> followUpsUsed += 1
            GatekeeperDecisionKind.GRANT_PASS -> {
                val pass =
                    ActivePass(
                        grantedAtEpochMillis = now,
                        expiresAtEpochMillis = now + decision.minutes * 60_000L,
                        reason = reason,
                        isEmergency = false,
                    )
                val history = prependHistory(reason, decision, now)
                state = state.copy(activePass = pass, activeHold = null, history = history)
                store.save(state)
            }
            GatekeeperDecisionKind.HOLD -> {
                val hold =
                    ActiveHold(
                        startedAtEpochMillis = now,
                        expiresAtEpochMillis = now + decision.minutes * 60_000L,
                        reason = reason,
                    )
                val history = prependHistory(reason, decision, now)
                state = state.copy(activeHold = hold, history = history)
                store.save(state)
            }
        }
    }

    private fun prependHistory(
        reason: String,
        decision: GatekeeperDecision,
        now: Long,
    ): List<CheckInHistoryEntry> {
        val entry =
            CheckInHistoryEntry(
                id = UUID.randomUUID().toString(),
                timestampEpochMillis = now,
                userReason = reason,
                decision = decision,
            )
        return (listOf(entry) + state.history).take(50)
    }

    fun close() {
        aiEngine.close()
    }
}
