# ImpulseGate — Testing Context

## Test levels & commands

- **Core unit tests (Linux & macOS):** `cd Core && swift build -Xswiftc -warnings-as-errors && swift test`
- **Formatting:** `swift format lint --strict --parallel --recursive Core App`
- **App unit tests (macOS iOS Simulator):** `xcodegen generate --spec App/project.yml` then `xcodebuild -project App/ImpulseGate.xcodeproj -scheme ImpulseGate -destination "id=$SIM_UDID" CODE_SIGNING_ALLOWED=NO build-for-testing` and `test-without-building`.

## Boundaries to always cover

- Strictness levels 1–5 (especially level 5 bedtime pass = 0 min -> hold).
- Asymmetric rule updates: tightening applies immediately; loosening waits 24 hours (`effectiveAt - 1s` vs `effectiveAt`).
- Overnight and daytime bedtime windows, plus equal start/end edge case.
- Emergency pass clamping (`30...1440` min) and non-interference with tamper protection (`denyAppRemoval`, `requireAutomaticDateAndTime`).
- Always inject `() -> Date` and fixed `Calendar` in UTC.
