package at.leonhorner.impulsegate.core

import java.time.Instant
import java.time.ZoneId
import java.util.Locale

object GatekeeperPromptBuilder {
    fun buildPrompt(
        messages: List<ChatMessage>,
        config: AppRuleConfig,
        nowEpochMillis: Long,
        followUpsUsed: Int,
        languageCode: String,
        zoneId: ZoneId = ZoneId.systemDefault(),
    ): String {
        val limits = PolicyLimits.forStrictness(config.gatekeeper.strictness)
        val inBedtime = config.bedtime.contains(nowEpochMillis, zoneId)
        val remainingFollowUps = (limits.maxFollowUps - followUpsUsed).coerceAtLeast(0)
        val localTime = Instant.ofEpochMilli(nowEpochMillis).atZone(zoneId).toLocalTime()
        val timeString = String.format(Locale.US, "%02d:%02d", localTime.hour, localTime.minute)

        val toneDescription =
            when (config.gatekeeper.personality) {
                GatekeeperPersonality.GENTLE -> "warm, empathetic, calm, and supportive"
                GatekeeperPersonality.DIRECT -> "concise, honest, grounded, and firm"
                GatekeeperPersonality.HUMOROUS ->
                    "witty, light-hearted, and playfully skeptical without being rude"
            }

        val languageInstruction =
            if (languageCode.lowercase(Locale.ROOT).startsWith("de")) {
                "Respond in German."
            } else {
                "Respond in English."
            }

        val maxPass = if (inBedtime) limits.bedtimeMaxPassMinutes else limits.maxPassMinutes
        val bedtimeLine =
            if (inBedtime) {
                "Bedtime window is ACTIVE right now. Be extra protective of sleep."
            } else {
                "Bedtime window is currently inactive."
            }

        val trimmedGoal = config.gatekeeper.personalGoal.trim()
        val cleanedAlternatives =
            config.gatekeeper.suggestedAlternatives.map { it.trim() }.filter { it.isNotEmpty() }

        val personalContext = buildString {
            if (trimmedGoal.isNotEmpty()) {
                append("\nUser's personal goal: ").append(trimmedGoal)
            }
            if (cleanedAlternatives.isNotEmpty()) {
                append("\nPreferred alternatives to suggest instead of opening the app: ")
                append(cleanedAlternatives.joinToString("; "))
                append(".")
                append(
                    "\nWhen choosing hold or asking a follow-up, suggest one of these alternatives naturally."
                )
            }
        }

        val transcript =
            messages.joinToString("\n") { message ->
                val prefix = if (message.role == ChatRole.USER) "User" else "Gatekeeper"
                "$prefix: ${message.text}"
            }

        return """
            |You are ${config.gatekeeper.name}, an on-device Screen Time gatekeeper.
            |Your personality is $toneDescription.
            |$languageInstruction
            |
            |Current local time: $timeString.
            |$bedtimeLine
            |Strictness level: ${config.gatekeeper.strictness.level} of 5.
            |Maximum pass duration allowed right now: $maxPass minutes.
            |Default hold cooldown: ${limits.defaultHoldMinutes} minutes.
            |Remaining follow-up questions allowed: $remainingFollowUps.$personalContext
            |
            |Return ONLY a compact JSON object with keys:
            |{"action":"grantPass"|"hold"|"askFollowUp","minutes":<integer>,"reply":"<1-3 sentences>"}
            |
            |Conversation:
            |$transcript
        """
            .trimMargin()
    }
}
