import XCTest
@testable import TabataCore

final class TimelineTests: XCTestCase {
    func testBoundariesAndNoFinalRest() throws {
        let workout = try Workout(id: UUID(), name: "x", workSeconds: 20, restSeconds: 10, rounds: 2)
        let cases: [(TimeInterval, Phase, Int, Int, Int)] = [
            (0, .work, 1, 20, 50), (19, .work, 1, 1, 31),
            (20, .rest, 1, 10, 30), (29, .rest, 1, 1, 21),
            (30, .work, 2, 20, 20), (49, .work, 2, 1, 1),
            (50, .finished, 2, 0, 0), (999, .finished, 2, 0, 0)
        ]
        for (elapsed, phase, round, remaining, total) in cases {
            let state = Timeline.state(for: workout, elapsed: elapsed)
            XCTAssertEqual(state.phase, phase, "elapsed: \(elapsed)")
            XCTAssertEqual(state.round, round)
            XCTAssertEqual(state.remainingSeconds, remaining)
            XCTAssertEqual(state.totalRemainingSeconds, total)
        }
        let single = try Workout(id: UUID(), name: "x", workSeconds: 20, restSeconds: 10, rounds: 1)
        XCTAssertEqual(Timeline.state(for: single, elapsed: 20).phase, .finished)
    }

    func testNegativeAndFractionalElapsed() throws {
        let workout = try Workout(id: UUID(), name: "x", workSeconds: 20, restSeconds: 10, rounds: 2)
        XCTAssertEqual(Timeline.state(for: workout, elapsed: -3).remainingSeconds, 20)
        XCTAssertEqual(Timeline.state(for: workout, elapsed: -3).totalRemainingSeconds, 50)
        XCTAssertEqual(Timeline.state(for: workout, elapsed: 19.5).remainingSeconds, 1)
        XCTAssertEqual(Timeline.state(for: workout, elapsed: 19.5).totalRemainingSeconds, 31)
    }

    func testCyclesWithRecovery() throws {
        let workout = try Workout(id: UUID(), name: "x", workSeconds: 20, restSeconds: 10, rounds: 2,
                                  cycles: 2, recoverySeconds: 30)
        XCTAssertEqual(workout.totalSeconds, 130)
        let cases: [(TimeInterval, Phase, Int, Int, Int, Int)] = [
            (0, .work, 1, 1, 20, 130), (49, .work, 2, 1, 1, 81),
            (50, .recovery, 2, 1, 30, 80), (79, .recovery, 2, 1, 1, 51),
            (80, .work, 1, 2, 20, 50), (129, .work, 2, 2, 1, 1),
            (130, .finished, 2, 2, 0, 0)
        ]
        for (elapsed, phase, round, cycle, remaining, total) in cases {
            let state = Timeline.state(for: workout, elapsed: elapsed)
            XCTAssertEqual(state.phase, phase, "elapsed: \(elapsed)")
            XCTAssertEqual(state.round, round, "elapsed: \(elapsed)")
            XCTAssertEqual(state.cycle, cycle, "elapsed: \(elapsed)")
            XCTAssertEqual(state.remainingSeconds, remaining, "elapsed: \(elapsed)")
            XCTAssertEqual(state.totalRemainingSeconds, total, "elapsed: \(elapsed)")
        }
        XCTAssertEqual(Timeline.state(for: workout, elapsed: 20).phase, .rest)
        XCTAssertEqual(Timeline.state(for: workout, elapsed: 100).phase, .rest)
        XCTAssertEqual(Timeline.state(for: workout, elapsed: 100).cycle, 2)
    }

    func testSingleCycleNeverRecovers() throws {
        let workout = try Workout(id: UUID(), name: "x", workSeconds: 20, restSeconds: 10, rounds: 2)
        for second in 0...50 {
            let state = Timeline.state(for: workout, elapsed: TimeInterval(second))
            XCTAssertNotEqual(state.phase, .recovery)
            XCTAssertEqual(state.cycle, 1)
        }
    }

    func testDisplayCountsDownToZeroBeforePhaseChange() throws {
        let workout = try Workout(id: UUID(), name: "x", workSeconds: 20, restSeconds: 10, rounds: 2)
        let cases: [(TimeInterval, Phase, Int, Int, Int)] = [
            // elapsed, phase, display remaining, display total, (unchanged) remainingSeconds
            (0, .work, 20, 50, 20), (0.5, .work, 19, 49, 20), (19, .work, 1, 31, 1),
            (19.5, .work, 0, 30, 1), (20, .rest, 10, 30, 10), (29.9, .rest, 0, 20, 1),
            (30, .work, 20, 20, 20), (49.5, .work, 0, 0, 1), (50, .finished, 0, 0, 0), (60, .finished, 0, 0, 0),
        ]
        for (elapsed, phase, display, total, remaining) in cases {
            let state = Timeline.state(for: workout, elapsed: elapsed)
            XCTAssertEqual(state.phase, phase, "\(elapsed)")
            XCTAssertEqual(state.displayRemainingSeconds, display, "\(elapsed)")
            XCTAssertEqual(state.displayTotalRemainingSeconds, total, "\(elapsed)")
            XCTAssertEqual(state.remainingSeconds, remaining, "\(elapsed)")
        }
        let cycles = try Workout(id: UUID(), name: "z", workSeconds: 20, restSeconds: 10, rounds: 1,
                                 cycles: 2, recoverySeconds: 30)
        let recovery = Timeline.state(for: cycles, elapsed: 49.25)
        XCTAssertEqual(recovery.phase, .recovery)
        XCTAssertEqual(recovery.displayRemainingSeconds, 0)
        XCTAssertEqual(recovery.remainingSeconds, 1)
    }
}
