package at.leonhorner.impulsegate.core

object FocusSessionEngine {
    fun start(
        mode: FocusMode,
        customMinutes: Int? = null,
        nowEpochMillis: Long,
    ): FocusSessionState {
        val rawMinutes =
            if (mode == FocusMode.CUSTOM) {
                customMinutes ?: mode.defaultDurationMinutes
            } else {
                mode.defaultDurationMinutes
            }
        val clampedMinutes = rawMinutes.coerceIn(1, 240)
        return FocusSessionState(
            startedAtEpochMillis = nowEpochMillis,
            endsAtEpochMillis = nowEpochMillis + clampedMinutes * 60_000L,
            mode = mode,
            isPaused = false,
            remainingMillisOnPause = null,
        )
    }

    fun remainingMillis(session: FocusSessionState, nowEpochMillis: Long): Long {
        if (session.isPaused) {
            return (session.remainingMillisOnPause ?: 0L).coerceAtLeast(0L)
        }
        return (session.endsAtEpochMillis - nowEpochMillis).coerceAtLeast(0L)
    }

    fun isActive(session: FocusSessionState?, nowEpochMillis: Long): Boolean {
        if (session == null) return false
        return remainingMillis(session, nowEpochMillis) > 0L
    }

    fun pause(session: FocusSessionState, nowEpochMillis: Long): FocusSessionState {
        if (session.isPaused) return session
        return session.copy(
            isPaused = true,
            remainingMillisOnPause = remainingMillis(session, nowEpochMillis),
        )
    }

    fun resume(session: FocusSessionState, nowEpochMillis: Long): FocusSessionState {
        if (!session.isPaused) return session
        val remaining = (session.remainingMillisOnPause ?: 0L).coerceAtLeast(0L)
        return session.copy(
            isPaused = false,
            endsAtEpochMillis = nowEpochMillis + remaining,
            remainingMillisOnPause = null,
        )
    }
}
