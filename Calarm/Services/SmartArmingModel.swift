//
//  SmartArmingModel.swift
//  Calarm
//
//  Apple's on-device language model (Foundation Models) behind `SmartArmingClassifier`.
//  Guided generation returns a typed yes or no and a short reason; the model is never asked
//  how sure it is (RESEARCH.md § Apple Intelligence: its stated confidence is worse than a
//  coin flip).
//

import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

enum SmartArmingModel {
    static func availability() -> SmartArmingAvailability {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, macOS 26.0, *) {
            switch SystemLanguageModel.default.availability {
            case .available:
                return .available
            case .unavailable(.deviceNotEligible):
                return .deviceNotEligible
            case .unavailable(.appleIntelligenceNotEnabled):
                return .intelligenceOff
            case .unavailable(.modelNotReady):
                return .modelNotReady
            case .unavailable:
                return .unavailable
            }
        }
        #endif
        return .deviceNotEligible
    }

    /// Nil unless the model can answer right now.
    static func classifier(rules: [String]) -> (any SmartArmingClassifier)? {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, macOS 26.0, *), availability() == .available {
            return FoundationModelsArmingClassifier(instructions: SmartArming.instructions(rules: rules))
        }
        #endif
        return nil
    }

    /// Read from the model rather than assumed: 4096 on iOS 26.0–26.3, larger later.
    static func contextSize() -> Int {
        #if canImport(FoundationModels) && compiler(>=6.3)
        if #available(iOS 26.0, macOS 26.0, *) {
            return SystemLanguageModel.default.contextSize
        }
        #endif
        return 4_096
    }
}

#if canImport(FoundationModels)
@available(iOS 26.0, macOS 26.0, *)
@Generable
nonisolated struct SmartArmingAnswer {
    @Guide(description: "true if this event deserves an alarm, false if not")
    var arm: Bool
    @Guide(description: "Why, in under 8 words")
    var reason: String
}

@available(iOS 26.0, macOS 26.0, *)
nonisolated final class FoundationModelsArmingClassifier: SmartArmingClassifier {
    private let instructions: String

    init(instructions: String) { self.instructions = instructions }

    /// A new session per event: no transcript builds up toward the context limit, and one
    /// event's answer cannot sway the next.
    func classify(prompt: String) async throws -> SmartArmingVerdict {
        let session = LanguageModelSession(instructions: instructions)
        let response = try await session.respond(
            to: prompt,
            generating: SmartArmingAnswer.self,
            // Spelled out so the call matches only the iOS 26 overload; the iOS 27 SDK adds
            // one with contextOptions and metadata that would otherwise be ambiguous.
            includeSchemaInPrompt: true,
            options: GenerationOptions(samplingMode: .greedy)
        )
        return SmartArmingVerdict(arm: response.content.arm, reason: response.content.reason)
    }
}
#endif
