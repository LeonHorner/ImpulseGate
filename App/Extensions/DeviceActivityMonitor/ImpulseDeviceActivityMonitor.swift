import DeviceActivity
import Foundation
import ImpulseGateCore

final class ImpulseDeviceActivityMonitor: DeviceActivityMonitor {
    private let store = SharedStateStore()

    override func intervalDidStart(for activity: DeviceActivityName) {
        let now = Date()
        var snapshot = store.load()
        if activity == .dailyLimits {
            snapshot.dailyLimitReachedDate = nil
            store.save(snapshot)
        }
        ShieldManager.reconcile(snapshot: snapshot, now: now)
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        let now = Date()
        var snapshot = store.load()
        if activity == .activePass {
            snapshot.activePass = nil
            store.save(snapshot)
        } else if activity == .focusSession {
            snapshot.focusSession = nil
            store.save(snapshot)
        }
        ShieldManager.reconcile(snapshot: snapshot, now: now)
    }

    override func eventDidReachThreshold(
        _ event: DeviceActivityEvent.Name,
        activity: DeviceActivityName
    ) {
        guard event == .dailyLimitReached, activity == .dailyLimits else { return }
        let now = Date()
        var snapshot = store.load()
        snapshot.dailyLimitReachedDate = now
        store.save(snapshot)
        ShieldManager.reconcile(snapshot: snapshot, now: now)
    }
}
