import FamilyControls
import ImpulseGateCore
import SwiftUI

struct RulesSettingsView: View {
    @Bindable var store: AppStore
    @State private var draftConfig: AppRuleConfig = AppRuleConfig()
    @State private var newAlternative = ""
    @State private var showingAppPicker = false
    @State private var statusBanner: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Blocked Apps & Daily Limit") {
                    Button("Select Apps & Categories") {
                        showingAppPicker = true
                    }
                    Stepper(
                        "Daily limit: \(draftConfig.dailyLimitMinutes) min",
                        value: $draftConfig.dailyLimitMinutes,
                        in: 5...240,
                        step: 5
                    )
                }

                Section("Gatekeeper Personalization") {
                    TextField("Gatekeeper name", text: $draftConfig.gatekeeper.name)
                    Picker("Personality", selection: $draftConfig.gatekeeper.personality) {
                        Text("Gentle").tag(GatekeeperPersonality.gentle)
                        Text("Direct").tag(GatekeeperPersonality.direct)
                        Text("Humorous").tag(GatekeeperPersonality.humorous)
                    }
                    Picker("Strictness (1–5)", selection: $draftConfig.gatekeeper.strictness) {
                        ForEach(StrictnessLevel.allCases) { level in
                            Text("Level \(level.rawValue)").tag(level)
                        }
                    }
                }

                Section {
                    TextField(
                        "Personal goal (e.g. sleep earlier)",
                        text: $draftConfig.gatekeeper.personalGoal,
                        axis: .vertical
                    )
                    .lineLimit(1...3)

                    ForEach(
                        Array(draftConfig.gatekeeper.suggestedAlternatives.enumerated()),
                        id: \.offset
                    ) { index, item in
                        HStack {
                            Text(item)
                            Spacer()
                            Button(role: .destructive) {
                                draftConfig.gatekeeper.suggestedAlternatives.remove(at: index)
                            } label: {
                                Image(systemName: "minus.circle.fill")
                            }
                            .buttonStyle(.borderless)
                        }
                    }

                    HStack {
                        TextField("Add alternative (e.g. 10 min walk)", text: $newAlternative)
                        Button("Add") {
                            let trimmed = newAlternative.trimmingCharacters(
                                in: .whitespacesAndNewlines
                            )
                            guard !trimmed.isEmpty else { return }
                            draftConfig.gatekeeper.suggestedAlternatives.append(trimmed)
                            newAlternative = ""
                        }
                        .disabled(
                            newAlternative.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        )
                    }
                } header: {
                    Text("Goal & Alternatives")
                } footer: {
                    Text(
                        "Your gatekeeper uses your goal and alternatives to suggest better options during check-ins."
                    )
                }

                Section("Bedtime Rule") {
                    Toggle("Enable Bedtime", isOn: $draftConfig.bedtime.isEnabled)
                    if draftConfig.bedtime.isEnabled {
                        Stepper(
                            "Start hour: \(draftConfig.bedtime.start.hour):00",
                            value: $draftConfig.bedtime.start.hour,
                            in: 0...23
                        )
                        Stepper(
                            "End hour: \(draftConfig.bedtime.end.hour):00",
                            value: $draftConfig.bedtime.end.hour,
                            in: 0...23
                        )
                    }
                }

                Section {
                    Toggle(
                        "Prevent app removal",
                        isOn: $draftConfig.protection.denyAppRemoval
                    )
                    Toggle(
                        "Require automatic date & time",
                        isOn: $draftConfig.protection.requireAutomaticDateAndTime
                    )
                } header: {
                    Text("Tamper Protection")
                } footer: {
                    Text(
                        "Tightening rules applies immediately. Loosening strictness, limits, bedtime, or protection waits 24 hours. For maximum protection, set a Screen Time passcode in iOS Settings."
                    )
                }

                if let statusBanner {
                    Section {
                        Text(statusBanner)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                Section {
                    Button("Save Rule Changes") {
                        applyDraft()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(draftConfig == store.snapshot.config)
                }
            }
            .navigationTitle("Rules")
            .onAppear {
                draftConfig = store.snapshot.config
            }
            .onChange(of: store.snapshot.config) { _, newValue in
                draftConfig = newValue
            }
            .familyActivityPicker(
                isPresented: $showingAppPicker,
                selection: Binding(
                    get: { store.selection },
                    set: { store.updateSelection($0) }
                )
            )
        }
    }

    private func applyDraft() {
        let outcome = store.proposeRuleConfig(draftConfig)
        switch outcome {
        case .unchanged:
            statusBanner = nil
        case .appliedImmediately:
            statusBanner = "Rules updated immediately."
        case .scheduledCoolingOff(_, let pending):
            statusBanner =
                "Loosening scheduled for \(pending.effectiveAt.formatted(date: .abbreviated, time: .shortened))."
            draftConfig = store.snapshot.config
        }
    }
}
