import XCTest
@testable import Calarm

/// Smart arming may only add alarms. These pin that: the user's own choices, declined
/// meetings and a failing model all leave the schedule exactly as it was.
@MainActor
final class SmartArmingTests: XCTestCase {
    private var preferences: EventAlarmPreferences!
    private var editor: EventAlarmEditor!
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    override func setUp() async throws {
        TestPersistence.reset()
        preferences = EventAlarmPreferences()
        editor = EventAlarmEditor(preferences: preferences)
    }

    override func tearDown() async throws {
        TestPersistence.reset()
    }

    private func input(_ id: String, title: String = "Design review", inHours hours: Double = 3, facts: MeetingFacts = MeetingFacts()) -> SmartArmingInput {
        SmartArmingInput(
            occurrenceID: id,
            title: title,
            calendarTitle: "Personal",
            startDate: now.addingTimeInterval(hours * 3600),
            durationMinutes: 30,
            facts: facts,
            isBusyOnly: false
        )
    }

    private func candidate(_ id: String, inHours hours: Double = 3, userChoice: Bool = false, declined: Bool = false, armed: Bool = false) -> SmartArmingCandidate {
        SmartArmingCandidate(input: input(id, inHours: hours), hasUserChoice: userChoice, isDeclined: declined, isArmedWithoutModel: armed)
    }

    private func arm(_ id: String, reason: String = "weekly 1:1") {
        preferences.smartArmingDecisions[id] = SmartArmingDecision(arm: true, reason: reason, inputKey: "k")
    }

    // MARK: Applying

    func testAModelArmRingsTheDefaultOrTenMinutes() {
        preferences.smartArmingEnabled = true
        arm("a")
        XCTAssertEqual(preferences.effectiveAlarmOffsets(for: "a", isDeclined: false), [.tenMinutes], "default is No alarm")
        XCTAssertEqual(preferences.smartArmReason(for: "a", isDeclined: false), "weekly 1:1")
    }

    func testNothingIsArmedWhileTheSettingIsOff() {
        arm("a")
        XCTAssertEqual(preferences.effectiveAlarmOffsets(for: "a", isDeclined: false), [])
        XCTAssertNil(preferences.smartArmReason(for: "a", isDeclined: false))
    }

    func testASkipNeverDisarmsTheDefaultAlarm() {
        preferences.smartArmingEnabled = true
        preferences.defaultAlarmOffset = .fiveMinutes
        preferences.smartArmingDecisions["a"] = SmartArmingDecision(arm: false, reason: "lunch", inputKey: "k")
        XCTAssertEqual(preferences.effectiveAlarmOffsets(for: "a", isDeclined: false), [.fiveMinutes])
    }

    func testDeclinedMeetingsStaySilent() {
        preferences.smartArmingEnabled = true
        arm("a")
        XCTAssertEqual(preferences.effectiveAlarmOffsets(for: "a", isDeclined: true), [])
    }

    func testDisarmingByHandBeatsTheModel() {
        preferences.smartArmingEnabled = true
        arm("a")
        var events = [TestEvents.event("a", start: now.addingTimeInterval(3600), offsets: preferences.effectiveAlarmOffsets(for: "a", isDeclined: false))]

        editor.toggle("a", in: &events, defaultOffset: .noAlarm)

        XCTAssertEqual(events[0].alarmOffsets, [])
        XCTAssertEqual(preferences.effectiveAlarmOffsets(for: "a", isDeclined: false), [], "the next sync keeps it off")
        XCTAssertNil(preferences.smartArmReason(for: "a", isDeclined: false))
    }

    func testAddingATimeKeepsTheModelsAlarm() {
        preferences.smartArmingEnabled = true
        arm("a")
        var events = [TestEvents.event("a", start: now.addingTimeInterval(3 * 3600), offsets: preferences.effectiveAlarmOffsets(for: "a", isDeclined: false))]

        editor.addOffset(.thirtyMinutes, for: "a", in: &events)

        XCTAssertEqual(Set(preferences.effectiveAlarmOffsets(for: "a", isDeclined: false)), [.tenMinutes, .thirtyMinutes])
    }

