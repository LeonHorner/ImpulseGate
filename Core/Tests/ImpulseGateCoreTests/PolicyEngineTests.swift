import Foundation
import ImpulseGateCore
import Testing

@Suite("PolicyEngine")
struct PolicyEngineTests {
    private static var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    private static func date(hour: Int, minute: Int, day: Int = 10) -> Date {
        let components = DateComponents(
            calendar: utcCalendar,
            timeZone: TimeZone(secondsFromGMT: 0),
            year: 2026,
            month: 12,
            day: day,
            hour: hour,
            minute: minute
        )
        return components.date!
    }

    @Test("Overnight bedtime contains late night and early morning")
    func overnightBedtimeContainment() {
        let rule = BedtimeRule(
            isEnabled: true,
            start: TimeOfDay(hour: 22, minute: 30),
            end: TimeOfDay(hour: 7, minute: 0)
        )
        #expect(rule.contains(Self.date(hour: 23, minute: 15), calendar: Self.utcCalendar))
        #expect(rule.contains(Self.date(hour: 6, minute: 59), calendar: Self.utcCalendar))
        #expect(!rule.contains(Self.date(hour: 7, minute: 0), calendar: Self.utcCalendar))
        #expect(!rule.contains(Self.date(hour: 14, minute: 0), calendar: Self.utcCalendar))
        #expect(rule.durationMinutes == 510)
    }

    @Test("Tightening rules applies immediately")
    func tighteningAppliesImmediately() {
        let now = Self.date(hour: 12, minute: 0)
        let current = AppRuleConfig(
            dailyLimitMinutes: 45,
            gatekeeper: GatekeeperProfile(
                name: "Atlas",
                personality: .direct,
                strictness: .mindful
            ),
            protection: ProtectionSettings(
                denyAppRemoval: false,
                requireAutomaticDateAndTime: false
            )
        )
        let proposed = AppRuleConfig(
            dailyLimitMinutes: 20,
            gatekeeper: GatekeeperProfile(name: "Nova", personality: .humorous, strictness: .firm),
            protection: ProtectionSettings(denyAppRemoval: true, requireAutomaticDateAndTime: true)
        )

        let outcome = PolicyEngine.requestRuleUpdate(
            current: current,
            proposed: proposed,
            now: now
        )
        #expect(outcome == .appliedImmediately(proposed))
    }

    @Test("Lowering strictness triggers 24-hour cooling-off")
    func loweringStrictnessSchedulesCoolingOff() {
        let now = Self.date(hour: 12, minute: 0)
        let current = AppRuleConfig(
            gatekeeper: GatekeeperProfile(strictness: .firm)
        )
        var proposed = current
        proposed.gatekeeper.strictness = .balanced

        let outcome = PolicyEngine.requestRuleUpdate(
            current: current,
            proposed: proposed,
            now: now
        )
        let expectedPending = PendingRuleChange(
            proposed: proposed,
            requestedAt: now,
            effectiveAt: now.addingTimeInterval(PolicyEngine.defaultCoolingOffDuration)
        )
        #expect(outcome == .scheduledCoolingOff(current: current, pending: expectedPending))
    }

    @Test("Disabling uninstall protection triggers cooling-off")
    func disablingUninstallProtectionSchedulesCoolingOff() {
        let now = Self.date(hour: 12, minute: 0)
        let current = AppRuleConfig(
            protection: ProtectionSettings(denyAppRemoval: true, requireAutomaticDateAndTime: true)
        )
        var proposed = current
        proposed.protection.denyAppRemoval = false

        #expect(PolicyEngine.isLoosening(from: current, to: proposed))
        let outcome = PolicyEngine.requestRuleUpdate(
            current: current,
            proposed: proposed,
            now: now
        )
        if case .scheduledCoolingOff(let kept, let pending) = outcome {
            #expect(kept == current)
            #expect(pending.proposed == proposed)
        } else {
            Issue.record("Expected cooling-off when disabling uninstall protection")
        }
    }

