package at.leonhorner.impulsegate.core

import java.util.Locale
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

@Serializable
private data class RawDecisionJson(
    val action: String = "hold",
    val minutes: Int = 15,
    val reply: String = "",
)

object GatekeeperResponseParser {
    private val json = Json {
        ignoreUnknownKeys = true
        isLenient = true
    }

    fun parse(rawText: String, fallbackHoldMinutes: Int): GatekeeperDecision {
        val extracted = extractJsonObject(rawText)
        if (extracted != null) {
            val parsed = runCatching {
                json.decodeFromString<RawDecisionJson>(extracted)
            }
                .getOrNull()
            if (parsed != null) {
                val kind =
                    when (parsed.action.trim().lowercase(Locale.ROOT)) {
                        "grantpass",
                        "grant_pass",
                        "pass" -> GatekeeperDecisionKind.GRANT_PASS
                        "askfollowup",
                        "ask_follow_up",
                        "followup",
                        "follow_up" -> GatekeeperDecisionKind.ASK_FOLLOW_UP
                        else -> GatekeeperDecisionKind.HOLD
                    }
                val reply = parsed.reply.trim().ifEmpty { rawText.trim() }
                return GatekeeperDecision(kind = kind, minutes = parsed.minutes, reply = reply)
            }
        }
        return GatekeeperDecision(
            kind = GatekeeperDecisionKind.HOLD,
            minutes = fallbackHoldMinutes,
            reply = rawText.trim().ifEmpty { "Take a short pause before trying again." },
        )
    }

    private fun extractJsonObject(text: String): String? {
        val start = text.indexOf('{')
        val end = text.lastIndexOf('}')
        if (start < 0 || end <= start) return null
        return text.substring(start, end + 1)
    }
}
