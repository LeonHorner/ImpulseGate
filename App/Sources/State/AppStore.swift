import FamilyControls
import Foundation
import ImpulseGateCore
import Observation

public enum AppTab: Hashable {
    case dashboard
    case checkIn
    case focus
    case rules
}

@MainActor
@Observable
public final class AppStore {
    public var selectedTab: AppTab = .dashboard
    public var snapshot: SharedSnapshot
    public var selection: FamilyActivitySelection
    public var focusSelection: FamilyActivitySelection
    public var chatMessages: [ChatMessage] = []
    public var followUpsUsed: Int = 0
    public var isEvaluatingChat: Bool = false
    public var lastErrorMessage: String?
    public var isAuthorized: Bool = false

    private let stateStore: SharedStateStore
    private let aiEngine: any LocalGatekeeperEngine
    private let screenTime: any ScreenTimeControlling
    private let nowProvider: @Sendable () -> Date

    public init(
        stateStore: SharedStateStore = SharedStateStore(),
        aiEngine: any LocalGatekeeperEngine = FoundationModelsGatekeeperEngine(),
        screenTime: (any ScreenTimeControlling)? = nil,
        nowProvider: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.stateStore = stateStore
        self.aiEngine = aiEngine
        let controller = screenTime ?? ScreenTimeController()
        self.screenTime = controller
        self.nowProvider = nowProvider

        let loaded = stateStore.load()
        self.snapshot = loaded
        self.selection = ShieldManager.decodeSelection(from: loaded.selectionData)
        self.focusSelection = ShieldManager.decodeSelection(from: loaded.focusSelectionData)
        self.isAuthorized = controller.isAuthorized
        refreshState()
    }

    public var aiAvailability: GatekeeperAvailability {
        aiEngine.availability()
    }

    public var currentDate: Date {
        nowProvider()
    }

    public var selectedItemCount: Int {
        selection.applicationTokens.count
            + selection.categoryTokens.count
            + selection.webDomainTokens.count
    }

    public var focusSelectedItemCount: Int {
        focusSelection.applicationTokens.count
            + focusSelection.categoryTokens.count
            + focusSelection.webDomainTokens.count
    }

    public func refreshState() {
        let now = nowProvider()
        var current = stateStore.load()

        let resolved = PolicyEngine.resolvePendingChange(
            current: current.config,
            pending: current.pendingRuleChange,
            now: now
        )
        current.config = resolved.config
        current.pendingRuleChange = resolved.pending

        if let pass = current.activePass, !pass.isActive(at: now) {
            current.activePass = nil
        }
        if let hold = current.activeHold, !hold.isActive(at: now) {
            current.activeHold = nil
        }
        if let focus = current.focusSession, !FocusSessionEngine.isActive(focus, at: now) {
            current.focusSession = nil
        }

        if current.pendingCheckInRequestedAt != nil {
            current.pendingCheckInRequestedAt = nil
            selectedTab = .checkIn
        }

        snapshot = current
        selection = ShieldManager.decodeSelection(from: current.selectionData)
        focusSelection = ShieldManager.decodeSelection(from: current.focusSelectionData)
        isAuthorized = screenTime.isAuthorized
        persistAndSync()
    }

    public func requestAuthorization() async {
        do {
            try await screenTime.requestAuthorization()
            await screenTime.requestNotificationPermission()
            isAuthorized = screenTime.isAuthorized
            lastErrorMessage = nil
            persistAndSync()
        } catch {
            lastErrorMessage = error.localizedDescription
        }
    }

    public func updateSelection(_ newSelection: FamilyActivitySelection) {
        selection = newSelection
        snapshot.selectionData = ShieldManager.encodeSelection(newSelection)
        persistAndSync()
    }

    public func updateFocusSelection(_ newSelection: FamilyActivitySelection) {
        focusSelection = newSelection
        snapshot.focusSelectionData = ShieldManager.encodeSelection(newSelection)
        persistAndSync()
    }

