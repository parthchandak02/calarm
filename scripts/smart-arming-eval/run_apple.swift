// Runs every event in events.jsonl through Apple's on-device model (Foundation Models) the way
// the iPhone app does: same instructions, same prompt, a fresh session per event, the same
// @Generable answer, greedy sampling and a 20 s timeout. Writes results/apple.jsonl.
//
//   mkdir -p .build && xcrun swiftc -O -parse-as-library -target arm64-apple-macos26.0 \
//     run_apple.swift -o .build/run_apple && .build/run_apple
//
// The instructions, prompt and answer type are copied from Calarm/Models/SmartArming.swift and
// Calarm/Services/SmartArmingModel.swift. Keep them in step.

import Foundation
import FoundationModels

let instructions = "You decide whether a calendar event deserves a loud alarm so the person does not miss it.\nArm:\n- live meetings with other people: 1:1s, reviews, interviews, client calls, standups, team meetings\n- appointments with a person or business: doctor, dentist, therapy, vet, haircut, school pickup, car service\n- travel departures\n- ceremonies and events the person attends: weddings, recitals, booked classes\n- hard deadlines\n- taking medicine: pills, medication, insulin, injections\nSkip:\n- all-day or very long blocks: vacation, out of office, holidays\n- personal reminders and to-dos: water plants, birthdays, errands\n- commute or travel-time blocks\n- focus or heads-down time\n- holds and tentative placeholders\n- events shown as free\n- optional or recorded broadcasts, and webinars with hundreds of invitees\nPersonal appointments get an alarm too. An event that repeats is not a reason to skip. When the person's past choices include a similar event, follow them. Give the reason in under 8 words."

let titleLimit = 80
let reasonLimit = 48
let timeoutSeconds: Double = 20

struct Example: Codable {
    let title: String
    let armed: Bool
}

struct Event: Codable {
    let id: String
    let title: String
    let calendarTitle: String
    let weekday: String
    let time: String
    let durationMinutes: Int
    let attendeeCount: Int?
    let isOrganizer: Bool?
    let response: String?
    let isRecurring: Bool?
    let showsAsFree: Bool?
    let isBusyOnly: Bool
    let examples: [Example]?
}

struct Row: Codable {
    let id: String
    let arm: Bool?
    let reason: String?
    let latency_ms: Int
    let error: String?
    let refusal: Bool
    let prompt: String
}

@Generable
struct SmartArmingAnswer {
    @Guide(description: "true if this event deserves an alarm, false if not")
    var arm: Bool
    @Guide(description: "Why, in under 8 words")
    var reason: String
}

func clipped(_ text: String, to limit: Int) -> String {
    text.count <= limit ? text : String(text.prefix(limit - 1)) + "…"
}

/// `SmartArming.prompt`, with the event's weekday and time standing in for the formatted date.
func prompt(for event: Event) -> String {
    var lines = [
        "Event: \"\(clipped(event.title, to: titleLimit))\"",
        "Calendar: \(clipped(event.calendarTitle, to: titleLimit))",
        "When: \(event.weekday) \(event.time), \(event.durationMinutes) min",
    ]
    if event.isBusyOnly {
        lines.append("Only shared as busy; the real title is hidden.")
    }
    if let count = event.attendeeCount {
        lines.append("People invited: \(count)")
    }
    if let organizer = event.isOrganizer {
        lines.append(organizer ? "The person organised it." : "Someone else organised it.")
    }
    if let response = event.response {
        lines.append("Their answer: \(response)")
    }
    if event.isRecurring == true {
        lines.append("It repeats.")
    }
    if event.showsAsFree == true {
        lines.append("Shown as free time.")
    }
    let examples = event.examples ?? []
    if !examples.isEmpty {
        lines.append("Their past choices:")
        lines.append(contentsOf: examples.map {
            "- \($0.armed ? "armed" : "no alarm"): \"\(clipped($0.title, to: titleLimit))\""
        })
    }
    lines.append("Should this event get an alarm?")
    return lines.joined(separator: "\n")
}

