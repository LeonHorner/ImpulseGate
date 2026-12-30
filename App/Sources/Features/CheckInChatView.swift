import ImpulseGateCore
import SwiftUI

struct CheckInChatView: View {
    @Bindable var store: AppStore
    @Environment(\.locale) private var locale
    @State private var draftMessage = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                availabilityBanner

                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 12) {
                            if store.chatMessages.isEmpty {
                                introCard
                            }

                            ForEach(store.chatMessages) { message in
                                messageBubble(message)
                                    .id(message.id)
                            }

                            if store.isEvaluatingChat {
                                HStack(spacing: 8) {
                                    ProgressView()
                                    Text("\(store.snapshot.config.gatekeeper.name) is thinking...")
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.top, 4)
                            }
                        }
                        .padding()
                    }
                    .onChange(of: store.chatMessages.count) { _, _ in
                        if let lastID = store.chatMessages.last?.id {
                            proxy.scrollTo(lastID, anchor: .bottom)
                        }
                    }
                }

                if let errorMessage = store.lastErrorMessage {
                    Text(errorMessage)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .padding(.horizontal)
                        .padding(.bottom, 4)
                }

                Divider()
                inputBar
            }
            .navigationTitle(store.snapshot.config.gatekeeper.name)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Reset") {
                        store.resetCheckInChat()
                    }
                    .disabled(store.chatMessages.isEmpty || store.isEvaluatingChat)
                }
            }
        }
    }

    @ViewBuilder
    private var availabilityBanner: some View {
        switch store.aiAvailability {
        case .available:
            EmptyView()
        case .appleIntelligenceNotEnabled:
            banner(
                text:
                    "Enable Apple Intelligence in iOS Settings to chat with your on-device gatekeeper."
            )
        case .modelNotReady:
            banner(text: "The on-device Apple Intelligence model is still preparing.")
        case .deviceNotEligible, .unavailable:
            banner(
                text:
                    "On-device Foundation Models are unavailable on this device. Focus Sessions and Emergency Pass remain available."
            )
        }
    }

    private func banner(text: LocalizedStringKey) -> some View {
        HStack {
            Image(systemName: "info.circle")
            Text(text)
                .font(.caption)
            Spacer()
        }
        .padding(10)
        .background(.yellow.opacity(0.18))
    }

    private var introCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Why do you want to open a blocked app right now?")
                .font(.headline)
            Text(
                "Explain briefly. Everything stays 100% on your iPhone. Strictness: \(store.snapshot.config.gatekeeper.strictness.rawValue)/5."
            )
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
    }

    private func messageBubble(_ message: ChatMessage) -> some View {
        HStack {
            if message.role == .user {
                Spacer(minLength: 36)
            }
            Text(message.text)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    message.role == .user ? Color.accentColor : Color.secondary.opacity(0.15),
                    in: RoundedRectangle(cornerRadius: 14)
                )
                .foregroundStyle(message.role == .user ? .white : .primary)
            if message.role == .gatekeeper {
                Spacer(minLength: 36)
            }
        }
    }

    private var inputBar: some View {
        HStack(spacing: 8) {
            TextField("State your reason...", text: $draftMessage, axis: .vertical)
                .textFieldStyle(.roundedBorder)
                .lineLimit(1...4)

            Button {
                let text = draftMessage
                draftMessage = ""
                let languageCode = locale.language.languageCode?.identifier ?? "en"
                Task {
                    let succeeded = await store.submitCheckInMessage(
                        text,
                        languageCode: languageCode
                    )
                    if !succeeded && draftMessage.isEmpty {
                        draftMessage = text
                    }
                }
            } label: {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.title2)
            }
            .accessibilityLabel("Send message")
            .disabled(
                draftMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    || store.isEvaluatingChat
                    || store.aiAvailability != .available
            )
        }
        .padding()
    }
}
