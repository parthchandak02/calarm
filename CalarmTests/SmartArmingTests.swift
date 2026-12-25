import XCTest
@testable import Calarm

/// While smart arming is on the model decides which events ring. These pin where it may not:
/// the user's own choices, declined meetings, and any event it has not really answered about,
/// which keeps its default alarm.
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

    private func input(_ id: String, title: String = "Design review", inHours hours: Double = 3, facts: MeetingFacts = MeetingFacts(), busy: Bool = false) -> SmartArmingInput {
        SmartArmingInput(
            occurrenceID: id,
            title: title,
            calendarTitle: "Personal",
            startDate: now.addingTimeInterval(hours * 3600),
            durationMinutes: 30,
            facts: facts,
            isBusyOnly: busy
        )
    }

    private func candidate(_ id: String, inHours hours: Double = 3, userChoice: Bool = false, declined: Bool = false, lead: TimeInterval? = nil, busy: Bool = false) -> SmartArmingCandidate {
        SmartArmingCandidate(input: input(id, inHours: hours, busy: busy), hasUserChoice: userChoice, isDeclined: declined, leadWithoutModel: lead)
    }

    private func arm(_ id: String, reason: String = "weekly 1:1") {
        preferences.smartArmingDecisions[id] = SmartArmingDecision(arm: true, reason: reason, inputKey: "k")
    }

    // MARK: Applying

    func testRowsShowTheFirstPartOfALongReason() {
        for (long, short) in [
            ("Travel departure with hard deadline", "Travel departure"),
            ("All-day block, no urgency", "All-day block"),
            ("Personal appointment with others, booked class", "Personal appointment"),
            ("1:1, with Sam", "1:1, with Sam"),
            (", with nothing before the comma", ", with nothing before the comma"),
        ] {
            XCTAssertEqual(SmartArming.shortReason(long), short)
        }
    }

    func testAModelArmRingsTheDefaultOrTenMinutes() {
        preferences.smartArmingEnabled = true
        arm("a")
        XCTAssertEqual(preferences.effectiveAlarmOffsets(for: "a", isDeclined: false), [.tenMinutes], "default is No alarm")
        XCTAssertEqual(preferences.smartArmingMark(for: "a", isDeclined: false)?.rowText, "weekly 1:1")
    }

    func testNothingIsArmedWhileTheSettingIsOff() {
        arm("a")
        XCTAssertEqual(preferences.effectiveAlarmOffsets(for: "a", isDeclined: false), [])
        XCTAssertNil(preferences.smartArmingMark(for: "a", isDeclined: false))
    }

    private func skip(_ id: String, maySilence: Bool? = true) {
        preferences.smartArmingDecisions[id] = SmartArmingDecision(arm: false, reason: "lunch", inputKey: "k", maySilence: maySilence)
    }

    private func rings(_ id: String) -> [AlarmOffsetOption] {
        preferences.effectiveAlarmOffsets(for: id, isDeclined: false)
    }

    func testTheModelDecidesWhateverTheDefaultIs() {
        preferences.smartArmingEnabled = true
        preferences.defaultAlarmOffset = .fiveMinutes
        arm("yes")
        skip("no")
        XCTAssertEqual(rings("yes"), [.fiveMinutes])
        XCTAssertEqual(rings("no"), [])
        XCTAssertEqual(preferences.smartArmingMark(for: "no", isDeclined: false)?.spoken, "left off by smart arming: lunch")
        preferences.defaultAlarmOffset = .noAlarm
        XCTAssertNil(preferences.smartArmingMark(for: "no", isDeclined: false), "nothing was left off")
    }

    func testWithoutARealAnswerTheDefaultRings() {
        preferences.smartArmingEnabled = true
        preferences.defaultAlarmOffset = .fiveMinutes
        skip("old", maySilence: nil)
        skip("busy", maySilence: false)
        skip("no")
        XCTAssertEqual(rings("not asked"), [.fiveMinutes])
        XCTAssertEqual(rings("old"), [.fiveMinutes], "saved when a skip changed nothing")
        XCTAssertEqual(rings("busy"), [.fiveMinutes])
        preferences.smartArmingModelAvailable = false
        XCTAssertEqual(rings("no"), [.fiveMinutes], "the model is gone")
        preferences.smartArmingModelAvailable = true
        preferences.smartArmingEnabled = false
        XCTAssertEqual(rings("no"), [.fiveMinutes])
    }

    func testTheUsersChoiceBeatsASkip() {
        preferences.smartArmingEnabled = true
        preferences.defaultAlarmOffset = .fiveMinutes
        ["toggled", "added", "all"].forEach { skip($0) }
        var events = ["toggled", "added", "all"].map { TestEvents.event($0, start: Date().addingTimeInterval(86_400), offsets: []) }

        editor.toggle("toggled", in: &events, defaultOffset: .fiveMinutes)
        editor.addOffset(.thirtyMinutes, for: "added", in: &events)
        XCTAssertEqual(rings("toggled"), [.fiveMinutes])
        XCTAssertEqual(rings("added"), [.thirtyMinutes], "only the one they added")
        editor.setAll(true, offset: .fiveMinutes, ringDeclined: false, in: &events)
        XCTAssertEqual(rings("all"), [.fiveMinutes])
    }

    func testAnEditedEventRingsUntilItIsCheckedAgain() {
        let seen = SmartArming.inputKey(input("a", title: "Focus time"))
        let stored = [
            "a": SmartArmingDecision(arm: false, reason: "", inputKey: seen, maySilence: true),
            "b": SmartArmingDecision(arm: true, reason: "", inputKey: "old"),
        ]
        XCTAssertEqual(SmartArming.droppingStaleSkips(stored, for: [input("a", title: "Focus time"), input("b")], rulesKey: nil), stored)
        XCTAssertEqual(SmartArming.droppingStaleSkips(stored, for: [input("a", title: "Interview"), input("b")], rulesKey: nil).keys.sorted(), ["b"])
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
        XCTAssertNil(preferences.smartArmingMark(for: "a", isDeclined: false))
    }

    func testAddingATimeKeepsTheModelsAlarm() {
        preferences.smartArmingEnabled = true
        arm("a")
        var events = [TestEvents.event("a", start: now.addingTimeInterval(3 * 3600), offsets: preferences.effectiveAlarmOffsets(for: "a", isDeclined: false))]

        editor.addOffset(.thirtyMinutes, for: "a", in: &events)

        XCTAssertEqual(Set(preferences.effectiveAlarmOffsets(for: "a", isDeclined: false)), [.tenMinutes, .thirtyMinutes])
    }

    func testOffsetsFollowTheEffect() {
        XCTAssertEqual(SmartArming.offsets([1], effect: .armed, autoOffset: 9), [1])
        XCTAssertEqual(SmartArming.offsets([Int](), effect: .armed, autoOffset: 9), [9])
        XCTAssertEqual(SmartArming.offsets([1], effect: .silenced, autoOffset: 9), [])
        XCTAssertEqual(SmartArming.offsets([1], effect: .none, autoOffset: 9), [1])
    }

    // MARK: Choosing

    func testOnlyUntouchedUpcomingEventsInTheHorizonAreAsked() {
        let eligible = SmartArming.eligible([
            candidate("later", inHours: 5),
            candidate("soon", inHours: 1),
            candidate("past", inHours: -1),
            candidate("far", inHours: 24 * 8),
            candidate("mine", userChoice: true),
            candidate("declined", declined: true),
            candidate("default", inHours: 2, lead: 600),
            candidate("about to ring", inHours: 1, lead: 3600),
            candidate("busy, rings by default", lead: 600, busy: true),
            candidate("busy, silent", inHours: 6, busy: true),
        ], now: now)
        XCTAssertEqual(eligible.map(\.occurrenceID), ["soon", "default", "later", "busy, silent"])
    }

    func testAnArmIsFinalAndASkipIsAskedAgainWhenTheEventChanges() {
        let key = SmartArming.inputKey(input("a"))
        XCTAssertTrue(SmartArming.needsClassification(nil, inputKey: key, rulesKey: nil))
        XCTAssertFalse(SmartArming.needsClassification(SmartArmingDecision(arm: true, reason: "", inputKey: "old"), inputKey: key, rulesKey: nil))
        XCTAssertFalse(SmartArming.needsClassification(SmartArmingDecision(arm: false, reason: "", inputKey: key, maySilence: true), inputKey: key, rulesKey: nil))
        XCTAssertTrue(SmartArming.needsClassification(SmartArmingDecision(arm: false, reason: "", inputKey: "old", maySilence: true), inputKey: key, rulesKey: nil))
        XCTAssertTrue(SmartArming.needsClassification(SmartArmingDecision(arm: false, reason: "", inputKey: key), inputKey: key, rulesKey: nil), "saved when a skip changed nothing")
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

    // MARK: The user's rules

    func testRulesGoLastInTheInstructions() {
        XCTAssertEqual(SmartArming.instructions(rules: []), SmartArming.instructions)
        XCTAssertEqual(
            SmartArming.instructions(rules: ["Never ring for lunch", "Always ring for flights"]),
            SmartArming.instructions + "\nThe person's own rules come before everything above:\n- Never ring for lunch\n- Always ring for flights"
        )
    }

    func testChangingTheRulesReopensEveryAnswer() {
        let key = SmartArming.inputKey(input("a"))
        let rules = SmartArming.rulesKey(["Never ring for lunch"])
        let yes = SmartArmingDecision(arm: true, reason: "", inputKey: key)
        let no = SmartArmingDecision(arm: false, reason: "", inputKey: key, maySilence: true)
        XCTAssertNil(SmartArming.rulesKey([]), "answers from before rules existed still count")
        XCTAssertTrue(SmartArming.needsClassification(yes, inputKey: key, rulesKey: rules))
        XCTAssertTrue(SmartArming.needsClassification(no, inputKey: key, rulesKey: rules))
        XCTAssertEqual(SmartArming.droppingStaleSkips(["y": yes, "n": no], for: [], rulesKey: rules), ["y": yes], "a yes rings until asked again")
        var ruled = no
        ruled.rulesKey = rules
        XCTAssertEqual(SmartArming.merged(["a": yes], with: ["a": ruled], keeping: ["a"]), ["a": ruled])
        XCTAssertEqual(SmartArming.current(["a": ruled], for: [input("a")], rulesKey: nil), [:], "given under rules changed since")
    }

    func testAnAlarmTheModelSetIsNotTakenBackOnceItRings() {
        var ringing = candidate("a", inHours: 1)
        ringing.currentLead = 3600
        XCTAssertEqual(SmartArming.eligible([ringing], now: now), [])
    }

    func testRulesAreTidyUniqueAndFew() {
        XCTAssertEqual(SmartArming.addingRule("  Never ring\n for lunch ", to: []), ["Never ring for lunch"])
        XCTAssertEqual(SmartArming.addingRule("never ring for LUNCH", to: ["Never ring for lunch"]), ["Never ring for lunch"])
        XCTAssertEqual(SmartArming.addingRule("  ", to: []), [])
        XCTAssertEqual(SmartArming.addingRule(String(repeating: "x", count: 200), to: []).first?.count, SmartArming.ruleLengthLimit)
        let full = (1...SmartArming.ruleLimit).map { "rule \($0)" }
        XCTAssertEqual(SmartArming.addingRule("one more", to: full), full)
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
            rulesKey: "r",
            classifier: classifier
        )
        XCTAssertEqual(decisions["a"]?.rulesKey, "r")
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

    func testANoToAnEventEditedMeanwhileIsDropped() {
        let asked = input("a", title: "Focus time")
        let no = SmartArmingDecision(arm: false, reason: "focus", inputKey: SmartArming.inputKey(asked), maySilence: true)
        let yes = SmartArmingDecision(arm: true, reason: "call", inputKey: SmartArming.inputKey(asked))
        XCTAssertEqual(SmartArming.current(["a": no], for: [asked], rulesKey: nil), ["a": no])
        XCTAssertEqual(SmartArming.current(["a": no], for: [input("a", title: "Interview")], rulesKey: nil), [:])
        XCTAssertEqual(SmartArming.current(["a": yes], for: [input("a", title: "Interview")], rulesKey: nil), ["a": yes], "a yes stands")
        XCTAssertEqual(SmartArming.current(["a": yes], for: [], rulesKey: nil), [:], "no longer open")
    }

    func testPlaceholderTitlesAreHidden() {
        for title in ["Busy", " busy ", "Untitled", "(No title)", "", "Private appointment"] {
            XCTAssertTrue(SmartArming.hidesTitle(title), title)
        }
        for title in ["Busy bees playdate", "Private lesson", "Standup"] {
            XCTAssertFalse(SmartArming.hidesTitle(title), title)
        }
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
