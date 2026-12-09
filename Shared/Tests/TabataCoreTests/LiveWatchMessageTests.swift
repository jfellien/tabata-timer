import XCTest
@testable import TabataCore

final class LiveWatchMessageTests: XCTestCase {
    private let revision = WatchStatusRevision(generation: UUID(), sequence: 2)
    private let sessionID = UUID()
    private func status(version: Int = LiveWatchMessage.protocolVersion, state: WatchStatus.State = .running) -> WatchStatus {
        WatchStatus(protocolVersion: version, sessionID: sessionID, state: state, phase: .rest, round: 1,
                    revision: state == .paused ? WatchStatusRevision(generation: revision.generation, sequence: 3) : revision,
                    generatedAt: 100, isTimeConfirmed: true)
    }
    private func signal(id: UUID = UUID(), session: UUID? = nil, sentAt: TimeInterval = 100,
                        revision: WatchStatusRevision? = nil) -> WatchSignal {
        WatchSignal(id: id, sessionID: session ?? sessionID, event: .rest, round: 1,
                    statusRevision: revision ?? self.revision, sentAt: sentAt)
    }

    func testVersionedRoundTripAndStatusIsNotSignal() throws {
        let message = LiveWatchMessage.status(status())
        let decoded = try LiveWatchMessage.decode(message.encoded())
        XCTAssertEqual(decoded, message)
        var gate = LiveWatchSignalGate()
        gate.updateStatus(status())
        XCTAssertTrue(gate.accept(signal(), receivedAt: 101))
        XCTAssertThrowsError(try LiveWatchMessage.decode(LiveWatchMessage.status(status(version: 99)).encoded()))
        let live = signal()
        XCTAssertEqual(try LiveWatchMessage.decode(LiveWatchMessage.signal(live).encoded()), .signal(live))
    }

    func testDuplicateOldSessionRevisionAndExpiredOrImplausibleTimeAreRejected() {
        var gate = LiveWatchSignalGate()
        let live = signal()
        XCTAssertFalse(gate.accept(signal(), receivedAt: 100)) // No authoritative status yet.
        gate.updateStatus(status())
        XCTAssertTrue(gate.accept(live, receivedAt: 100))
        XCTAssertFalse(gate.accept(live, receivedAt: 101))
        // Independent fresh gates ensure revision deduplication cannot mask a
        // broken session/freshness check after the accepted delivery above.
        let invalid: [(WatchSignal, TimeInterval)] = [
            (signal(session: UUID()), 100),
            (signal(revision: WatchStatusRevision(generation: UUID(), sequence: 2)), 100),
            (signal(revision: WatchStatusRevision(generation: revision.generation, sequence: 1)), 100),
            (signal(sentAt: 96), 100),
            (signal(sentAt: 101), 100), // Future clock: fail closed.
            (signal(), .nan),
            (signal(sentAt: .infinity), 100),
            (signal(), 103) // 3 seconds is expired, not inclusive.
        ]
        for (message, time) in invalid {
            var independent = LiveWatchSignalGate()
            independent.updateStatus(status())
            XCTAssertFalse(independent.accept(message, receivedAt: time))
        }
        var boundary = LiveWatchSignalGate()
        boundary.updateStatus(status())
        XCTAssertTrue(boundary.accept(signal(), receivedAt: 102.999))
    }

    func testLiveSignalBeforeContextUsesFreshStatusCopyWithoutReplayOrRollback() {
        let liveStatus = status()
        let live = WatchSignal(id: UUID(), sessionID: sessionID, event: .rest, round: 1,
                               statusRevision: revision, sentAt: 100, status: liveStatus)
        var signalFirst = LiveWatchSignalGate()
        XCTAssertTrue(signalFirst.accept(live, receivedAt: 101))
        XCTAssertEqual(signalFirst.currentStatus, liveStatus)
        signalFirst.updateStatus(liveStatus) // Context arriving later cannot signal.
        XCTAssertFalse(signalFirst.accept(live, receivedAt: 102))

        var previousContext = LiveWatchSignalGate()
        previousContext.updateStatus(WatchStatus(sessionID: sessionID, state: .running, phase: .work, round: 1,
                                                revision: WatchStatusRevision(generation: revision.generation, sequence: 1),
                                                generatedAt: 99, isTimeConfirmed: true))
        XCTAssertTrue(previousContext.accept(live, receivedAt: 101))
        XCTAssertEqual(previousContext.currentStatus, liveStatus)

        var contextFirst = LiveWatchSignalGate()
        contextFirst.updateStatus(liveStatus)
        XCTAssertTrue(contextFirst.accept(live, receivedAt: 101))
        XCTAssertFalse(contextFirst.accept(live, receivedAt: 102))

        let newer = WatchStatus(sessionID: UUID(), state: .running, phase: .work, round: 1,
                                revision: WatchStatusRevision(generation: revision.generation, sequence: 3),
                                generatedAt: 101, isTimeConfirmed: true)
        contextFirst.updateStatus(newer)
        let late = WatchSignal(id: UUID(), sessionID: sessionID, event: .rest, round: 1,
                               statusRevision: revision, sentAt: 100, status: liveStatus)
        XCTAssertFalse(contextFirst.accept(late, receivedAt: 101))
        contextFirst.updateStatus(liveStatus) // Older context cannot restore old session.
        XCTAssertEqual(contextFirst.currentStatus, newer)

        var expired = LiveWatchSignalGate()
        XCTAssertFalse(expired.accept(live, receivedAt: 103))
        expired.updateStatus(liveStatus)
        XCTAssertFalse(expired.accept(live, receivedAt: 102)) // Even clock rollback cannot replay.
    }

