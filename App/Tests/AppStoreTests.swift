import Foundation
import ImpulseGateCore
import Testing

@testable import ImpulseGate

private struct StubGatekeeperEngine: LocalGatekeeperEngine {
    let decision: GatekeeperDecision

    func availability() -> GatekeeperAvailability {
        .available
    }

    func evaluate(
        messages: [ChatMessage],
        config: AppRuleConfig,
        now: Date,
        followUpsUsed: Int,
        languageCode: String
    ) async throws -> GatekeeperDecision {
        decision
    }
}

@MainActor
private final class StubScreenTimeController: ScreenTimeControlling {
    var isAuthorized: Bool = true
    var syncCount: Int = 0

    func requestAuthorization() async throws {}
    func requestNotificationPermission() async {}

    func syncSchedules(snapshot: SharedSnapshot, now: Date) {
        syncCount += 1
    }
}

@Suite("AppStore")
@MainActor
struct AppStoreTests {
    private static func makeTempStoreURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("impulsegate-test-\(UUID().uuidString).json")
    }

    @Test("Check-in grants clamped pass and records history")
    func checkInGrantsClampedPass() async {
        let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)
        let stateStore = SharedStateStore(fileURL: Self.makeTempStoreURL())
        let ai = StubGatekeeperEngine(
            decision: GatekeeperDecision(
                kind: .grantPass,
                minutes: 90,
                reply: "Take a short pass."
            )
        )
        let screenTime = StubScreenTimeController()
        let store = AppStore(
            stateStore: stateStore,
            aiEngine: ai,
            screenTime: screenTime,
            nowProvider: { fixedNow }
        )

        await store.submitCheckInMessage("Need to reply to a message")

        #expect(store.snapshot.activePass != nil)
        #expect(store.snapshot.activePass?.isEmergency == false)
        // Default strictness is .balanced (max 15m daytime, 5m bedtime)
        let duration = store.snapshot.activePass!.expiresAt.timeIntervalSince(fixedNow)
        #expect(duration <= 15 * 60)
        #expect(store.snapshot.history.count == 1)
        #expect(store.chatMessages.count == 2)
    }

    @Test("Loosening strictness schedules cooling-off without changing active config")
    func looseningStrictnessSchedulesCoolingOff() {
        let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)
        let stateStore = SharedStateStore(fileURL: Self.makeTempStoreURL())
        let ai = StubGatekeeperEngine(
            decision: GatekeeperDecision(kind: .hold, minutes: 15, reply: "Hold")
        )
        let store = AppStore(
            stateStore: stateStore,
            aiEngine: ai,
            screenTime: StubScreenTimeController(),
            nowProvider: { fixedNow }
        )

        var proposed = store.snapshot.config
        proposed.gatekeeper.strictness = .relaxed
        let outcome = store.proposeRuleConfig(proposed)

        if case .scheduledCoolingOff = outcome {
            #expect(store.snapshot.config.gatekeeper.strictness == .balanced)
            #expect(store.snapshot.pendingRuleChange != nil)
        } else {
            Issue.record("Expected cooling-off outcome")
        }
    }

    @Test("Emergency pass unlocks without changing tamper protection")
    func emergencyPassPreservesProtection() {
        let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)
        let stateStore = SharedStateStore(fileURL: Self.makeTempStoreURL())
        let ai = StubGatekeeperEngine(
            decision: GatekeeperDecision(kind: .hold, minutes: 15, reply: "Hold")
        )
        let store = AppStore(
            stateStore: stateStore,
            aiEngine: ai,
            screenTime: StubScreenTimeController(),
            nowProvider: { fixedNow }
        )

        store.activateEmergencyPass(durationMinutes: 60)

        #expect(store.snapshot.activePass?.isEmergency == true)
        #expect(store.snapshot.config.protection.denyAppRemoval == true)
        #expect(store.snapshot.config.protection.requireAutomaticDateAndTime == true)
    }

    @Test("Failed check-in returns false, sets error, and keeps chat history clean")
    func failedCheckInPreservesCleanChat() async {
        struct FailingEngine: LocalGatekeeperEngine {
            enum Failure: Error { case unavailable }
            func availability() -> GatekeeperAvailability { .available }
            func evaluate(
                messages: [ChatMessage],
                config: AppRuleConfig,
                now: Date,
                followUpsUsed: Int,
                languageCode: String
            ) async throws -> GatekeeperDecision {
                throw Failure.unavailable
            }
        }

        let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)
        let store = AppStore(
            stateStore: SharedStateStore(fileURL: Self.makeTempStoreURL()),
            aiEngine: FailingEngine(),
            screenTime: StubScreenTimeController(),
            nowProvider: { fixedNow }
        )

        let succeeded = await store.submitCheckInMessage("Need to check calendar")

        #expect(!succeeded)
        #expect(store.chatMessages.isEmpty)
        #expect(store.lastErrorMessage != nil)
    }

    @Test("Deep link routes directly to Check-In tab")
    func deepLinkRoutesToCheckIn() {
        let store = AppStore(
            stateStore: SharedStateStore(fileURL: Self.makeTempStoreURL()),
            aiEngine: StubGatekeeperEngine(
                decision: GatekeeperDecision(kind: .hold, minutes: 15, reply: "Hold")
            ),
            screenTime: StubScreenTimeController()
        )
        store.selectedTab = .dashboard
        store.handleDeepLink(URL(string: "impulsegate://checkin")!)
        #expect(store.selectedTab == .checkIn)
    }
}