    @Test("Pending change activates once cooling-off expires")
    func pendingChangeResolvesAfterDelay() {
        let now = Self.date(hour: 12, minute: 0, day: 10)
        let current = AppRuleConfig(dailyLimitMinutes: 20)
        var proposed = current
        proposed.dailyLimitMinutes = 60

        let pending = PendingRuleChange(
            proposed: proposed,
            requestedAt: now,
            effectiveAt: now.addingTimeInterval(24 * 3600)
        )

        let before = PolicyEngine.resolvePendingChange(
            current: current,
            pending: pending,
            now: now.addingTimeInterval(23 * 3600)
        )
        #expect(before.config == current)
        #expect(before.pending == pending)

        let after = PolicyEngine.resolvePendingChange(
            current: current,
            pending: pending,
            now: now.addingTimeInterval(24 * 3600)
        )
        #expect(after.config == proposed)
        #expect(after.pending == nil)
    }

    @Test("Guardrails clamp pass duration and enforce bedtime fortress block")
    func guardrailsClampAndEnforceBedtime() {
        let config = AppRuleConfig(
            bedtime: BedtimeRule(
                isEnabled: true,
                start: TimeOfDay(hour: 22, minute: 0),
                end: TimeOfDay(hour: 7, minute: 0)
            ),
            gatekeeper: GatekeeperProfile(strictness: .fortress)
        )

        let daytime = PolicyEngine.enforceGuardrails(
            rawDecision: GatekeeperDecision(kind: .grantPass, minutes: 45, reply: "Okay"),
            config: config,
            now: Self.date(hour: 14, minute: 0),
            followUpsUsed: 0,
            activeHold: nil,
            calendar: Self.utcCalendar
        )
        #expect(daytime.kind == .grantPass)
        #expect(daytime.minutes == 5)

        let nighttime = PolicyEngine.enforceGuardrails(
            rawDecision: GatekeeperDecision(kind: .grantPass, minutes: 10, reply: "Sleep first"),
            config: config,
            now: Self.date(hour: 23, minute: 30),
            followUpsUsed: 0,
            activeHold: nil,
            calendar: Self.utcCalendar
        )
        #expect(nighttime.kind == .hold)
        #expect(nighttime.minutes == 30)
    }

    @Test("Guardrails convert excessive follow-ups into hold")
    func guardrailsLimitFollowUps() {
        let config = AppRuleConfig(gatekeeper: GatekeeperProfile(strictness: .balanced))
        let decision = PolicyEngine.enforceGuardrails(
            rawDecision: GatekeeperDecision(kind: .askFollowUp, minutes: 0, reply: "Why?"),
            config: config,
            now: Self.date(hour: 15, minute: 0),
            followUpsUsed: 2,
            activeHold: nil,
            calendar: Self.utcCalendar
        )
        #expect(decision.kind == .hold)
        #expect(decision.minutes == 15)
    }

    @Test("Emergency pass clamps duration to 30m-24h")
    func emergencyPassClamping() {
        let now = Self.date(hour: 10, minute: 0)
        let shortPass = PolicyEngine.createEmergencyPass(durationMinutes: 5, now: now)
        #expect(shortPass.expiresAt == now.addingTimeInterval(30 * 60))
        #expect(shortPass.isEmergency)

        let longPass = PolicyEngine.createEmergencyPass(durationMinutes: 5000, now: now)
        #expect(longPass.expiresAt == now.addingTimeInterval(1440 * 60))
    }

    @Test("Prompt builder includes custom name, language, goal, alternatives, and strictness")
    func promptBuilderOutput() {
        let config = AppRuleConfig(
            gatekeeper: GatekeeperProfile(
                name: "Klara",
                personality: .humorous,
                strictness: .firm,
                personalGoal: "Read more before sleep",
                suggestedAlternatives: ["Read 10 pages", "Drink a glass of water"]
            )
        )
        let prompt = GatekeeperPromptBuilder.systemInstructions(
            config: config,
            now: Self.date(hour: 16, minute: 5),
            followUpsUsed: 1,
            languageCode: "de",
            calendar: Self.utcCalendar
        )
        #expect(prompt.contains("Klara"))
        #expect(prompt.contains("Respond in German."))
        #expect(prompt.contains("Strictness level: 4 of 5."))
        #expect(prompt.contains("Remaining follow-up questions allowed: 1."))
        #expect(prompt.contains("User's personal goal: Read more before sleep"))
        #expect(prompt.contains("Read 10 pages; Drink a glass of water"))

        let base = AppRuleConfig(gatekeeper: GatekeeperProfile(strictness: .firm))
        #expect(!PolicyEngine.isLoosening(from: base, to: config))
    }

