# ImpulseGate — UX Design Context

## Users & top tasks

People who want intentional control over distracting iPhone apps without accounts, cloud AI, or subscriptions.

Top tasks:
1. Grant Screen Time access and select apps/categories with a daily limit.
2. Request a temporary pass through a short on-device AI check-in when an app is shielded.
3. Start, pause, or end a distraction-free Focus Session.
4. Activate an Emergency Pass when immediate access is genuinely needed.
5. Configure gatekeeper personalization (name, personality, strictness 1–5, goal, alternatives), bedtime, and tamper protection—understanding clearly when tightening applies immediately vs. when loosening waits 24 hours.

## Platform & design system

- Native iOS 26+ SwiftUI (`TabView`, `NavigationStack`, `List`, `Form`, system semantic colors, Dynamic Type, light & dark mode).
- Localizations: **English** (source) and **German** via `App/Resources/Localizable.xcstrings`.
- Respect honest friction: cooling-off delays are transparent and user-chosen, never guilt-tripping or deceptive.
