package at.leonhorner.impulsegate.core

import java.time.Instant
import java.time.ZoneId
import kotlin.math.ceil
import kotlinx.serialization.Serializable

@Serializable
enum class StrictnessLevel(val level: Int) {
    RELAXED(1),
    MINDFUL(2),
    BALANCED(3),
    FIRM(4),
    FORTRESS(5);

    companion object {
        fun fromLevel(value: Int): StrictnessLevel =
            entries.firstOrNull { it.level == value } ?: BALANCED
    }
}

@Serializable
enum class GatekeeperPersonality {
    GENTLE,
    DIRECT,
    HUMOROUS,
}

@Serializable
data class GatekeeperProfile(
    val name: String = "Atlas",
    val personality: GatekeeperPersonality = GatekeeperPersonality.DIRECT,
    val strictness: StrictnessLevel = StrictnessLevel.BALANCED,
    val personalGoal: String = "",
    val suggestedAlternatives: List<String> = emptyList(),
)

@Serializable
data class TimeOfDay(val hour: Int, val minute: Int) {
    val clampedHour: Int
        get() = hour.coerceIn(0, 23)

    val clampedMinute: Int
        get() = minute.coerceIn(0, 59)

    val minutesSinceMidnight: Int
        get() = clampedHour * 60 + clampedMinute
}

@Serializable
data class BedtimeRule(
    val isEnabled: Boolean = true,
    val start: TimeOfDay = TimeOfDay(22, 30),
    val end: TimeOfDay = TimeOfDay(7, 0),
) {
    val durationMinutes: Int
        get() {
            val startMinutes = start.minutesSinceMidnight
            val endMinutes = end.minutesSinceMidnight
            if (startMinutes == endMinutes) return 0
            if (startMinutes < endMinutes) return endMinutes - startMinutes
            return (24 * 60 - startMinutes) + endMinutes
        }

    fun contains(nowEpochMillis: Long, zoneId: ZoneId = ZoneId.systemDefault()): Boolean {
        if (!isEnabled) return false
        val localTime = Instant.ofEpochMilli(nowEpochMillis).atZone(zoneId).toLocalTime()
        val current = localTime.hour * 60 + localTime.minute
        val startMinutes = start.minutesSinceMidnight
        val endMinutes = end.minutesSinceMidnight
        if (startMinutes == endMinutes) return false
        return if (startMinutes < endMinutes) {
            current in startMinutes until endMinutes
        } else {
            current >= startMinutes || current < endMinutes
        }
    }
}

@Serializable
data class ProtectionSettings(
    val denyAppRemoval: Boolean = true,
    val requireAutomaticDateAndTime: Boolean = true,
)

@Serializable
data class AppRuleConfig(
    val dailyLimitMinutes: Int = 30,
    val bedtime: BedtimeRule = BedtimeRule(),
    val gatekeeper: GatekeeperProfile = GatekeeperProfile(),
    val protection: ProtectionSettings = ProtectionSettings(),
) {
    fun normalized(): AppRuleConfig = copy(dailyLimitMinutes = dailyLimitMinutes.coerceIn(1, 720))
}

@Serializable
data class PendingRuleChange(
    val proposed: AppRuleConfig,
    val requestedAtEpochMillis: Long,
    val effectiveAtEpochMillis: Long,
)

@Serializable
data class ActivePass(
    val grantedAtEpochMillis: Long,
    val expiresAtEpochMillis: Long,
    val reason: String,
    val isEmergency: Boolean,
) {
    fun isActive(nowEpochMillis: Long): Boolean = nowEpochMillis < expiresAtEpochMillis
}

@Serializable
data class ActiveHold(
    val startedAtEpochMillis: Long,
    val expiresAtEpochMillis: Long,
    val reason: String,
) {
    fun isActive(nowEpochMillis: Long): Boolean = nowEpochMillis < expiresAtEpochMillis

    fun remainingMinutes(nowEpochMillis: Long): Int {
        val remainingMillis = expiresAtEpochMillis - nowEpochMillis
        if (remainingMillis <= 0L) return 0
        return ceil(remainingMillis / 60_000.0).toInt()
    }
}

@Serializable
enum class FocusMode(val defaultDurationMinutes: Int) {
    SPRINT_15(15),
    POMODORO_25(25),
    DEEP_WORK_50(50),
    CUSTOM(30),
}

@Serializable
data class FocusSessionState(
    val startedAtEpochMillis: Long,
    val endsAtEpochMillis: Long,
    val mode: FocusMode,
    val isPaused: Boolean = false,
    val remainingMillisOnPause: Long? = null,
)

@Serializable
enum class ChatRole {
    USER,
    GATEKEEPER,
}

@Serializable
data class ChatMessage(
    val id: String,
    val role: ChatRole,
    val text: String,
    val timestampEpochMillis: Long,
)

@Serializable
enum class GatekeeperDecisionKind {
    GRANT_PASS,
    HOLD,
    ASK_FOLLOW_UP,
}

@Serializable
data class GatekeeperDecision(
    val kind: GatekeeperDecisionKind,
    val minutes: Int,
    val reply: String,
)

@Serializable
data class CheckInHistoryEntry(
    val id: String,
    val timestampEpochMillis: Long,
    val userReason: String,
    val decision: GatekeeperDecision,
)

@Serializable
data class ImpulseGateState(
    val config: AppRuleConfig = AppRuleConfig(),
    val pendingRuleChange: PendingRuleChange? = null,
    val activePass: ActivePass? = null,
    val activeHold: ActiveHold? = null,
    val focusSession: FocusSessionState? = null,
    val blockedPackages: Set<String> = emptySet(),
    val focusPackages: Set<String> = emptySet(),
    val history: List<CheckInHistoryEntry> = emptyList(),
)
