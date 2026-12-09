import XCTest
import TabataCore
@testable import TabataTimer

@MainActor
final class SessionCoordinatorTests: XCTestCase {
    func testControlAndTimelineIncludingNoFinalRest() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        var now: TimeInterval = 0
        let coordinator = SessionCoordinator(persistence: SessionPersistence(url: file), now: { now })
        let workout = try Workout(id: UUID(), name: "Test", workSeconds: 20, restSeconds: 10, rounds: 2)
        try coordinator.start(workout: workout)
        XCTAssertEqual(coordinator.phaseState?.remainingSeconds, 20)
        now = 20
        coordinator.refresh()
        XCTAssertEqual(coordinator.phaseState?.phase, .rest)
        try coordinator.pause()
        now = 100
        coordinator.refresh()
        XCTAssertEqual(coordinator.phaseState?.remainingSeconds, 10)
        try coordinator.resume()
        now = 110
        coordinator.refresh()
        XCTAssertEqual(coordinator.phaseState?.round, 2)
        XCTAssertEqual(coordinator.phaseState?.totalRemainingSeconds, 20)
        now = 130
        coordinator.refresh()
        XCTAssertEqual(coordinator.phaseState?.phase, .finished)
        try coordinator.stop()
        XCTAssertNil(coordinator.currentSession)
        XCTAssertNil(try SessionPersistence(url: file).load())
    }

    func testRecoveryDoesNotPresentCheckpointAsCurrent() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let workout = try Workout(id: UUID(), name: "Test", workSeconds: 20, restSeconds: 10, rounds: 2)
        let session = try Session(id: UUID(), workout: workout, start: 0)
        try SessionPersistence(url: file).save(session.snapshot(at: 7))
        let coordinator = SessionCoordinator(persistence: SessionPersistence(url: file), now: { 0 })
        XCTAssertEqual(coordinator.currentSession?.status, .requiresConfirmation)
        XCTAssertNil(coordinator.phaseState)
        try coordinator.confirmRecovery()
        XCTAssertEqual(coordinator.phaseState?.remainingSeconds, 13)
    }
}
