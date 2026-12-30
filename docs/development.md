# Development

## Requirements

- **macOS** with **Xcode 26+** and **XcodeGen** (`brew install xcodegen`)
- An **Apple Developer account** with the `Family Controls` capability to sign and install on a physical iPhone (Screen Time shielding and on-device `FoundationModels` require real hardware for full verification)

## Generating & building the iOS project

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
| `docs/` | [Architecture & decisions](architecture.md), [privacy policy](privacy.md) |

## Local checks

- Domain package (`Core/`):
  ```sh
  cd Core && swift build -Xswiftc -warnings-as-errors && swift test
  ```
- Formatting:
  ```sh
  swift format lint --strict --parallel --recursive Core App
  ```
- Agent skill pointers:
  ```sh
  node .agents/sync-skills.mjs --check
  ```
