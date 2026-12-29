import SwiftUI

struct EmergencyPassSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var selectedMinutes: Int = 60

    let onConfirm: (Int) -> Void

    private let presets: [(label: String, minutes: Int)] = [
        ("30 minutes", 30),
        ("1 hour", 60),
        ("3 hours", 180),
        ("12 hours", 720),
        ("24 hours", 1440),
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Duration", selection: $selectedMinutes) {
                        ForEach(presets, id: \.minutes) { preset in
                            Text(preset.label).tag(preset.minutes)
                        }
                    }
                    .pickerStyle(.inline)
                } header: {
                    Text("Emergency Unlock Duration")
                } footer: {
                    Text(
                        "Unlocks blocked apps immediately without AI review. Uninstall and clock protection remain active."
                    )
                }

                Section {
                    Button("Activate Emergency Pass") {
                        onConfirm(selectedMinutes)
                        dismiss()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)
                }
            }
            .navigationTitle("Emergency Pass")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
            }
        }
    }
}
