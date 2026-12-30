# Development

## iOS (macOS)

- **Requirements:** macOS with Xcode 26+, XcodeGen (`brew install xcodegen`), and an Apple Developer account with the `Family Controls` capability to sign and install on a physical iPhone.
- **Generate & build:**
  ```sh
  xcodegen generate --spec App/project.yml
  open App/ImpulseGate.xcodeproj
  ```
  Select your Apple Developer Team on `ImpulseGate` and its three extensions (`ShieldConfigurationExtension`, `ShieldActionExtension`, `DeviceActivityMonitorExtension`).

## Android (Linux, macOS, Windows)

- **Requirements:** JDK 21 and Android SDK (API 35 / compileSdk 37).
- **Format, test, lint, and build APK:**
  ```sh
  cd Android
  ./gradlew --no-daemon spotlessCheck :core:test :app:testDebugUnitTest
  ./gradlew --no-daemon :app:lintDebug :app:assembleDebug
  ```

## Repository layout

| Path | Content |
| --- | --- |
| `Core/` | Swift package (`ImpulseGateCore`): policy engine, cooling-off logic, prompt builder, guardrails, focus engine, and unit tests |
| `App/` | Native SwiftUI iOS app, `SharedScreenTime`, Screen Time extensions, and `project.yml` (XcodeGen) |
| `Android/` | Native Android app (Kotlin, Jetpack Compose, ML Kit GenAI Prompt / Gemini Nano, Accessibility & Device Admin services) and Kotlin `:core` module |
| `docs/` | [Architecture & decisions](architecture.md), [privacy policy](privacy.md) |

## Local checks

- Swift Core: `cd Core && swift build -Xswiftc -warnings-as-errors && swift test`
- Swift Format: `swift format lint --strict --parallel --recursive Core App`
- Android: `cd Android && ./gradlew --no-daemon spotlessCheck :core:test :app:testDebugUnitTest :app:lintDebug :app:assembleDebug`
- Agent skill pointers: `node .agents/sync-skills.mjs --check`