    @Test("Focus session supports start, pause, resume, and expiry")
    func focusSessionLifecycle() {
        let start = Self.date(hour: 9, minute: 0)
        let session = FocusSessionEngine.start(mode: .pomodoro25, now: start)
        #expect(FocusSessionEngine.isActive(session, at: start))
        #expect(FocusSessionEngine.remainingSeconds(for: session, at: start) == 1500)

        let paused = FocusSessionEngine.pause(session, at: start.addingTimeInterval(600))
        #expect(paused.isPaused)
        #expect(
            FocusSessionEngine.remainingSeconds(
                for: paused,
                at: start.addingTimeInterval(1200)
            ) == 900
        )

        let resumed = FocusSessionEngine.resume(paused, at: start.addingTimeInterval(1200))
        #expect(!resumed.isPaused)
        #expect(
            FocusSessionEngine.remainingSeconds(
                for: resumed,
                at: start.addingTimeInterval(1500)
            ) == 600
        )
        #expect(!FocusSessionEngine.isActive(resumed, at: start.addingTimeInterval(2200)))
    }

    @Test("Pending change stays pending one second before effectiveAt and activates at boundary")
    func pendingChangeExactSecondBoundary() {
        let start = Self.date(hour: 12, minute: 0, day: 10)
        let current = AppRuleConfig(dailyLimitMinutes: 20)
        var proposed = current
        proposed.dailyLimitMinutes = 45
        let effectiveAt = start.addingTimeInterval(24 * 3600)
        let pending = PendingRuleChange(
            proposed: proposed,
            requestedAt: start,
            effectiveAt: effectiveAt
        )

        let oneSecondBefore = PolicyEngine.resolvePendingChange(
            current: current,
            pending: pending,
            now: effectiveAt.addingTimeInterval(-1)
        )
        #expect(oneSecondBefore.config == current)
        #expect(oneSecondBefore.pending == pending)

        let atBoundary = PolicyEngine.resolvePendingChange(
            current: current,
            pending: pending,
            now: effectiveAt
        )
        #expect(atBoundary.config == proposed)
        #expect(atBoundary.pending == nil)
    }

    @Test("Active hold overrides any AI grantPass decision until hold expires")
    func activeHoldOverridesPassDecision() {
        let now = Self.date(hour: 14, minute: 0)
        let config = AppRuleConfig(gatekeeper: GatekeeperProfile(strictness: .relaxed))
        let hold = ActiveHold(
            startedAt: now.addingTimeInterval(-5 * 60),
            expiresAt: now.addingTimeInterval(7 * 60),
            reason: "Cooldown"
        )

        let decision = PolicyEngine.enforceGuardrails(
            rawDecision: GatekeeperDecision(kind: .grantPass, minutes: 20, reply: "Wait"),
            config: config,
            now: now,
            followUpsUsed: 0,
            activeHold: hold,
            calendar: Self.utcCalendar
        )
        #expect(decision.kind == .hold)
        #expect(decision.minutes == 7)
    }

    @Test("Model clamping handles invalid TimeOfDay, daily limits, and equal bedtime bounds")
    func modelBoundaryClamping() {
        let lowTime = TimeOfDay(hour: -5, minute: -10)
        #expect(lowTime == TimeOfDay(hour: 0, minute: 0))
        let highTime = TimeOfDay(hour: 29, minute: 99)
        #expect(highTime == TimeOfDay(hour: 23, minute: 59))

        let lowConfig = AppRuleConfig(dailyLimitMinutes: 0)
        #expect(lowConfig.dailyLimitMinutes == 1)
        let highConfig = AppRuleConfig(dailyLimitMinutes: 9999)
        #expect(highConfig.dailyLimitMinutes == 720)

        let equalBedtime = BedtimeRule(
            isEnabled: true,
            start: TimeOfDay(hour: 22, minute: 0),
            end: TimeOfDay(hour: 22, minute: 0)
        )
        #expect(equalBedtime.durationMinutes == 0)
        #expect(!equalBedtime.contains(Self.date(hour: 22, minute: 0), calendar: Self.utcCalendar))
    }
}
