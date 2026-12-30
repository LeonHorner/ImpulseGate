import Foundation

public enum GatekeeperPromptBuilder {
    public static func systemInstructions(
        config: AppRuleConfig,
        now: Date,
        followUpsUsed: Int,
        languageCode: String,
        calendar: Calendar = .current
    ) -> String {
        let limits = PolicyLimits.forStrictness(config.gatekeeper.strictness)
        let inBedtime = config.bedtime.contains(now, calendar: calendar)
        let remainingFollowUps = max(0, limits.maxFollowUps - followUpsUsed)
        let components = calendar.dateComponents([.hour, .minute], from: now)
        let hour = components.hour ?? 0
        let minute = components.minute ?? 0
        let timeString = String(format: "%02d:%02d", hour, minute)

        let toneDescription: String
        switch config.gatekeeper.personality {
        case .gentle:
            toneDescription = "warm, empathetic, calm, and supportive"
        case .direct:
            toneDescription = "concise, honest, grounded, and firm"
        case .humorous:
            toneDescription = "witty, light-hearted, and playfully skeptical without being rude"
        }

        let languageInstruction =
            languageCode.lowercased().hasPrefix("de")
            ? "Respond in German."
            : "Respond in English."

        let maxPass = inBedtime ? limits.bedtimeMaxPassMinutes : limits.maxPassMinutes
        let bedtimeLine =
            inBedtime
            ? "Bedtime window is ACTIVE right now. Be extra protective of sleep."
            : "Bedtime window is currently inactive."

        let trimmedGoal = config.gatekeeper.personalGoal.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        let cleanedAlternatives = config.gatekeeper.suggestedAlternatives
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        var personalContextLines: [String] = []
        if !trimmedGoal.isEmpty {
            personalContextLines.append("User's personal goal: \(trimmedGoal)")
        }
        if !cleanedAlternatives.isEmpty {
            let joined = cleanedAlternatives.joined(separator: "; ")
            personalContextLines.append(
                "Preferred alternatives to suggest instead of opening the app: \(joined)."
            )
            personalContextLines.append(
                "When choosing hold or asking a follow-up, suggest one of these alternatives naturally."
            )
        }
        let personalContextBlock =
            personalContextLines.isEmpty
            ? ""
            : "\n" + personalContextLines.joined(separator: "\n") + "\n"

        return """
            You are \(config.gatekeeper.name), an on-device Screen Time gatekeeper.
            Your personality is \(toneDescription).
            \(languageInstruction)

            Current local time: \(timeString).
            \(bedtimeLine)
            Strictness level: \(config.gatekeeper.strictness.rawValue) of 5.
            Maximum pass duration allowed right now: \(maxPass) minutes.
            Default hold cooldown: \(limits.defaultHoldMinutes) minutes.
            Remaining follow-up questions allowed: \(remainingFollowUps).\(personalContextBlock)
            Evaluate whether the user has a genuine, intentional reason to open a blocked app.
            - Choose grantPass only when the reason is specific and worthwhile (never exceed \(maxPass) minutes).
            - Choose hold when the urge sounds habitual, vague, or conflicts with bedtime.
            - Choose askFollowUp only if clarification is needed and remaining follow-ups > 0.
            Keep replies short (1-3 sentences).
            """
    }

    public static func conversationPrompt(messages: [ChatMessage]) -> String {
        messages.map { message in
            let prefix = message.role == .user ? "User" : "Gatekeeper"
            return "\(prefix): \(message.text)"
        }.joined(separator: "\n")
    }
}
