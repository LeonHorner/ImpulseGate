import ImpulseGateCore
import SwiftUI

struct DashboardView: View {
    @Bindable var store: AppStore
    @State private var showingEmergencySheet = false
    @State private var confirmingCancelPending = false

    var body: some View {
        NavigationStack {
            List {
                if !store.isAuthorized {
                    authorizationSection
                }

                if store.selectedItemCount == 0 {
                    setupAppsSection
                }

                statusSection

                if let pending = store.snapshot.pendingRuleChange {
                    pendingCoolingOffSection(pending)
                }

                actionsSection

                if !store.snapshot.history.isEmpty {
                    historySection
                }
            }
            .navigationTitle("ImpulseGate")
            .sheet(isPresented: $showingEmergencySheet) {
                EmergencyPassSheet { minutes in
                    store.activateEmergencyPass(durationMinutes: minutes)
                }
            }
            .confirmationDialog(
                "Cancel pending rule loosening?",
                isPresented: $confirmingCancelPending,
                titleVisibility: .visible
            ) {
                Button("Cancel pending change", role: .destructive) {
                    store.cancelPendingRuleChange()
                }
            } message: {
                Text(
                    "If you request to loosen your rules again later, a new 24-hour waiting period will start."
                )
            }
        }
    }

    private var authorizationSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Label("Screen Time access required", systemImage: "lock.shield")
                    .font(.headline)
                Text("Grant Screen Time permission so ImpulseGate can shield selected apps.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Button("Enable Screen Time") {
                    Task {
                        await store.requestAuthorization()
                    }
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(.vertical, 4)
        }
    }

    private var setupAppsSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Label("No apps selected yet", systemImage: "app.badge.checkmark")
                    .font(.headline)
                Text("Pick the distracting apps or categories you want ImpulseGate to guard.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Button("Choose apps in Rules") {
                    store.selectedTab = .rules
                }
                .buttonStyle(.bordered)
            }
            .padding(.vertical, 4)
        }
    }

    private var statusSection: some View {
        Section("Status") {
            let now = store.currentDate
            LabeledContent("Gatekeeper", value: store.snapshot.config.gatekeeper.name)
            LabeledContent(
                "Strictness",
                value: "\(store.snapshot.config.gatekeeper.strictness.rawValue) / 5"
            )
            LabeledContent(
                "Daily limit",
                value: "\(store.snapshot.config.dailyLimitMinutes) min"
            )

            if let pass = store.snapshot.activePass, pass.isActive(at: now) {
                VStack(alignment: .leading, spacing: 6) {
                    Label(
                        pass.isEmergency ? "Emergency Pass active" : "Gatekeeper Pass active",
                        systemImage: "checkmark.shield"
                    )
                    .foregroundStyle(.green)
                    Text("Expires at \(pass.expiresAt.formatted(date: .omitted, time: .shortened))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button("Lock again now", role: .destructive) {
                        store.endActivePassEarly()
                    }
                    .font(.caption)
                }
            } else if let hold = store.snapshot.activeHold, hold.isActive(at: now) {
                Label(
                    "Hold active (\(hold.remainingMinutes(at: now)) min left)",
                    systemImage: "hourglass"
                )
                .foregroundStyle(.orange)
            } else if store.snapshot.config.bedtime.contains(now) {
                Label("Bedtime mode active", systemImage: "moon.zzz")
                    .foregroundStyle(.indigo)
            } else {
                Label("Protection active", systemImage: "shield.checkered")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func pendingCoolingOffSection(_ pending: PendingRuleChange) -> some View {
        Section("Pending Rule Loosening") {
            VStack(alignment: .leading, spacing: 6) {
                Text(
                    "Takes effect on \(pending.effectiveAt.formatted(date: .abbreviated, time: .shortened))"
                )
                .font(.subheadline)
                Button("Cancel pending change", role: .destructive) {
                    confirmingCancelPending = true
                }
            }
        }
    }

    private var actionsSection: some View {
        Section("Quick Actions") {
            Button {
                store.selectedTab = .checkIn
            } label: {
                Label(
                    "Ask \(store.snapshot.config.gatekeeper.name) for a pass",
                    systemImage: "bubble.left.and.bubble.right"
                )
            }

            Button {
                store.selectedTab = .focus
            } label: {
                Label("Start Focus Session", systemImage: "timer")
            }

            Button {
                showingEmergencySheet = true
            } label: {
                Label("Emergency Pass", systemImage: "exclamationmark.shield")
                    .foregroundStyle(.orange)
            }
        }
    }

    private var historySection: some View {
        Section("Recent Check-Ins") {
            ForEach(store.snapshot.history.prefix(10)) { entry in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(entry.userReason)
                            .font(.subheadline)
                            .lineLimit(2)
                        Spacer()
                        Label(
                            entry.decision.kind == .grantPass
                                ? "Pass +\(entry.decision.minutes)m"
                                : "Hold \(entry.decision.minutes)m",
                            systemImage: entry.decision.kind == .grantPass
                                ? "checkmark.circle"
                                : "hourglass"
                        )
                        .font(.caption.bold())
                        .foregroundStyle(entry.decision.kind == .grantPass ? .green : .orange)
                    }
                    Text(entry.timestamp.formatted(date: .abbreviated, time: .shortened))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}
