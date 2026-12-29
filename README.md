# ImpulseGate

A native iOS Screen Time app that puts a 100% on-device AI gatekeeper in front of distracting apps. No account, no server, no telemetry: your rules, chats, and blocking state stay on your iPhone.

## What it does

- **App limits & blocking.** Pick apps and categories via Apple's native Screen Time APIs (`FamilyControls`, `ManagedSettings`, `DeviceActivity`) and set daily limits plus a bedtime window.
- **On-device AI gatekeeper.** When a blocked app is shielded, request a short check-in powered by Apple's `FoundationModels` framework. Depending on your reason, the time of day, bedtime rules, and your strictness level (1–5), the gatekeeper grants a time-limited **Pass**, enforces a **Hold (Cooldown)**, or asks a brief **Follow-up** question.
- **Personalized gatekeeper.** Give your gatekeeper a custom name, pick a personality (*Gentle*, *Direct*, or *Humorous*), and choose strictness from 1 to 5.
- **Friction against loosening rules.** Tightening rules takes effect immediately. Loosening them (lowering strictness, raising daily limits, loosening bedtime, or disabling uninstall protection) requires a 24-hour cooling-off period.
- **Uninstall & clock-tamper protection.** Optional `denyAppRemoval` and `requireAutomaticDateAndTime` protections via `ManagedSettings`.
- **Emergency Pass.** Immediate unlock for a chosen duration (30 minutes to 24 hours) without AI negotiation, while keeping uninstall protection intact.
- **Focus Sessions.** Distraction-free timer / Pomodoro sessions backed by a dedicated `ManagedSettingsStore` so focus blocks never overwrite your daily limit state.
- **English and German** via String Catalogs.

## Requirements

- **iOS 26.0 or later** (built for iOS 26 / iOS 27 with Apple Intelligence enabled for on-device `FoundationModels`).
- **Xcode 26+**, **XcodeGen**, and an **Apple Developer account** with the `Family Controls` capability to sign and install on a physical iPhone.

## Building on macOS

```sh
brew install xcodegen
xcodegen generate --spec App/project.yml
open App/ImpulseGate.xcodeproj
```

Select your Apple Developer Team on `ImpulseGate` and its three extensions (`ShieldConfigurationExtension`, `ShieldActionExtension`, `DeviceActivityMonitorExtension`), ensure the shared App Group (`group.at.leonhorner.impulsegate`) and `Family Controls` capability are enabled, and run on your iPhone.

## Repository layout

| Path | Content |
| --- | --- |
| `Core/` | Platform-independent Swift package (`ImpulseGateCore`): policy engine, cooling-off logic, prompt builder, decision guardrails, focus session state machine, and deterministic unit tests |
| `App/` | Native SwiftUI iOS app, `SharedScreenTime` App Group store, Screen Time extensions, and `project.yml` (XcodeGen) |
| `docs/` | [Architecture & decisions](docs/architecture.md), [privacy policy](docs/privacy.md) |

## License

[GNU Affero General Public License v3.0](LICENSE).
