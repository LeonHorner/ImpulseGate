# ImpulseGate — Issue Implementation Context

## Key documents

- `AGENTS.md` (rules and validation commands)
- `docs/architecture.md` (architecture and recorded decisions)
- `docs/development.md` (XcodeGen setup and repository layout)
- `docs/privacy.md` (on-device privacy guarantees)

## Areas requiring test-first development

- All `Core/` policy rules, cooling-off logic, guardrail enforcement, prompt building, and focus session state transitions.
- `AppStore` state transitions in `App/Tests/AppStoreTests.swift`.
