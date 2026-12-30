import Foundation

public enum FocusSessionEngine {
    public static func start(
        mode: FocusMode,
        customMinutes: Int? = nil,
        now: Date
    ) -> FocusSessionState {
        let rawMinutes =
            mode == .custom
            ? (customMinutes ?? mode.defaultDurationMinutes)
            : mode.defaultDurationMinutes
        let clampedMinutes = min(max(rawMinutes, 1), 240)
        return FocusSessionState(
            startedAt: now,
            endsAt: now.addingTimeInterval(TimeInterval(clampedMinutes * 60)),
            mode: mode,
            isPaused: false,
            remainingSecondsOnPause: nil
        )
    }

    public static func remainingSeconds(
        for session: FocusSessionState,
        at now: Date
    ) -> TimeInterval {
        if session.isPaused {
            return max(0, session.remainingSecondsOnPause ?? 0)
        }
        return max(0, session.endsAt.timeIntervalSince(now))
    }

    public static func isActive(_ session: FocusSessionState?, at now: Date) -> Bool {
        guard let session else { return false }
        return remainingSeconds(for: session, at: now) > 0
    }

    public static func pause(
        _ session: FocusSessionState,
        at now: Date
    ) -> FocusSessionState {
        guard !session.isPaused else { return session }
        let remaining = remainingSeconds(for: session, at: now)
        var updated = session
        updated.isPaused = true
        updated.remainingSecondsOnPause = remaining
        return updated
    }

    public static func resume(
        _ session: FocusSessionState,
        at now: Date
    ) -> FocusSessionState {
        guard session.isPaused else { return session }
        let remaining = max(0, session.remainingSecondsOnPause ?? 0)
        var updated = session
        updated.isPaused = false
        updated.endsAt = now.addingTimeInterval(remaining)
        updated.remainingSecondsOnPause = nil
        return updated
    }
}
