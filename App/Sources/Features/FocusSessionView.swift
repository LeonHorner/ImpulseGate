import FamilyControls
import ImpulseGateCore
import SwiftUI

struct FocusSessionView: View {
    @Bindable var store: AppStore
    @State private var selectedMode: FocusMode = .pomodoro25
    @State private var customMinutes: Int = 30
    @State private var showingAppPicker = false

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                List {
                    if let session = store.snapshot.focusSession,
                        FocusSessionEngine.isActive(session, at: context.date)
                    {
                        activeSessionSection(session: session, now: context.date)
                    } else {
                        setupSessionSection
                    }

                    Section("Apps Blocked During Focus") {
                        Button {
                            showingAppPicker = true
                        } label: {
                            LabeledContent("Choose Focus Apps") {
                                Text(
                                    store.focusSelectedItemCount == 0
                                        ? "Default"
                                        : "\(store.focusSelectedItemCount) selected"
                                )
                                .foregroundStyle(.secondary)
                            }
                        }
                        Text(
                            "If empty, your default blocked apps are shielded during focus sessions."
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Focus")
            .familyActivityPicker(
                isPresented: $showingAppPicker,
                selection: Binding(
                    get: { store.focusSelection },
                    set: { store.updateFocusSelection($0) }
                )
            )
        }
    }

    private func activeSessionSection(session: FocusSessionState, now: Date) -> some View {
        let remaining = Int(FocusSessionEngine.remainingSeconds(for: session, at: now))
        let minutes = remaining / 60
        let seconds = remaining % 60

        return Section("Active Session") {
            VStack(spacing: 16) {
                Text(String(format: "%02d:%02d", minutes, seconds))
                    .font(.system(size: 48, weight: .bold, design: .monospaced))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .frame(maxWidth: .infinity)

                HStack(spacing: 12) {
                    Button(session.isPaused ? "Resume" : "Pause") {
                        store.toggleFocusPause()
                    }
                    .buttonStyle(.bordered)

                    Button("End Session", role: .destructive) {
                        store.stopFocusSession()
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .padding(.vertical, 8)
        }
    }

    private var setupSessionSection: some View {
        Section("Start Focus Session") {
            Picker("Mode", selection: $selectedMode) {
                Text("Sprint (15m)").tag(FocusMode.sprint15)
                Text("Pomodoro (25m)").tag(FocusMode.pomodoro25)
                Text("Deep Work (50m)").tag(FocusMode.deepWork50)
                Text("Custom").tag(FocusMode.custom)
            }

            if selectedMode == .custom {
                Stepper(
                    "Duration: \(customMinutes) min",
                    value: $customMinutes,
                    in: 5...180,
                    step: 5
                )
            }

            Button("Start Focus Blocking") {
                store.startFocusSession(
                    mode: selectedMode,
                    customMinutes: selectedMode == .custom ? customMinutes : nil
                )
            }
            .buttonStyle(.borderedProminent)
        }
    }
}
