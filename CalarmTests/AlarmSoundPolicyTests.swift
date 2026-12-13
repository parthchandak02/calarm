//
//  AlarmSoundPolicyTests.swift
//  CalarmTests
//

import XCTest
@testable import Calarm

final class AlarmSoundPolicyTests: XCTestCase {
    func testEitherSourceTurnsVibrationOn() {
        XCTAssertFalse(AlarmSoundPolicy.vibrates(manualSetting: false, focusActive: false))
        XCTAssertTrue(AlarmSoundPolicy.vibrates(manualSetting: true, focusActive: false))
        XCTAssertTrue(AlarmSoundPolicy.vibrates(manualSetting: false, focusActive: true))
    }

    func testLabelNamesWhichSwitchAskedForVibration() {
        XCTAssertEqual(AlarmSoundPolicy.label(manualSetting: false, focusActive: false), "ring")
        XCTAssertEqual(AlarmSoundPolicy.label(manualSetting: true, focusActive: false), "vibrate · setting")
        XCTAssertEqual(AlarmSoundPolicy.label(manualSetting: false, focusActive: true), "vibrate · focus")
        XCTAssertEqual(AlarmSoundPolicy.label(manualSetting: true, focusActive: true), "vibrate · setting + focus")
    }

    func testSignatureRevealsTheScheduledSound() {
        XCTAssertEqual(AlarmSoundPolicy.vibrates(signature: "Standup|vibrate"), true)
        XCTAssertEqual(AlarmSoundPolicy.vibrates(signature: "Standup|ring"), false)
        XCTAssertNil(AlarmSoundPolicy.vibrates(signature: "Standup"))
        XCTAssertNil(AlarmSoundPolicy.vibrates(signature: nil))
    }

    func testSignatureWithAChosenSoundStillReadsAsRinging() {
        XCTAssertEqual(AlarmSoundPolicy.vibrates(signature: "Standup|ring:beacon"), false)
        XCTAssertEqual(AlarmSoundPolicy.vibrates(signature: "A|B|ring:chime"), false)
        XCTAssertNil(AlarmSoundPolicy.vibrates(signature: "Standup|ringing"))
    }

    func testSignatureSuffixKeepsTheSystemSoundAsBefore() {
        XCTAssertEqual(AlarmSoundPolicy.signatureSuffix(vibrates: false, sound: .system), "ring")
        XCTAssertEqual(AlarmSoundPolicy.signatureSuffix(vibrates: false, sound: .klaxon), "ring:klaxon")
        XCTAssertEqual(AlarmSoundPolicy.signatureSuffix(vibrates: true, sound: .klaxon), "vibrate")
    }

    func testSoundIDsMapToBundledFiles() {
        XCTAssertNil(AlarmSound.system.fileName)
        XCTAssertEqual(AlarmSound.beacon.fileName, "calarm-beacon.caf")
        XCTAssertEqual(AlarmSound.allCases.map(\.rawValue), ["system", "beacon", "klaxon", "chime", "pulse", "rise"])
    }

    func testVibratingPlaysTheSilentFileWhateverSoundIsChosen() {
        XCTAssertEqual(AlarmSoundPolicy.soundFileName(vibrates: true, sound: .rise), AlarmSoundPolicy.silentSoundName)
        XCTAssertEqual(AlarmSoundPolicy.soundFileName(vibrates: false, sound: .rise), "calarm-rise.caf")
        XCTAssertNil(AlarmSoundPolicy.soundFileName(vibrates: false, sound: .system))
    }

    func testUnknownSoundIDRingsTheSystemSound() {
        XCTAssertEqual(AlarmSound.resolved(from: nil), .system)
        XCTAssertEqual(AlarmSound.resolved(from: "picked"), .system)
        XCTAssertEqual(AlarmSound.resolved(from: "chime"), .chime)
    }

    func testFallbackIDIsStableAndDistinct() {
        let id = AlarmSchedulingHelpers.stableAlarmID(occurrenceID: "evt", offsetRawValue: "oneMinute")
        XCTAssertEqual(AlarmSchedulingHelpers.fallbackAlarmID(for: id), AlarmSchedulingHelpers.fallbackAlarmID(for: id))
        XCTAssertNotEqual(AlarmSchedulingHelpers.fallbackAlarmID(for: id), id)
    }