    func testStatusUpdatesNeverReleasePreviouslyRejectedSignals() {
        var gate = LiveWatchSignalGate()
        let live = signal()
        XCTAssertFalse(gate.accept(live, receivedAt: 100))
        gate.updateStatus(status())
        XCTAssertFalse(gate.accept(live, receivedAt: 101))
        XCTAssertTrue(gate.accept(signal(), receivedAt: 101))
        gate.updateStatus(status(state: .paused))
        XCTAssertFalse(gate.accept(signal(), receivedAt: 101))
    }

    func testProtocolVersionTwoAndCycleIsPartOfSignalIdentity() throws {
        XCTAssertEqual(LiveWatchMessage.protocolVersion, 2)
        XCTAssertThrowsError(try LiveWatchMessage.decode(LiveWatchMessage.status(status(version: 1)).encoded()))
        let first = WatchStatus(sessionID: sessionID, state: .running, phase: .work, round: 1, cycle: 1,
                                revision: WatchStatusRevision(generation: revision.generation, sequence: 1),
                                generatedAt: 100, isTimeConfirmed: true)
        let second = WatchStatus(sessionID: sessionID, state: .running, phase: .work, round: 1, cycle: 2,
                                 revision: WatchStatusRevision(generation: revision.generation, sequence: 5),
                                 generatedAt: 101, isTimeConfirmed: true)
        var gate = LiveWatchSignalGate()
        XCTAssertTrue(gate.accept(WatchSignal(id: UUID(), sessionID: sessionID, event: .work, round: 1, cycle: 1,
                                              statusRevision: first.revision, sentAt: 100, status: first), receivedAt: 100))
        // Same event and round, but a later cycle: must be accepted.
        let next = WatchSignal(id: UUID(), sessionID: sessionID, event: .work, round: 1, cycle: 2,
                               statusRevision: second.revision, sentAt: 101, status: second)
        XCTAssertTrue(gate.accept(next, receivedAt: 101))
        XCTAssertEqual(try LiveWatchMessage.decode(LiveWatchMessage.signal(next).encoded()), .signal(next))
        // Cycle mismatch between signal and authoritative status is rejected.
        var mismatch = LiveWatchSignalGate()
        mismatch.updateStatus(second)
        XCTAssertFalse(mismatch.accept(WatchSignal(id: UUID(), sessionID: sessionID, event: .work, round: 1, cycle: 1,
                                                   statusRevision: second.revision, sentAt: 101), receivedAt: 101))
        var copyMismatch = LiveWatchSignalGate()
        XCTAssertFalse(copyMismatch.accept(WatchSignal(id: UUID(), sessionID: sessionID, event: .work, round: 1, cycle: 1,
                                                       statusRevision: second.revision, sentAt: 101, status: second),
                                           receivedAt: 101))
        let recovery = WatchStatus(sessionID: sessionID, state: .running, phase: .recovery, round: 2, cycle: 1,
                                   revision: WatchStatusRevision(generation: revision.generation, sequence: 1),
                                   generatedAt: 100, isTimeConfirmed: true)
        XCTAssertEqual(try LiveWatchMessage.decode(LiveWatchMessage.status(recovery).encoded()), .status(recovery))
    }

    func testCycleCountRoundTripsAndDefaultsToNil() throws {
        let withCount = WatchStatus(sessionID: sessionID, state: .running, phase: .work, round: 1, cycle: 1, cycleCount: 2,
                                    revision: revision, generatedAt: 100, isTimeConfirmed: true)
        XCTAssertEqual(try LiveWatchMessage.decode(LiveWatchMessage.status(withCount).encoded()), .status(withCount))
        XCTAssertNil(status().cycleCount)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(withCount)) as? [String: Any])
        object.removeValue(forKey: "cycleCount")
        let legacy = try JSONDecoder().decode(WatchStatus.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertNil(legacy.cycleCount)
        XCTAssertEqual(legacy.cycle, 1)
        // Embedded copy with count is still accepted (copy == status, no extra checks).
        var gate = LiveWatchSignalGate()
        XCTAssertTrue(gate.accept(WatchSignal(id: UUID(), sessionID: sessionID, event: .work, round: 1, cycle: 1,
                                              statusRevision: revision, sentAt: 100, status: withCount), receivedAt: 100))
    }
}
