import XCTest
@testable import TabataCore

final class SessionTests: XCTestCase {
    func testPauseAndResumeUseElapsedTime() throws {
        let workout = try Workout(id: UUID(), name: "x", workSeconds: 20, restSeconds: 10, rounds: 2)
        var session = try Session(id: UUID(), workout: workout, start: 100)
        try session.pause(at: 107)
        XCTAssertEqual(session.status, .paused)
        XCTAssertEqual(try session.state(at: 1000).remainingSeconds, 13)
        XCTAssertEqual(try session.state(at: 1000).totalRemainingSeconds, 43)
        try session.resume(at: 1000)
        XCTAssertEqual(try session.state(at: 1000).remainingSeconds, 13)
        XCTAssertEqual(try session.state(at: 1013).phase, .rest)
    }

    func testSessionOwnsWorkoutSnapshotAndClampsNegativeOffset() throws {
        var template = try Workout(id: UUID(), name: "original", workSeconds: 20, restSeconds: 10, rounds: 2)
        let session = try Session(id: UUID(), workout: template, start: 100)
        template = try Workout(id: template.id, name: "changed", workSeconds: 3, restSeconds: 1, rounds: 1)
        XCTAssertEqual(session.workout.name, "original")
        XCTAssertEqual(try session.state(at: 95).remainingSeconds, 20)
        XCTAssertEqual(try session.state(at: 95).totalRemainingSeconds, 50)
    }

    func testRunningSnapshotRequiresExplicitRecoveryDecision() throws {
        let workout = try Workout(id: UUID(), name: "x", workSeconds: 20, restSeconds: 10, rounds: 2)
        let session = try Session(id: UUID(), workout: workout, start: 100)
        let snapshot = try session.snapshot(at: 107)
        let data = try JSONEncoder().encode(snapshot)
        let decoded = try JSONDecoder().decode(Session.Snapshot.self, from: data)
        var restored = try Session.restore(decoded)
        XCTAssertEqual(restored.status, .requiresConfirmation)
        XCTAssertEqual(try restored.state(at: 9999).remainingSeconds, 13)
        XCTAssertThrowsError(try restored.resume(at: 9999))
        try restored.confirmRecovery(elapsed: 12, at: 9999)
        XCTAssertEqual(restored.status, .running)
        XCTAssertEqual(try restored.state(at: 9999).remainingSeconds, 8)
        XCTAssertEqual(try restored.state(at: 10007).phase, .rest)
    }

    func testPausedSnapshotRestoresWithoutCountingDowntime() throws {
        let workout = try Workout(id: UUID(), name: "x", workSeconds: 20, restSeconds: 10, rounds: 2)
        var session = try Session(id: UUID(), workout: workout, start: 100)
        try session.pause(at: 107)
        let data = try JSONEncoder().encode(try session.snapshot(at: 200))
        var restored = try Session.restore(JSONDecoder().decode(Session.Snapshot.self, from: data))
        XCTAssertEqual(restored.status, .paused)
        XCTAssertEqual(try restored.state(at: 900).remainingSeconds, 13)
        try restored.resume(at: 900)
        XCTAssertEqual(try restored.state(at: 913).phase, .rest)
    }

    func testRejectsInvalidSessionOperationsAndTimes() throws {
        let workout = try Workout(id: UUID(), name: "x", workSeconds: 20, restSeconds: 10, rounds: 2)
        XCTAssertThrowsError(try Session(id: UUID(), workout: workout, start: .nan))
        var session = try Session(id: UUID(), workout: workout, start: 0)
        XCTAssertThrowsError(try session.resume(at: 1))
        XCTAssertThrowsError(try session.pause(at: .infinity))
        try session.pause(at: 7)
        XCTAssertThrowsError(try session.pause(at: 8))
        XCTAssertThrowsError(try session.resume(at: .nan))
        var restored = try Session.restore(try session.snapshot(at: 8))
        XCTAssertThrowsError(try restored.confirmRecovery(elapsed: 7, at: 9))
    }
}