    func testSilentSoundShipsInTheAppBundle() throws {
        #if os(macOS)
        throw XCTSkip("Checks the iOS app bundle; scripts/test-logic.sh runs without one.")
        #endif
        XCTAssertNotNil(Bundle.main.url(forResource: AlarmSoundPolicy.silentSoundName, withExtension: nil))
    }

    func testChosenSoundsShipInTheAppBundle() throws {
        #if os(macOS)
        throw XCTSkip("Checks the iOS app bundle; scripts/test-logic.sh runs without one.")
        #endif
        for name in AlarmSound.allCases.compactMap(\.fileName) {
            XCTAssertNotNil(Bundle.main.url(forResource: name, withExtension: nil), name)
        }
    }

    private func event(id: String, start: Date, offsets: [AlarmOffsetOption]) -> ScheduleEvent {
        ScheduleEvent(
            id: id,
            title: id,
            startDate: start,
            endDate: start.addingTimeInterval(3600),
            location: nil,
            calendarTitle: "Work",
            source: .eventKit,
            calendarColorHex: nil,
            alarmOffsets: offsets
        )
    }

    @MainActor
    func testVibrateModeSchedulesOneInstancePerOffset() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let start = now.addingTimeInterval(3600)
        let events = [event(id: "standup", start: start, offsets: [.oneMinute])]

        let vibrating = AlarmEngine.desiredInstances(events: events, vibrates: true, lead: .five, rangFireDates: [:], now: now)
        let ringing = AlarmEngine.desiredInstances(events: events, vibrates: false, lead: .five, rangFireDates: [:], now: now)

        XCTAssertEqual(vibrating.count, 1)
        XCTAssertEqual(vibrating.map(\.fireDate), [start.addingTimeInterval(-60)])
        XCTAssertEqual(vibrating.map(\.alarmID), ringing.map(\.alarmID))
        XCTAssertTrue(vibrating.allSatisfy(\.vibrates))
    }

    @MainActor
    func testChangingTheSoundChangesTheSignatureButNotTheAlarmID() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let events = [event(id: "standup", start: now.addingTimeInterval(3600), offsets: [.oneMinute])]

        let system = AlarmEngine.desiredInstances(events: events, vibrates: false, lead: .five, rangFireDates: [:], now: now)
        let chime = AlarmEngine.desiredInstances(events: events, vibrates: false, sound: .chime, lead: .five, rangFireDates: [:], now: now)

        XCTAssertEqual(system.map(\.alarmID), chime.map(\.alarmID))
        XCTAssertEqual(system.map(\.signature), ["standup|ring"])
        XCTAssertEqual(chime.map(\.signature), ["standup|ring:chime"])
    }

    @MainActor
    func testVibratingAlarmThatJustFiredLeavesNothingBehind() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let events = [event(id: "standup", start: now.addingTimeInterval(50), offsets: [.oneMinute])]

        XCTAssertTrue(AlarmEngine.desiredInstances(events: events, vibrates: true, lead: .five, rangFireDates: [:], now: now).isEmpty)
    }

    @MainActor
    func testAlarmThatAlreadyRangForItsFireDateIsNotRecreated() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let start = now.addingTimeInterval(240)
        let events = [event(id: "standup", start: start, offsets: [.atEventTime])]
        let id = AlarmSchedulingHelpers.stableAlarmID(occurrenceID: "standup", offsetRawValue: AlarmOffsetOption.atEventTime.rawValue)

        let rang = AlarmEngine.desiredInstances(events: events, vibrates: false, lead: .five, rangFireDates: [id: start], now: now)
        let moved = AlarmEngine.desiredInstances(events: events, vibrates: false, lead: .five, rangFireDates: [id: start.addingTimeInterval(-600)], now: now)

        XCTAssertTrue(rang.isEmpty)
        XCTAssertEqual(moved.count, 1)
    }
}
