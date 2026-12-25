// Answers prepared prompts with Apple's on-device model, for rules_eval.py. One line in, one
// line out; the prompts come from Python so each variant is written once.
//
//   xcrun swiftc -O -parse-as-library -target arm64-apple-macos26.0 run_requests.swift -o .build/run_requests

import Foundation
import FoundationModels

struct Request: Codable { let id: String; let instructions: String; let prompt: String; let shape: String }
struct Row: Codable { let id: String; let verdict: String?; let raw: String; let latency_ms: Int }

@Generable
struct ArmAnswer {
    @Guide(description: "true if this event deserves an alarm, false if not")
    var arm: Bool
    @Guide(description: "Why, in under 8 words")
    var reason: String
}

@Generable
enum RuleVerdict: String { case arm, skip, none }

@Generable
struct RuleAnswer {
    @Guide(description: "The rule about this event, or \"no rule fits\"")
    var rule: String
    @Guide(description: "arm if that rule says to ring, skip if it says not to, none if no rule is about this event")
    var verdict: RuleVerdict
}

@main
struct RunRequests {
    static func main() async throws {
        let input = URL(fileURLWithPath: CommandLine.arguments[1]), output = URL(fileURLWithPath: CommandLine.arguments[2])
        guard SystemLanguageModel.default.availability == .available else {
            print("Model unavailable: \(SystemLanguageModel.default.availability)")
            exit(2)
        }
        var lines: [String] = []
        for line in try String(contentsOf: input, encoding: .utf8).split(separator: "\n") {
            let request = try JSONDecoder().decode(Request.self, from: Data(line.utf8))
            let start = Date()
            var verdict: String?
            var raw = ""
            do {
                let session = LanguageModelSession(instructions: request.instructions)
                if request.shape == "rule" {
                    let answer = try await session.respond(to: request.prompt, generating: RuleAnswer.self, includeSchemaInPrompt: true, options: GenerationOptions(samplingMode: .greedy)).content
                    verdict = answer.verdict.rawValue.uppercased()
                    raw = answer.rule
                } else {
                    let answer = try await session.respond(to: request.prompt, generating: ArmAnswer.self, includeSchemaInPrompt: true, options: GenerationOptions(samplingMode: .greedy)).content
                    verdict = answer.arm ? "ARM" : "SKIP"
                    raw = answer.reason
                }
            } catch {
                raw = "error: \(error)"
            }
            print(request.id, verdict ?? "-", raw.prefix(80))
            let row = Row(id: request.id, verdict: verdict, raw: raw, latency_ms: Int(Date().timeIntervalSince(start) * 1000))
            lines.append(String(decoding: try JSONEncoder().encode(row), as: UTF8.self))
        }
        try (lines.joined(separator: "\n") + "\n").write(to: output, atomically: true, encoding: .utf8)
    }
}
