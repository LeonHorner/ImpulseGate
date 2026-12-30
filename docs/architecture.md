# Architecture & Decisions

## Overview

ImpulseGate separates platform-independent domain logic (`Core/`, Swift Package) from iOS UI, Screen Time APIs, and Apple's `FoundationModels` runtime (`App/`, generated via `App/project.yml`).

```text
+-------------------------------------------------------------------+
| Main App (SwiftUI + FoundationModels + FamilyControls)            |
|   - Onboarding, Rules, Gatekeeper Chat, Focus, Emergency Pass     |
|   - Calls ImpulseGateCore for all policy & cooling-off decisions  |
+-----------------------------+-------------------------------------+
                              |
                App Group JSON Store (SharedScreenTime)
                  group.at.leonhorner.impulsegate
                              |
     +------------------------+------------------------+
     |                        |                        |
ShieldConfiguration     ShieldAction        DeviceActivityMonitor
(reads block reason &   (writes pending     (re-applies shields on
 cooldown to render      check-in request &  threshold, bedtime,
 custom shield UI)       fires local notif)  pass/focus expiry)
```

### Additive `ManagedSettingsStore` isolation

Three named stores keep independent blocking modes cleanly separated:
- `limits`: daily usage limit shields (paused during an active AI pass or emergency pass).
- `bedtime`: bedtime window shields (paused during an active emergency pass).
- `focus`: distraction-free focus / Pomodoro session shields.
- `protection`: `application.denyAppRemoval` and `dateAndTime.requireAutomaticDateAndTime` (never cleared by an emergency pass).

## Decisions

### 2026-12-29: On-device `FoundationModels` only (iOS 26.0+)
- **Context:** The app targets iOS 26+ / iOS 27 devices with Apple Intelligence.
- **Decision:** Use Apple's built-in `FoundationModels` framework exclusively without external LLM packages or model downloads.
- **Rationale:** Zero external runtime dependencies, fast CI builds on `macos-26`, no gigabyte model downloads, and full on-device privacy. When Apple Intelligence is unavailable, the UI reports availability clearly while keeping Focus Sessions and Emergency Pass functional.

### 2026-12-29: Asymmetric 24-hour cooling-off for loosening rules
- **Context:** Allowing instant strictness reduction undermines self-control at the moment of impulse.
- **Decision:** Tightening any rule takes effect immediately; loosening strictness, raising limits, loosening bedtime, or disabling uninstall protection schedules a pending change with a 24-hour cooling-off window (cancellable at any time).
- **Rationale:** Preserves user autonomy while eliminating impulsive bypasses.

### 2026-12-29: Lightweight App Group JSON store for extensions
- **Context:** iOS Screen Time extensions operate under strict ~15–20 MB memory limits.
- **Decision:** Share state between the main app and all three extensions via an atomic JSON file in the App Group container (`SharedScreenTime`), keeping SwiftData and AI out of extensions.
- **Rationale:** Predictable memory footprint and deterministic serialization.
