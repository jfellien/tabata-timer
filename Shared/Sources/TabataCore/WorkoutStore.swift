import Foundation

/// Local versioned template file. All instances serialize operations within this
/// process; atomic replacement prevents partially written files. Other processes
/// or code writing the file directly are not coordinated.
public struct WorkoutStore {
    public enum StoreError: Error, Equatable {
        case unsupportedVersion(Int)
        case invalidRecords
    }

    private struct Header: Decodable { let version: Int }
    private struct Document: Codable {
        let version: Int
        var workouts: [Workout]
        var deletedIDs: [UUID]
    }

    private let url: URL
    private static let version = 1
    // One lock for every instance (and URL spelling) avoids lock registry races.
    private static let lock = NSLock()

    private static func synchronized<T>(_ operation: () throws -> T) rethrows -> T {
        lock.lock()
        defer { lock.unlock() }
        return try operation()
    }

    public init(url: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("TabataTimer", isDirectory: true)
        .appendingPathComponent("workouts.json")) {
        self.url = url
    }

    public func load() throws -> [Workout] {
        try Self.synchronized { try readDocument().workouts }
    }

    /// IDs remain persisted after deletion until a template with that ID is saved again.
    /// A future sync protocol must define conflict resolution and tombstone acknowledgement.
    public func deletedIDs() throws -> [UUID] {
        try Self.synchronized { try readDocument().deletedIDs }
    }

    public func save(_ workout: Workout) throws {
        try Self.synchronized {
            var document = try readDocument()
            if let index = document.workouts.firstIndex(where: { $0.id == workout.id }) {
                document.workouts[index] = workout
            } else {
                document.workouts.append(workout)
            }
            document.deletedIDs.removeAll { $0 == workout.id }
            try write(document)
        }
    }

    public func delete(id: UUID) throws {
        try Self.synchronized {
            var document = try readDocument()
            document.workouts.removeAll { $0.id == id }
            if !document.deletedIDs.contains(id) { document.deletedIDs.append(id) }
            try write(document)
        }
    }

    private func readDocument() throws -> Document {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            let error = error as NSError
            if error.domain == NSCocoaErrorDomain &&
                (error.code == NSFileReadNoSuchFileError || error.code == NSFileNoSuchFileError) {
                return Document(version: Self.version, workouts: [], deletedIDs: [])
            }
            throw error
        }
        let decoder = JSONDecoder()
        let header = try decoder.decode(Header.self, from: data)
        guard header.version == Self.version else { throw StoreError.unsupportedVersion(header.version) }
        let document = try decoder.decode(Document.self, from: data)
        let workoutIDs = document.workouts.map(\.id)
        let deletedIDs = document.deletedIDs
        guard Set(workoutIDs).count == workoutIDs.count,
              Set(deletedIDs).count == deletedIDs.count,
              Set(workoutIDs).isDisjoint(with: deletedIDs) else {
            throw StoreError.invalidRecords
        }
        return document
    }

    private func write(_ document: Document) throws {
        let data = try JSONEncoder().encode(document)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }
}
