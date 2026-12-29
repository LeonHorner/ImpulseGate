import Foundation
import ImpulseGateCore

#if canImport(FoundationModels)
import FoundationModels
#endif

public enum GatekeeperAvailability: Sendable, Equatable {
    case available
    case appleIntelligenceNotEnabled
    case deviceNotEligible
    case modelNotReady
    case unavailable
}

public protocol LocalGatekeeperEngine: Sendable {
    func availability() -> GatekeeperAvailability

    func evaluate(
        messages: [ChatMessage],
        config: AppRuleConfig,
        now: Date,
        followUpsUsed: Int,
        languageCode: String
    ) async throws -> GatekeeperDecision
}

#if canImport(FoundationModels)
@Generable
struct RawGatekeeperOutput: Sendable {
    @Guide(description: "One of: grantPass, hold, askFollowUp")
    var action: String

    @Guide(description: "Minutes for grantPass or hold; 0 for askFollowUp")
    var minutes: Int

    @Guide(description: "Short reply to the user in 1-3 sentences")
    var reply: String
}
#endif

public struct FoundationModelsGatekeeperEngine: LocalGatekeeperEngine {
    public init() {}

    public func availability() -> GatekeeperAvailability {
        #if canImport(FoundationModels)
        switch SystemLanguageModel.default.availability {
        case .available:
            return .available
        case .unavailable(.appleIntelligenceNotEnabled):
            return .appleIntelligenceNotEnabled
        case .unavailable(.deviceNotEligible):
            return .deviceNotEligible
        case .unavailable(.modelNotReady):
            return .modelNotReady
        case .unavailable:
            return .unavailable
        }
        #else
        return .unavailable
        #endif
    }

    public func evaluate(
        messages: [ChatMessage],
        config: AppRuleConfig,
        now: Date,
        followUpsUsed: Int,
        languageCode: String
    ) async throws -> GatekeeperDecision {
        #if canImport(FoundationModels)
        let instructions = GatekeeperPromptBuilder.systemInstructions(
            config: config,
            now: now,
            followUpsUsed: followUpsUsed,
            languageCode: languageCode
        )
        let prompt = GatekeeperPromptBuilder.conversationPrompt(messages: messages)
        let session = LanguageModelSession(instructions: instructions)
        let response = try await session.respond(
            to: prompt,
            generating: RawGatekeeperOutput.self
        )
        let output = response.content
        let kind: GatekeeperDecisionKind
        switch output.action.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "grantpass", "grant_pass", "pass":
            kind = .grantPass
        case "askfollowup", "ask_follow_up", "followup", "follow_up":
            kind = .askFollowUp
        default:
            kind = .hold
        }
        return GatekeeperDecision(
            kind: kind,
            minutes: output.minutes,
            reply: output.reply
        )
        #else
        let limits = PolicyLimits.forStrictness(config.gatekeeper.strictness)
        return GatekeeperDecision(
            kind: .hold,
            minutes: limits.defaultHoldMinutes,
            reply: "On-device Apple Intelligence is unavailable on this build."
        )
        #endif
    }
}