    func testAPureMergeKeepsABaseThatAlreadyRings() {
        let decision = SmartArmingDecision(arm: true, reason: "r", inputKey: "k")
        XCTAssertEqual(SmartArming.offsets([1], hasUserChoice: false, isDeclined: false, enabled: true, decision: decision, autoOffset: 9), [1])
        XCTAssertEqual(SmartArming.offsets([Int](), hasUserChoice: true, isDeclined: false, enabled: true, decision: decision, autoOffset: 9), [])
        XCTAssertEqual(SmartArming.offsets([Int](), hasUserChoice: false, isDeclined: false, enabled: true, decision: decision, autoOffset: 9), [9])
    }

    // MARK: Choosing

    func testOnlyUntouchedUnarmedUpcomingEventsInTheHorizonAreAsked() {
        let eligible = SmartArming.eligible([
            candidate("later", inHours: 5),
            candidate("soon", inHours: 1),
            candidate("past", inHours: -1),
            candidate("far", inHours: 24 * 8),
            candidate("mine", userChoice: true),
            candidate("declined", declined: true),
            candidate("ringing", armed: true),
        ], now: now)
        XCTAssertEqual(eligible.map(\.occurrenceID), ["soon", "later"])
    }

    func testAnArmIsFinalAndASkipIsAskedAgainWhenTheEventChanges() {
        let key = SmartArming.inputKey(input("a"))
        XCTAssertTrue(SmartArming.needsClassification(nil, inputKey: key))
        XCTAssertFalse(SmartArming.needsClassification(SmartArmingDecision(arm: true, reason: "", inputKey: "old"), inputKey: key))
        XCTAssertFalse(SmartArming.needsClassification(SmartArmingDecision(arm: false, reason: "", inputKey: key), inputKey: key))
        XCTAssertTrue(SmartArming.needsClassification(SmartArmingDecision(arm: false, reason: "", inputKey: "old"), inputKey: key))
    }

    func testMergeNeverReplacesAStoredArmAndDropsGoneEvents() {
        let stored = [
            "a": SmartArmingDecision(arm: true, reason: "1:1", inputKey: "x"),
            "gone": SmartArmingDecision(arm: true, reason: "", inputKey: "x"),
        ]
        let fresh = [
            "a": SmartArmingDecision(arm: false, reason: "lunch", inputKey: "y"),
            "b": SmartArmingDecision(arm: true, reason: "interview", inputKey: "y"),
        ]
        let merged = SmartArming.merged(stored, with: fresh, keeping: ["a", "b"])
        XCTAssertEqual(merged["a"]?.arm, true)
        XCTAssertEqual(merged["b"]?.reason, "interview")
        XCTAssertNil(merged["gone"])
    }

    func testInputKeyIsStableAndFollowsTheEvent() {
        XCTAssertEqual(SmartArming.inputKey(input("a")), SmartArming.inputKey(input("a")))
        XCTAssertNotEqual(SmartArming.inputKey(input("a")), SmartArming.inputKey(input("a", inHours: 4)))
        XCTAssertNotEqual(
            SmartArming.inputKey(input("a")),
            SmartArming.inputKey(input("a", facts: MeetingFacts(attendeeCount: 4)))
        )
    }

    func testInputKeyMatchesAndroid() {
        // The same value is pinned in android/.../core/SmartArmingTest.kt.
        XCTAssertEqual(SmartArming.inputKey(input("a")), "d07158a013637e02")
    }

    // MARK: Prompt

    func testPromptCarriesOnlyTheEventFactsAndPastChoices() {
        let prompt = SmartArming.prompt(
            for: input("a", title: "1:1 with Sam", facts: MeetingFacts(attendeeCount: 2, isOrganizer: false, response: "accepted", isRecurring: true, showsAsFree: false)),
            examples: [SmartArmingExample(title: "Standup", armed: true), SmartArmingExample(title: "Lunch", armed: false)],
            timeZone: TimeZone(identifier: "UTC")!
        )
        XCTAssertTrue(prompt.contains("Event: \"1:1 with Sam\""))
        XCTAssertTrue(prompt.contains("30 min"))
        XCTAssertTrue(prompt.contains("People invited: 2"))
        XCTAssertTrue(prompt.contains("Their answer: accepted"))
        XCTAssertTrue(prompt.contains("It repeats."))
        XCTAssertTrue(prompt.contains("- armed: \"Standup\""))
        XCTAssertTrue(prompt.contains("- no alarm: \"Lunch\""))
        XCTAssertFalse(prompt.contains("free"))
        XCTAssertFalse(prompt.lowercased().contains("confiden"))
    }