/// `SmartArming.cleanReason`.
func cleanReason(_ raw: String) -> String {
    let oneLine = raw
        .components(separatedBy: .newlines)
        .joined(separator: " ")
        .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".\"")))
    guard !oneLine.isEmpty else { return "picked by the on-device model" }
    return clipped(oneLine, to: reasonLimit)
}

struct TimedOut: Error {}

/// `FoundationModelsArmingClassifier.classify`, raced against the app's timeout.
func classify(_ prompt: String) async throws -> SmartArmingAnswer {
    try await withThrowingTaskGroup(of: SmartArmingAnswer.self) { group in
        group.addTask {
            let session = LanguageModelSession(instructions: instructions)
            let response = try await session.respond(
                to: prompt,
                generating: SmartArmingAnswer.self,
                includeSchemaInPrompt: true,
                options: GenerationOptions(samplingMode: .greedy)
            )
            return response.content
        }
        group.addTask {
            try await Task.sleep(nanoseconds: UInt64(timeoutSeconds * 1_000_000_000))
            throw TimedOut()
        }
        defer { group.cancelAll() }
        return try await group.next()!
    }
}

@main
struct RunApple {
    static func main() async throws {
        let here = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        let args = CommandLine.arguments
        let eventsURL = args.count > 1 ? URL(fileURLWithPath: args[1]) : here.appendingPathComponent("events.jsonl")
        let outURL = args.count > 2 ? URL(fileURLWithPath: args[2]) : here.appendingPathComponent("results/apple.jsonl")

        let model = SystemLanguageModel.default
        switch model.availability {
        case .available:
            break
        case .unavailable(.deviceNotEligible):
            fail("This Mac cannot run Apple Intelligence (needs Apple silicon).")
        case .unavailable(.appleIntelligenceNotEnabled):
            fail("Apple Intelligence is off: System Settings → Apple Intelligence & Siri → turn it on, then wait for the model to download.")
        case .unavailable(.modelNotReady):
            fail("The model is still downloading or preparing. Wait a few minutes and try again.")
        case .unavailable(let reason):
            fail("The on-device model is unavailable: \(reason)")
        }
        #if compiler(>=6.3)
        print("Apple Foundation Models available, context size \(model.contextSize) tokens")
        #endif

        let decoder = JSONDecoder()
        let events = try String(contentsOf: eventsURL, encoding: .utf8)
            .split(separator: "\n")
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            .map { try decoder.decode(Event.self, from: Data($0.utf8)) }

        try FileManager.default.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: outURL.path, contents: nil)
        let out = try FileHandle(forWritingTo: outURL)
        defer { try? out.close() }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]

        for (index, event) in events.enumerated() {
            let text = prompt(for: event)
            let start = Date()
            var row: Row
            do {
                let answer = try await classify(text)
                row = Row(id: event.id, arm: answer.arm, reason: cleanReason(answer.reason),
                          latency_ms: ms(since: start), error: nil, refusal: false, prompt: text)
            } catch is TimedOut {
                row = Row(id: event.id, arm: nil, reason: nil, latency_ms: ms(since: start),
                          error: "timeout after \(Int(timeoutSeconds)) s", refusal: false, prompt: text)
            } catch {
                let description = String(describing: error)
                let refusal = description.localizedCaseInsensitiveContains("refusal")
                    || description.localizedCaseInsensitiveContains("guardrail")
                row = Row(id: event.id, arm: nil, reason: nil, latency_ms: ms(since: start),
                          error: description, refusal: refusal, prompt: text)
            }
            try out.write(contentsOf: encoder.encode(row) + Data("\n".utf8))
            let verdict = row.arm.map { $0 ? "ARM " : "skip" } ?? "ERR "
            print("\(index + 1)/\(events.count) \(verdict) \(row.latency_ms) ms  \(event.title) — \(row.reason ?? row.error ?? "")")
        }
        print("Wrote \(outURL.path)")
    }

    static func ms(since start: Date) -> Int { Int(Date().timeIntervalSince(start) * 1000) }

    static func fail(_ message: String) -> Never {
        FileHandle.standardError.write(Data((message + "\n").utf8))
        exit(2)
    }
}
