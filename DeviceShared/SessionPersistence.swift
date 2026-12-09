import Foundation
import TabataCore

/// Stores an explicit checkpoint formed with the caller's monotonic clock.
/// Instances serialize operations within this process; other processes and code
/// writing the file directly are not coordinated.
public struct SessionPersistence {
    public enum PersistenceError: Error, Equatable {
        case unsupportedVersion(Int)
    }

    private struct Header: Decodable { let version: Int }
    private struct Document: Codable {
        let version: Int
        let snapshot: Session.Snapshot?

        private enum CodingKeys: String, CodingKey { case version, snapshot }

        init(version: Int, snapshot: Session.Snapshot?) {
            self.version = version
            self.snapshot = snapshot
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            version = try container.decode(Int.self, forKey: .version)
            // A missing snapshot field is corrupt, whereas explicit null is empty.
            snapshot = try container.decode(Session.Snapshot?.self, forKey: .snapshot)
        }

        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(version, forKey: .version)
            try container.encode(snapshot, forKey: .snapshot)
        }
    }

    private let url: URL
    private static let version = 1
    // Shared by all instances, including instances using different URL spellings.
    private static let lock = NSLock()

    private static func synchronized<T>(_ operation: () throws -> T) rethrows -> T {
        lock.lock()
        defer { lock.unlock() }
        return try operation()
    }

    public init(url: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("TabataTimer", isDirectory: true)
        .appendingPathComponent("session.json")) {
        self.url = url
    }

    public func load() throws -> Session? {
        try Self.synchronized { try loadUnlocked() }
    }

    public func save(_ snapshot: Session.Snapshot?) throws {
        try Self.synchronized {
            // Validate existing data, even when clearing, before replacing it.
            // Use the unlocked helper instead of recursively acquiring the lock.
            _ = try loadUnlocked()
            if let snapshot { _ = try Session.restore(snapshot) }
            let data = try JSONEncoder().encode(Document(version: Self.version, snapshot: snapshot))
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
        }
    }

    private func loadUnlocked() throws -> Session? {
        guard let snapshot = try readDocument()?.snapshot else { return nil }
        return try Session.restore(snapshot)
    }

    private func readDocument() throws -> Document? {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            let error = error as NSError
            if error.domain == NSCocoaErrorDomain &&
                (error.code == NSFileReadNoSuchFileError || error.code == NSFileNoSuchFileError) {
                return nil
            }
            throw error
        }
        let decoder = JSONDecoder()
        let header = try decoder.decode(Header.self, from: data)
        guard header.version == Self.version else { throw PersistenceError.unsupportedVersion(header.version) }
        return try decoder.decode(Document.self, from: data)
    }
}