    @discardableResult
    public func proposeRuleConfig(_ proposed: AppRuleConfig) -> RuleUpdateOutcome {
        let now = nowProvider()
        let outcome = PolicyEngine.requestRuleUpdate(
            current: snapshot.config,
            proposed: proposed,
            now: now
        )
        switch outcome {
        case .unchanged:
            break
        case .appliedImmediately(let updated):
            snapshot.config = updated
            snapshot.pendingRuleChange = nil
            persistAndSync()
        case .scheduledCoolingOff(_, let pending):
            snapshot.pendingRuleChange = pending
            persistAndSync()
        }
        return outcome
    }

    public func cancelPendingRuleChange() {
        snapshot.pendingRuleChange = nil
        persistAndSync()
    }

    public func activateEmergencyPass(durationMinutes: Int) {
        let now = nowProvider()
        let pass = PolicyEngine.createEmergencyPass(
            durationMinutes: durationMinutes,
            now: now
        )
        snapshot.activePass = pass
        snapshot.activeHold = nil
        persistAndSync()
    }

    public func endActivePassEarly() {
        snapshot.activePass = nil
        persistAndSync()
    }

    public func startFocusSession(mode: FocusMode, customMinutes: Int? = nil) {
        let now = nowProvider()
        snapshot.focusSession = FocusSessionEngine.start(
            mode: mode,
            customMinutes: customMinutes,
            now: now
        )
        persistAndSync()
    }

    public func toggleFocusPause() {
        guard let session = snapshot.focusSession else { return }
        let now = nowProvider()
        snapshot.focusSession =
            session.isPaused
            ? FocusSessionEngine.resume(session, at: now)
            : FocusSessionEngine.pause(session, at: now)
        persistAndSync()
    }

    public func stopFocusSession() {
        snapshot.focusSession = nil
        persistAndSync()
    }

    public func resetCheckInChat() {
        chatMessages = []
        followUpsUsed = 0
        lastErrorMessage = nil
    }

    @discardableResult
    public func submitCheckInMessage(_ text: String, languageCode: String = "en") async -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isEvaluatingChat else { return false }

        let now = nowProvider()
        let userMessage = ChatMessage(role: .user, text: trimmed, timestamp: now)
        chatMessages.append(userMessage)
        isEvaluatingChat = true
        lastErrorMessage = nil
        defer { isEvaluatingChat = false }

        do {
            let rawDecision = try await aiEngine.evaluate(
                messages: chatMessages,
                config: snapshot.config,
                now: now,
                followUpsUsed: followUpsUsed,
                languageCode: languageCode
            )
            let decision = PolicyEngine.enforceGuardrails(
                rawDecision: rawDecision,
                config: snapshot.config,
                now: now,
                followUpsUsed: followUpsUsed,
                activeHold: snapshot.activeHold
            )

            chatMessages.append(
                ChatMessage(role: .gatekeeper, text: decision.reply, timestamp: now)
            )

            switch decision.kind {
            case .askFollowUp:
                followUpsUsed += 1
            case .grantPass:
                snapshot.activePass = ActivePass(
                    grantedAt: now,
                    expiresAt: now.addingTimeInterval(TimeInterval(decision.minutes * 60)),
                    reason: trimmed,
                    isEmergency: false
                )
                snapshot.activeHold = nil
                appendHistory(reason: trimmed, decision: decision, now: now)
                persistAndSync()
            case .hold:
                snapshot.activeHold = ActiveHold(
                    startedAt: now,
                    expiresAt: now.addingTimeInterval(TimeInterval(decision.minutes * 60)),
                    reason: trimmed
                )
                appendHistory(reason: trimmed, decision: decision, now: now)
                persistAndSync()
            }
            return true
        } catch {
            chatMessages.removeAll { $0.id == userMessage.id }
            lastErrorMessage = error.localizedDescription
            return false
        }
    }

    public func handleDeepLink(_ url: URL) {
        guard url.scheme == "impulsegate" else { return }
        if url.host == "checkin" {
            selectedTab = .checkIn
        }
    }

    private func appendHistory(reason: String, decision: GatekeeperDecision, now: Date) {
        let entry = CheckInHistoryEntry(
            timestamp: now,
            userReason: reason,
            decision: decision
        )
        snapshot.history.insert(entry, at: 0)
        if snapshot.history.count > 50 {
            snapshot.history = Array(snapshot.history.prefix(50))
        }
    }

    private func persistAndSync() {
        stateStore.save(snapshot)
        screenTime.syncSchedules(snapshot: snapshot, now: nowProvider())
    }
}
