# ImpulseGate — Usability Review Context

## How to run

- Generate project on macOS: `xcodegen generate --spec App/project.yml`
- Run on iOS Simulator (Xcode 26+) for UI/layout/Dynamic Type checks in English and German, light and dark mode.
- Check both standard iPhone size and Accessibility Large Text (`accessibilityExtraExtraLarge`).

## Limitations on Simulator

- `FamilyControls` app picker tokens, live Shield Extensions, and Apple Intelligence `FoundationModels` responses require a signed build on a physical iPhone (iOS 26/27). State this explicitly in review reports.
