import XCTest
@testable import TabataCore

final class WorkoutTests: XCTestCase {
    func testValidationAndTotalDuration() throws {
        let workout = try Workout(id: UUID(), name: "Tabata", workSeconds: 20, restSeconds: 10, rounds: 2)
        XCTAssertEqual(workout.totalSeconds, 50)
        for name in ["", "  \n "] {
            XCTAssertThrowsError(try Workout(id: UUID(), name: name, workSeconds: 20, restSeconds: 10, rounds: 2))
        }
        for values in [(0, 10, 2), (-1, 10, 2), (20, 0, 2), (20, -1, 2), (20, 10, 0), (20, 10, -1)] {
            XCTAssertThrowsError(try Workout(id: UUID(), name: "x", workSeconds: values.0, restSeconds: values.1, rounds: values.2))
        }
    }

    func testRejectsOverflowAndUnrepresentableTimeline() {
        for values in [(Int.max, 1, 2), (1, Int.max, 2), (2, 1, Int.max), (Int.max, 1, 1)] {
            XCTAssertThrowsError(try Workout(id: UUID(), name: "x", workSeconds: values.0, restSeconds: values.1, rounds: values.2))
        }
    }

    func testDecodingAlsoValidatesWorkout() throws {
        let data = """
        {"id":"00000000-0000-0000-0000-000000000001","name":"","workSeconds":20,"restSeconds":10,"rounds":2}
        """.data(using: .utf8)!
        XCTAssertThrowsError(try JSONDecoder().decode(Workout.self, from: data))
    }

    func testCyclesValidationAndTotal() throws {
        let plain = try Workout(id: UUID(), name: "x", workSeconds: 20, restSeconds: 10, rounds: 2)
        XCTAssertEqual(plain.cycles, 1)
        XCTAssertEqual(plain.recoverySeconds, 60)
        XCTAssertEqual(try Workout(id: UUID(), name: "x", workSeconds: 20, restSeconds: 10, rounds: 2,
                                   cycles: 3, recoverySeconds: 30).totalSeconds, 3 * 50 + 2 * 30)
        for values in [(0, 60), (-1, 60), (2, 0), (2, -1), (1, 0)] {
            XCTAssertThrowsError(try Workout(id: UUID(), name: "x", workSeconds: 20, restSeconds: 10, rounds: 2,
                                             cycles: values.0, recoverySeconds: values.1))
        }
        for values in [(Int.max, 1), (2, Int.max), (Int.max / 2, Int.max / 2)] {
            XCTAssertThrowsError(try Workout(id: UUID(), name: "x", workSeconds: 1, restSeconds: 1, rounds: 1,
                                             cycles: values.0, recoverySeconds: values.1)) { error in
                XCTAssertEqual(error as? Workout.ValidationError, .durationOverflow)
            }
        }
    }

    func testLegacyDecodingDefaultsAndRoundTrip() throws {
        let data = """
        {"id":"00000000-0000-0000-0000-000000000001","name":"Alt","workSeconds":20,"restSeconds":10,"rounds":2}
        """.data(using: .utf8)!
        let legacy = try JSONDecoder().decode(Workout.self, from: data)
        XCTAssertEqual(legacy.cycles, 1)
        XCTAssertEqual(legacy.recoverySeconds, 60)
        XCTAssertEqual(legacy.totalSeconds, 50)
        let workout = try Workout(id: UUID(), name: "x", workSeconds: 20, restSeconds: 10, rounds: 2,
                                  cycles: 4, recoverySeconds: 45)
        XCTAssertEqual(try JSONDecoder().decode(Workout.self, from: JSONEncoder().encode(workout)), workout)
        let invalid = """
        {"id":"00000000-0000-0000-0000-000000000001","name":"x","workSeconds":20,"restSeconds":10,"rounds":2,"cycles":0,"recoverySeconds":60}
        """.data(using: .utf8)!
        XCTAssertThrowsError(try JSONDecoder().decode(Workout.self, from: invalid))
    }
}
