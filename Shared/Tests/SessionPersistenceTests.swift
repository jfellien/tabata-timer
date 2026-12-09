// Add this file and DeviceShared/SessionPersistence.swift to the future app test
// and app targets respectively. The Xcode project/test target does not exist yet.
import Foundation
import XCTest
import TabataCore
@testable import TabataTimer

final class SessionPersistenceTests: XCTestCase {
    private var directory: URL!
    private var file: URL { directory.appendingPathComponent("session.json") }

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: directory)
    }

    private func session() throws -> Session {
        let workout = try Workout(id: UUID(), name: "original", workSeconds: 20, restSeconds: 10, rounds: 2)
        return try Session(id: UUID(), workout: workout, start: 100)
    }

    func testRunningSnapshotRestoresAsUnconfirmedCheckpoint() throws {
        let original = try session()
        try SessionPersistence(url: file).save(original.snapshot(at: 107))
        let restored = try XCTUnwrap(SessionPersistence(url: file).load())
        XCTAssertEqual(restored.id, original.id)
        XCTAssertEqual(restored.workout, original.workout)
        XCTAssertEqual(restored.status, .requiresConfirmation)
        XCTAssertEqual(try restored.state(at: 1000).remainingSeconds, 13)
    }

    func testPausedSnapshotRestoresAndCanBeCleared() throws {
        var original = try session()
        try original.pause(at: 107)
        try SessionPersistence(url: file).save(original.snapshot(at: 200))
        let restored = try XCTUnwrap(SessionPersistence(url: file).load())
        XCTAssertEqual(restored.id, original.id)
        XCTAssertEqual(restored.workout, original.workout)
        XCTAssertEqual(restored.status, .paused)
        XCTAssertEqual(try restored.state(at: 1000).remainingSeconds, 13)
        try SessionPersistence(url: file).save(nil)
        XCTAssertNil(try SessionPersistence(url: file).load())
    }

    func testCorruptOrUnsupportedDataIsNeverOverwrittenOrCleared() throws {
        let original = try session()
        for raw in ["not-json", "{\"version\":999,\"snapshot\":null}", "{\"version\":1,\"snapshot\":{}}"] {
            let data = Data(raw.utf8)
            try data.write(to: file)
            let persistence = SessionPersistence(url: file)
            XCTAssertThrowsError(try persistence.load())
            XCTAssertThrowsError(try persistence.save(original.snapshot(at: 107)))
            XCTAssertEqual(try Data(contentsOf: file), data)
            XCTAssertThrowsError(try persistence.save(nil))
            XCTAssertEqual(try Data(contentsOf: file), data)
        }
    }

    func testParallelInstancesSaveClearAndLoadValidCheckpoints() throws {
        let count = 100
        let sessions = try (0..<count).map { _ in try session() }
        let snapshots = try sessions.map { try $0.snapshot(at: 107) }
        try SessionPersistence(url: file).save(snapshots[0])
        let errorLock = NSLock()
        var errors: [Error] = []
        DispatchQueue.concurrentPerform(iterations: count * 3) { index in
            do {
                let persistence = SessionPersistence(url: self.file)
                switch index % 3 {
                case 0: try persistence.save(snapshots[index / 3])
                case 1: try persistence.save(nil)
                default:
                    if let restored = try persistence.load() {
                        guard restored.status == .requiresConfirmation,
                              sessions.contains(where: { $0.id == restored.id && $0.workout == restored.workout }),
                              try restored.state(at: 1000).remainingSeconds == 13 else {
                            throw CheckpointError.invalidCheckpoint
                        }
                    }
                }
            } catch {
                errorLock.lock()
                errors.append(error)
                errorLock.unlock()
            }
        }
        XCTAssertTrue(errors.isEmpty, "Concurrent operations failed: \(errors)")
        if let restored = try SessionPersistence(url: file).load() {
            XCTAssertEqual(restored.status, .requiresConfirmation)
            XCTAssertTrue(sessions.contains { $0.id == restored.id && $0.workout == restored.workout })
            XCTAssertEqual(try restored.state(at: 1000).remainingSeconds, 13)
        }
    }

    private enum CheckpointError: Error { case invalidCheckpoint }

    func testSemanticallyInvalidSnapshotIsNotOverwritten() throws {
        let original = try session()
        let snapshot = try original.snapshot(at: 107)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(snapshot)) as? [String: Any])
        object["elapsed"] = -1
        let data = try JSONSerialization.data(withJSONObject: ["version": 1, "snapshot": object])
        try data.write(to: file)
        let persistence = SessionPersistence(url: file)
        XCTAssertThrowsError(try persistence.load())
        XCTAssertThrowsError(try persistence.save(nil))
        XCTAssertEqual(try Data(contentsOf: file), data)
    }
}
