import Foundation
import XCTest
@testable import Calarm

// Shared fakes for tests that drive the scheduling engine, sync and sign-in without
// AlarmKit, GoogleSignIn or the network.

/// AlarmKit, in memory. Records every call in order so tests can check sequencing.
@MainActor
final class FakeAlarmController: AlarmControlling {
    struct Failure: Error, LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    var stored: [AlarmSnapshot] = []
    private(set) var requests: [AlarmRequest] = []
    private(set) var calls: [String] = []
    var failReads = false
    var failSchedule: Set<UUID> = []
    var failCancel: Set<UUID> = []

    func alarms() throws -> [AlarmSnapshot] {
        if failReads { throw Failure(message: "alarms unavailable") }
        return stored
    }

    func schedule(_ request: AlarmRequest) async throws {
        calls.append("schedule \(request.id)")
        if failSchedule.contains(request.id) { throw Failure(message: "schedule refused") }
        requests.append(request)
        stored.removeAll { $0.id == request.id }
        stored.append(AlarmSnapshot(
            id: request.id,
            // A `.fixed` alarm waits; one without a schedule counts down at once.
            state: request.fixedDate == nil ? .countdown : .scheduled,
            fixedDate: request.fixedDate,
            preAlert: request.preAlert,
            postAlert: request.postAlert
        ))
    }

    func cancel(id: UUID) throws {
        calls.append("cancel \(id)")
        if failCancel.contains(id) { throw Failure(message: "cancel refused") }
        stored.removeAll { $0.id == id }
    }

    func stop(id: UUID) throws {
        calls.append("stop \(id)")
        stored.removeAll { $0.id == id }
    }

    func countdown(id: UUID) throws {
        calls.append("countdown \(id)")
        if let index = stored.firstIndex(where: { $0.id == id }) {
            stored[index].state = .countdown
        }
    }

    func setState(_ state: AlarmSnapshot.State, for id: UUID) {
        guard let index = stored.firstIndex(where: { $0.id == id }) else { return XCTFail("no alarm \(id)") }
        stored[index].state = state
    }

    var scheduledIDs: [UUID] { requests.map(\.id) }
    var cancelledIDs: [UUID] { calls.filter { $0.hasPrefix("cancel ") }.compactMap { UUID(uuidString: String($0.dropFirst(7))) } }
    func clearLog() {
        requests = []
        calls = []
    }
}

/// A clock tests move by hand.
@MainActor
final class TestClock {
    var now: Date
    init(_ now: Date) { self.now = now }
    func advance(_ seconds: TimeInterval) { now = now.addingTimeInterval(seconds) }
}

enum TestEvents {
    static func event(
        _ id: String,
        start: Date,
        minutes: Double = 30,
        offsets: [AlarmOffsetOption] = [.tenMinutes],
        source: CalendarSource = .eventKit,
        colorHex: String? = nil,
        declined: Bool = false
    ) -> ScheduleEvent {
        ScheduleEvent(
            id: id,
            title: id,
            startDate: start,
            endDate: start.addingTimeInterval(minutes * 60),
            location: nil,
            calendarTitle: "Work",
            source: source,
            calendarColorHex: colorHex,
            alarmOffsets: offsets,
            isDeclined: declined
        )
    }

    static func alarmID(_ occurrenceID: String, _ offset: AlarmOffsetOption = .tenMinutes) -> UUID {
        AlarmSchedulingHelpers.stableAlarmID(occurrenceID: occurrenceID, offsetRawValue: offset.rawValue)
    }
}

/// Every preference the engine, stores and sync read, so each test starts clean.
enum TestPersistence {
    static func reset() {
        let keys = [
            CalarmPersistence.Key.countdownTargets,
            CalarmPersistence.Key.alarmTitles,
            CalarmPersistence.Key.snoozedUntil,
            CalarmPersistence.Key.rangFireDates,
            CalarmPersistence.Key.vibrateInsteadOfRinging,
            CalarmPersistence.Key.focusVibrate,
            CalarmPersistence.Key.liveActivityLeadMinutes,
            CalarmPersistence.Key.defaultSnoozeMinutes,
            CalarmPersistence.Key.defaultAlarmOffset,
            CalarmPersistence.Key.eventOverrides,
            CalarmPersistence.Key.seriesOverrides,
            CalarmPersistence.Key.ringDeclinedEvents,
            CalarmPersistence.Key.activityLog,
            CalarmPersistence.Key.useCalendarColorInLiveActivity,
            CalarmPersistence.Key.themeAccent,
            CalarmPersistence.Key.pausedUntil,
            CalarmPersistence.Key.smartArmingEnabled,
            CalarmPersistence.Key.smartArmingDecisions,
            CalarmPersistence.Key.smartArmingExamples,
            CalarmPersistence.Key.reRingMinutes,
            CalarmPersistence.Key.reRingBackups,
        ]
        keys.forEach(CalarmPersistence.remove(forKey:))
        AlarmJournalStore.reset()
        UserDefaults.standard.removeObject(forKey: AlarmJournalStore.testProbeKey)
        OutlookCalendarPreferences().disconnect()
        GoogleCalendarPreferences().disconnect()
    }
}

/// Answers `URLSession` requests from a handler, so API clients run their real request
/// building and response parsing against canned Google, Graph and Microsoft responses.
final class RoutedURLProtocol: URLProtocol, @unchecked Sendable {
    struct Response {
        let status: Int
        let body: Data

        static func json(_ text: String, status: Int = 200) -> Response {
            Response(status: status, body: Data(text.utf8))
        }

        static func failure(_ status: Int, _ text: String = "{}") -> Response {
            Response(status: status, body: Data(text.utf8))
        }
    }

    /// Return a response, or throw to fail the request like a dropped connection.
    nonisolated(unsafe) static var handler: ((URLRequest) throws -> Response)?
    nonisolated(unsafe) static var requests: [URLRequest] = []
    private static let lock = NSLock()

    static func session() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [RoutedURLProtocol.self]
        return URLSession(configuration: configuration)
    }

    static func reset() {
        lock.lock()
        defer { lock.unlock() }
        handler = nil
        requests = []
    }

    static var recordedRequests: [URLRequest] {
        lock.lock()
        defer { lock.unlock() }
        return requests
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        var request = self.request
        // URLSession moves a POST body into a stream; tests want to read it.
        if request.httpBody == nil, let stream = request.httpBodyStream {
            request.httpBody = Self.read(stream)
        }
        Self.lock.lock()
        Self.requests.append(request)
        let handler = Self.handler
        Self.lock.unlock()

        do {
            guard let handler else { throw URLError(.notConnectedToInternet) }
            let response = try handler(request)
            let http = HTTPURLResponse(url: request.url!, statusCode: response.status, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
            client?.urlProtocol(self, didReceive: http, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: response.body)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}

    private static func read(_ stream: InputStream) -> Data {
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            guard count > 0 else { break }
            data.append(buffer, count: count)
        }
        return data
    }
}

extension URLRequest {
    var formFields: [String: String] {
        guard let body = httpBody, let text = String(data: body, encoding: .utf8) else { return [:] }
        var fields: [String: String] = [:]
        for pair in text.split(separator: "&") {
            let parts = pair.split(separator: "=", maxSplits: 1).map { String($0).removingPercentEncoding ?? String($0) }
            if parts.count == 2 { fields[parts[0]] = parts[1] }
        }
        return fields
    }
}
