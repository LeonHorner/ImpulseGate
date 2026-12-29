# Contributing

Contributions are welcome. Please follow the rules in [AGENTS.md](AGENTS.md).

## Local checks

- Domain package (`Core/`):
  ```sh
  cd Core && swift build -Xswiftc -warnings-as-errors && swift test
  ```
- Formatting:
  ```sh
  swift format lint --strict --parallel --recursive Core App
  ```
- iOS app (macOS with Xcode 26+ and XcodeGen):
  ```sh
  xcodegen generate --spec App/project.yml
  ```
  Then open `App/ImpulseGate.xcodeproj`, select your Apple Developer Team for the app and all three extensions, and build to an iPhone.
