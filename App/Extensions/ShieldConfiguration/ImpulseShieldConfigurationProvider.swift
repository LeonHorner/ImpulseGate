import Foundation
import ImpulseGateCore
import ManagedSettings
import ManagedSettingsUI
import UIKit

final class ImpulseShieldConfigurationProvider: ShieldConfigurationDataSource {
    private let store = SharedStateStore()

    override func configuration(shielding application: Application) -> ShieldConfiguration {
        makeConfiguration(subject: application.localizedDisplayName)
    }

    override func configuration(
        shielding application: Application,
        in category: ActivityCategory
    ) -> ShieldConfiguration {
        makeConfiguration(
            subject: application.localizedDisplayName ?? category.localizedDisplayName
        )
    }

    override func configuration(shielding webDomain: WebDomain) -> ShieldConfiguration {
        makeConfiguration(subject: webDomain.domain)
    }

    override func configuration(
        shielding webDomain: WebDomain,
        in category: ActivityCategory
    ) -> ShieldConfiguration {
        makeConfiguration(subject: webDomain.domain ?? category.localizedDisplayName)
    }

    private func makeConfiguration(subject: String?) -> ShieldConfiguration {
        let now = Date()
        let snapshot = store.load()
        let gatekeeperName = snapshot.config.gatekeeper.name
        let subjectText = subject ?? "This app"

        let subtitleText: String
        if let hold = snapshot.activeHold, hold.isActive(at: now) {
            let minutes = hold.remainingMinutes(at: now)
            subtitleText =
                "\(gatekeeperName) set a hold on \(subjectText). Try again in \(minutes) min."
        } else if FocusSessionEngine.isActive(snapshot.focusSession, at: now) {
            subtitleText = "\(subjectText) is paused during your Focus Session."
        } else if snapshot.config.bedtime.contains(now) {
            subtitleText = "Bedtime mode is active. Check in with \(gatekeeperName) to continue."
        } else {
            subtitleText =
                "\(subjectText) reached its daily limit. Check in with \(gatekeeperName) for a pass."
        }

        return ShieldConfiguration(
            backgroundBlurStyle: .systemThickMaterial,
            backgroundColor: .systemBackground,
            icon: UIImage(systemName: "shield.lefthalf.filled"),
            title: ShieldConfiguration.Label(
                text: "ImpulseGate",
                color: .label
            ),
            subtitle: ShieldConfiguration.Label(
                text: subtitleText,
                color: .secondaryLabel
            ),
            primaryButtonLabel: ShieldConfiguration.Label(
                text: "Check in with \(gatekeeperName)",
                color: .white
            ),
            primaryButtonBackgroundColor: .systemIndigo,
            secondaryButtonLabel: ShieldConfiguration.Label(
                text: "Stay focused",
                color: .secondaryLabel
            )
        )
    }
}
