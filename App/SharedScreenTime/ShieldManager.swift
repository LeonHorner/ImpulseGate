import FamilyControls
import Foundation
import ImpulseGateCore
import ManagedSettings

public enum ShieldManager {
    public static func decodeSelection(from data: Data?) -> FamilyActivitySelection {
        guard let data else { return FamilyActivitySelection() }
        return (try? PropertyListDecoder().decode(FamilyActivitySelection.self, from: data))
            ?? FamilyActivitySelection()
    }

    public static func encodeSelection(_ selection: FamilyActivitySelection) -> Data? {
        try? PropertyListEncoder().encode(selection)
    }

    public static func reconcile(
        snapshot: SharedSnapshot,
        now: Date,
        calendar: Calendar = .current
    ) {
        let selection = decodeSelection(from: snapshot.selectionData)
        let focusSelection = decodeSelection(from: snapshot.focusSelectionData)

        let hasActivePass = snapshot.activePass?.isActive(at: now) ?? false
        let hasEmergencyPass = hasActivePass && (snapshot.activePass?.isEmergency ?? false)
        let reachedLimitToday: Bool
        if let reachedDate = snapshot.dailyLimitReachedDate {
            reachedLimitToday = calendar.isDate(reachedDate, inSameDayAs: now)
        } else {
            reachedLimitToday = false
        }

        let inBedtime = snapshot.config.bedtime.contains(now, calendar: calendar)
        let inFocus =
            FocusSessionEngine.isActive(snapshot.focusSession, at: now)
            && !(snapshot.focusSession?.isPaused ?? false)

        let limitsStore = ManagedSettingsStore(named: .limits)
        if reachedLimitToday && !hasActivePass {
            applyShield(selection: selection, to: limitsStore)
        } else {
            limitsStore.clearAllSettings()
        }

        let bedtimeStore = ManagedSettingsStore(named: .bedtime)
        if inBedtime && !hasActivePass {
            applyShield(selection: selection, to: bedtimeStore)
        } else {
            bedtimeStore.clearAllSettings()
        }

        let focusStore = ManagedSettingsStore(named: .focus)
        if inFocus && !hasEmergencyPass {
            let effectiveFocusSelection =
                focusSelection.applicationTokens.isEmpty && focusSelection.categoryTokens.isEmpty
                ? selection
                : focusSelection
            applyShield(selection: effectiveFocusSelection, to: focusStore)
        } else {
            focusStore.clearAllSettings()
        }

        // Protection store is intentionally independent of AI and emergency passes.
        let protectionStore = ManagedSettingsStore(named: .protection)
        protectionStore.application.denyAppRemoval = snapshot.config.protection.denyAppRemoval
        protectionStore.dateAndTime.requireAutomaticDateAndTime =
            snapshot.config.protection.requireAutomaticDateAndTime
    }

    private static func applyShield(
        selection: FamilyActivitySelection,
        to store: ManagedSettingsStore
    ) {
        store.shield.applications =
            selection.applicationTokens.isEmpty ? nil : selection.applicationTokens
        store.shield.applicationCategories =
            selection.categoryTokens.isEmpty
            ? nil
            : .specific(selection.categoryTokens)
        store.shield.webDomains =
            selection.webDomainTokens.isEmpty ? nil : selection.webDomainTokens
    }
}
