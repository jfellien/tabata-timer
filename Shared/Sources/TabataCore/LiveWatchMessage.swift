import Foundation

/// Revisions are ordered only inside one iPhone coordinator lifetime. A new
/// generation prevents a restarted process from reusing an earlier revision.
public struct WatchStatusRevision: Codable, Equatable, Sendable {
    public let generation: UUID
    public let sequence: UInt64
    public init(generation: UUID, sequence: UInt64) {
        self.generation = generation
        self.sequence = sequence
    }
}

public struct WatchStatus: Codable, Equatable, Sendable {
    public enum State: String, Codable, Sendable { case idle, running, paused, finished }
    public let protocolVersion: Int
    public let sessionID: UUID?
    public let state: State
    public let phase: Phase?
    public let round: Int?
    /// Round numbers repeat per cycle; nil means unknown/not applicable.
    public let cycle: Int?
    /// Total cycles of the workout; nil when unknown (decodes from older payloads).
    public let cycleCount: Int?
    public let revision: WatchStatusRevision
    /// Wall time is for freshness indication, never for advancing a Watch timer.
    public let generatedAt: TimeInterval
    public let isTimeConfirmed: Bool

    public init(protocolVersion: Int = LiveWatchMessage.protocolVersion, sessionID: UUID?, state: State,
                phase: Phase?, round: Int?, cycle: Int? = nil, cycleCount: Int? = nil, revision: WatchStatusRevision,
                generatedAt: TimeInterval, isTimeConfirmed: Bool) {
        self.protocolVersion = protocolVersion
        self.sessionID = sessionID
        self.state = state
        self.phase = phase
        self.round = round
        self.cycle = cycle
        self.cycleCount = cycleCount
        self.revision = revision
        self.generatedAt = generatedAt
        self.isTimeConfirmed = isTimeConfirmed
    }
}

public struct WatchSignal: Codable, Equatable, Sendable {
    /// Technical best-effort assumption, not a delivery guarantee.
    public static let lifetime: TimeInterval = 3
    public let protocolVersion: Int
    public let id: UUID
    public let sessionID: UUID
    public let event: Phase
    public let round: Int
    /// Part of the transition identity, because round numbers repeat per cycle.
    public let cycle: Int
    public let statusRevision: WatchStatusRevision
    public let sentAt: TimeInterval
    /// Authoritative status copy carried only in this ephemeral live message.
    /// It makes context-vs-live arrival order irrelevant, not a delayed queue.
    public let status: WatchStatus?

    public init(protocolVersion: Int = LiveWatchMessage.protocolVersion, id: UUID, sessionID: UUID,
                event: Phase, round: Int, cycle: Int = 1, statusRevision: WatchStatusRevision, sentAt: TimeInterval,
                status: WatchStatus? = nil) {
        self.protocolVersion = protocolVersion
        self.id = id
        self.sessionID = sessionID
        self.event = event
        self.round = round
        self.cycle = cycle
        self.statusRevision = statusRevision
        self.sentAt = sentAt
        self.status = status
    }

    /// Fail closed for future timestamps/clock skew as well as expired messages.
    /// Unsynchronised devices may lose valid signals; never estimate absent phases.
    public func isFresh(at time: TimeInterval) -> Bool {
        guard time.isFinite, sentAt.isFinite else { return false }
        let age = time - sentAt
        return age >= 0 && age < Self.lifetime
    }
}

public enum LiveWatchMessage: Codable, Equatable, Sendable {
    /// Version 2 adds cycles and the recovery phase; older peers are rejected.
    public static let protocolVersion = 2
    /// Transport key only; the embedded version is authoritative.
    public static let payloadKey = "tabata.live.v1"
    case status(WatchStatus)
    case signal(WatchSignal)

    public func encoded() throws -> Data { try JSONEncoder().encode(self) }
    public static func decode(_ data: Data) throws -> Self {
        let message = try JSONDecoder().decode(Self.self, from: data)
        let version: Int
        switch message {
        case .status(let status): version = status.protocolVersion
        case .signal(let signal): version = signal.protocolVersion
        }
        guard version == protocolVersion else { throw MessageError.unsupportedVersion(version) }
        return message
    }
    public enum MessageError: Error { case unsupportedVersion(Int) }
}

/// A bounded, in-memory rejection gate, not a signal queue. Updating status
/// cannot emit anything. Only the current authoritative revision may signal.
/// Watch reception/output integration belongs to the subsequent task.
public struct LiveWatchSignalGate {
    public private(set) var currentStatus: WatchStatus?
    private var seen: Set<UUID> = []
    private var recentIDs: [UUID] = []
    private var lastAcceptedRevision: WatchStatusRevision?
    public init() {}

    /// Returns only status acceptance; never a signal. Same-generation sequence
    /// prevents older contexts/live copies from resurrecting a previous session.
    /// Across process generations, wall-time ordering is conservative: skew may
    /// lose output, but must not roll back known authority.
    @discardableResult
    public mutating func updateStatus(_ status: WatchStatus) -> Bool {
        guard status.protocolVersion == LiveWatchMessage.protocolVersion,
              status.generatedAt.isFinite else { return false }
        if let currentStatus {
            if status.revision.generation == currentStatus.revision.generation {
                guard status.revision.sequence >= currentStatus.revision.sequence else { return false }
                if status.revision.sequence == currentStatus.revision.sequence {
                    return status == currentStatus
                }
            } else {
                guard status.generatedAt > currentStatus.generatedAt else { return false }
            }
        }
        currentStatus = status
        return true
    }

    public mutating func accept(_ signal: WatchSignal, receivedAt: TimeInterval) -> Bool {
        guard !seen.contains(signal.id) else { return false }
        // Remember rejected deliveries too: a later status must not replay them.
        seen.insert(signal.id)
        recentIDs.append(signal.id)
        if recentIDs.count > 256 { seen.remove(recentIDs.removeFirst()) }
        guard signal.protocolVersion == LiveWatchMessage.protocolVersion,
              signal.isFresh(at: receivedAt) else { return false }
        if let copy = signal.status {
            guard copy.sessionID == signal.sessionID,
                  copy.revision == signal.statusRevision,
                  copy.phase == signal.event, copy.round == signal.round,
                  (copy.cycle ?? 1) == signal.cycle,
                  copy.isTimeConfirmed,
                  copy.state == (signal.event == .finished ? .finished : .running),
                  copy.generatedAt.isFinite,
                  copy.generatedAt <= signal.sentAt,
                  signal.sentAt - copy.generatedAt < WatchSignal.lifetime,
                  updateStatus(copy) else { return false }
        }
        guard let status = currentStatus,
              status.protocolVersion == LiveWatchMessage.protocolVersion,
              signal.protocolVersion == LiveWatchMessage.protocolVersion,
              status.isTimeConfirmed,
              status.state == .running || status.state == .finished,
              signal.sessionID == status.sessionID,
              signal.statusRevision == status.revision,
              signal.event == status.phase, signal.round == status.round,
              (status.cycle ?? 1) == signal.cycle,
              signal.round > 0, signal.cycle > 0, signal.isFresh(at: receivedAt),
              lastAcceptedRevision != signal.statusRevision else { return false }
        lastAcceptedRevision = signal.statusRevision
        return true
    }
}

@MainActor
public protocol WatchLink: AnyObject {
    func publishStatus(_ status: WatchStatus)
    func sendLiveSignal(_ signal: WatchSignal)
}