    func testExampleCountShrinksWithTheContextWindow() {
        XCTAssertEqual(SmartArming.exampleCount(contextSize: 4_096), 10)
        XCTAssertEqual(SmartArming.exampleCount(contextSize: 1_000), 0)
    }

    func testReasonIsOneShortLine() {
        XCTAssertEqual(SmartArming.cleanReason("  Weekly 1:1.\n"), "Weekly 1:1")
        XCTAssertEqual(SmartArming.cleanReason(""), "picked by the on-device model")
        XCTAssertLessThanOrEqual(SmartArming.cleanReason(String(repeating: "x", count: 200)).count, SmartArming.reasonLimit)
    }

    func testExamplesKeepTheNewestChoicePerTitle() {
        var examples: [SmartArmingExample] = []
        for index in 0..<12 {
            examples = SmartArming.recording(SmartArmingExample(title: "Meeting \(index)", armed: true), into: examples)
        }
        examples = SmartArming.recording(SmartArmingExample(title: "meeting 11", armed: false), into: examples)
        XCTAssertEqual(examples.count, 10)
        XCTAssertEqual(examples.last, SmartArmingExample(title: "meeting 11", armed: false))
        XCTAssertFalse(examples.contains { $0.title == "Meeting 0" })
    }

    func testChoicesAreOnlyRecordedWhileEnabled() {
        preferences.recordSmartArmingChoice(title: "Standup", armed: true)
        XCTAssertEqual(preferences.smartArmingExamples, [])
        preferences.smartArmingEnabled = true
        preferences.recordSmartArmingChoice(title: "Standup", armed: true)
        XCTAssertEqual(preferences.smartArmingExamples, [SmartArmingExample(title: "Standup", armed: true)])
    }

    // MARK: Running

    func testRunRecordsAnswersAndSkipsFailures() async {
        let classifier = StubClassifier { prompt in
            if prompt.contains("Refused") { throw StubClassifier.Refusal() }
            return SmartArmingVerdict(arm: prompt.contains("Interview"), reason: "an interview.")
        }
        let decisions = await SmartArming.run(
            [input("a", title: "Interview"), input("b", title: "Refused"), input("c", title: "Gym")],
            examples: [],
            classifier: classifier
        )
        XCTAssertEqual(decisions["a"]?.arm, true)
        XCTAssertEqual(decisions["a"]?.reason, "an interview")
        XCTAssertNil(decisions["b"], "an error changes nothing")
        XCTAssertEqual(decisions["c"]?.arm, false)
    }

    func testRunGivesUpOnASlowModel() async {
        let classifier = StubClassifier { _ in
            try await Task.sleep(for: .seconds(30))
            return SmartArmingVerdict(arm: true, reason: "late")
        }
        let decisions = await SmartArming.run([input("a")], examples: [], classifier: classifier, timeout: .milliseconds(50))
        XCTAssertTrue(decisions.isEmpty)
    }

    func testRunStopsAtTheLimit() async {
        let classifier = StubClassifier { _ in SmartArmingVerdict(arm: true, reason: "x") }
        let decisions = await SmartArming.run((0..<5).map { input("e\($0)") }, examples: [], classifier: classifier, limit: 2)
        XCTAssertEqual(decisions.count, 2)
    }
}

nonisolated struct StubClassifier: SmartArmingClassifier {
    struct Refusal: Error {}
    let answer: @Sendable (String) async throws -> SmartArmingVerdict

    init(_ answer: @escaping @Sendable (String) async throws -> SmartArmingVerdict) {
        self.answer = answer
    }

    func classify(prompt: String) async throws -> SmartArmingVerdict {
        try await answer(prompt)
    }
}
