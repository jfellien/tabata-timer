import Foundation
import XCTest
@testable import TabataCore

final class WorkoutStoreTests: XCTestCase {
    private var directory: URL!
    private var file: URL { directory.appendingPathComponent("workouts.json") }

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: directory)
    }

    private func workout(_ id: UUID, _ name: String) throws -> Workout {
        try Workout(id: id, name: name, workSeconds: 20, restSeconds: 10, rounds: 2)
    }

    func testSaveRestartEditDeleteAndRetainTombstone() throws {
        let first = try workout(UUID(), "first")
        let second = try workout(UUID(), "second")
        let store = WorkoutStore(url: file)
        XCTAssertEqual(try store.load(), [])
        try store.save(first)
        try store.save(second)
        let restarted = WorkoutStore(url: file)
        XCTAssertEqual(try restarted.load(), [first, second])
        let session = try Session(id: UUID(), workout: first, start: 0)
        let edited = try workout(first.id, "edited")
        try restarted.save(edited)
        try restarted.delete(id: second.id)
        let again = WorkoutStore(url: file)
        XCTAssertEqual(try again.load(), [edited])
        XCTAssertEqual(try again.deletedIDs(), [second.id])
        XCTAssertEqual(session.workout, first)
        try again.save(second)
        XCTAssertEqual(try WorkoutStore(url: file).deletedIDs(), [])
    }

    func testDeleteUnknownIDIsPersistedAndIdempotent() throws {
        let id = UUID()
        let store = WorkoutStore(url: file)
        try store.delete(id: id)
        try store.delete(id: id)
        XCTAssertEqual(try WorkoutStore(url: file).deletedIDs(), [id])
        XCTAssertEqual(try store.load(), [])
    }

    func testCorruptOrUnsupportedDataIsNeverOverwritten() throws {
        let candidate = try workout(UUID(), "candidate")
        for raw in ["not-json", "{\"version\":999,\"workouts\":[],\"deletedIDs\":[]}", "{\"version\":1,\"workouts\":[],\"deletedIDs\":\"invalid\"}"] {
            let data = Data(raw.utf8)
            try data.write(to: file)
            let store = WorkoutStore(url: file)
            XCTAssertThrowsError(try store.load())
            XCTAssertThrowsError(try store.save(candidate))
            XCTAssertEqual(try Data(contentsOf: file), data)
            XCTAssertThrowsError(try store.delete(id: candidate.id))
            XCTAssertEqual(try Data(contentsOf: file), data)
        }
    }

    func testParallelInstancesPreserveEverySaveAndTombstone() throws {
        let count = 100
        let workouts = try (0..<count).map { try workout(UUID(), "parallel-\($0)") }
        let deleted = (0..<count).map { _ in UUID() }
        let errorLock = NSLock()
        var errors: [Error] = []
        DispatchQueue.concurrentPerform(iterations: count * 2) { index in
            do {
                let store = WorkoutStore(url: self.file)
                if index < count {
                    try store.save(workouts[index])
                } else {
                    try store.delete(id: deleted[index - count])
                }
            } catch {
                errorLock.lock()
                errors.append(error)
                errorLock.unlock()
            }
        }
        XCTAssertTrue(errors.isEmpty, "Concurrent operations failed: \(errors)")
        let store = WorkoutStore(url: file)
        XCTAssertEqual(Set(try store.load().map(\.id)), Set(workouts.map(\.id)))
        XCTAssertEqual(Set(try store.deletedIDs()), Set(deleted))
    }

    func testDuplicateOrConflictingIDsAreRejectedWithoutOverwriting() throws {
        let item = try workout(UUID(), "first")
        let itemJSON = String(data: try JSONEncoder().encode(item), encoding: .utf8)!
        for raw in ["{\"version\":1,\"workouts\":[\(itemJSON),\(itemJSON)],\"deletedIDs\":[]}", "{\"version\":1,\"workouts\":[\(itemJSON)],\"deletedIDs\":[\"\(item.id.uuidString)\"]}"] {
            let data = Data(raw.utf8)
            try data.write(to: file)
            let store = WorkoutStore(url: file)
            XCTAssertThrowsError(try store.load())
            XCTAssertThrowsError(try store.delete(id: item.id))
            XCTAssertEqual(try Data(contentsOf: file), data)
        }
    }
}
