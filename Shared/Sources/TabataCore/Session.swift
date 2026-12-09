import Foundation

/// Local monotonic clock that continues across system sleep. Use the same instance
/// for all timestamps in a live session; its origin is not a persistence format.
public struct MonotonicTimeSource {
    private let clock = ContinuousClock()
    private let origin: ContinuousClock.Instant

    public init() {
        origin = ContinuousClock().now
    }

    public func now() -> TimeInterval {
        let components = origin.duration(to: clock.now).components
        return TimeInterval(components.seconds) + TimeInterval(components.attoseconds) / 1e18
    }
}

/// The supplied timestamps must come from the same live monotonic time source,
/// not Date or a clock reconstructed after a restart. The caller must handle
/// loss of clock continuity by restoring a snapshot and asking for confirmation.
public struct Session {
    public enum Status: String, Codable, Equatable, Sendable {
        case running, paused, requiresConfirmation
    }

    public enum SessionError: Error, Equatable {
        case invalidTime
        case invalidTransition
        case invalidSnapshot
    }

    /// Checkpoint, not proof of elapsed time while the process was absent.
    public struct Snapshot: Codable, Sendable {
        public let id: UUID
        public let workout: Workout
        public let status: Status
        public let elapsed: TimeInterval
    }

    public let id: UUID
    public let workout: Workout
    /// Scheduling status; consult the phase to determine whether the workout ended.
    public private(set) var status: Status
    /// Current running segment's monotonic start, nil when not running.
    public private(set) var startedAt: TimeInterval?
    /// Pause instant in the current clock domain, if known.
    public private(set) var pausedAt: TimeInterval?
    private var accumulated: TimeInterval

    public init(id: UUID, workout: Workout, start: TimeInterval) throws {
        guard start.isFinite else { throw SessionError.invalidTime }
        self.id = id
        self.workout = workout
        self.status = .running
        self.startedAt = start
        self.pausedAt = nil
        self.accumulated = 0
    }

    public mutating func pause(at time: TimeInterval) throws {
        guard time.isFinite else { throw SessionError.invalidTime }
        guard status == .running, let start = startedAt else { throw SessionError.invalidTransition }
        guard time >= start else { throw SessionError.invalidTime }
        accumulated = elapsed(at: time)
        status = .paused
        startedAt = nil
        pausedAt = time
    }

    public mutating func resume(at time: TimeInterval) throws {
        guard time.isFinite else { throw SessionError.invalidTime }
        guard status == .paused else { throw SessionError.invalidTransition }
        if let pausedAt, time < pausedAt { throw SessionError.invalidTime }
        status = .running
        startedAt = time
        pausedAt = nil
    }

    /// For an unconfirmed recovery, this returns the frozen checkpoint, not a
    /// claim about the current phase. Callers must display the status as well.
    public func state(at time: TimeInterval) throws -> PhaseState {
        guard time.isFinite else { throw SessionError.invalidTime }
        return Timeline.state(for: workout, elapsed: elapsed(at: time))
    }

    public func snapshot(at time: TimeInterval) throws -> Snapshot {
        guard time.isFinite else { throw SessionError.invalidTime }
        return Snapshot(id: id, workout: workout, status: status, elapsed: elapsed(at: time))
    }

    public static func restore(_ snapshot: Snapshot) throws -> Session {
        guard snapshot.elapsed.isFinite, snapshot.elapsed >= 0,
              snapshot.elapsed <= Double(snapshot.workout.totalSeconds) else {
            throw SessionError.invalidSnapshot
        }
        var result = try Session(id: snapshot.id, workout: snapshot.workout, start: 0)
        result.accumulated = snapshot.elapsed
        result.status = snapshot.status == .paused ? .paused : .requiresConfirmation
        result.startedAt = nil
        result.pausedAt = nil
        return result
    }

    /// The caller explicitly chooses the elapsed time; no wall-clock estimate is
    /// inferred here. Present the uncertainty and choice to the user first.
    public mutating func confirmRecovery(elapsed: TimeInterval, at time: TimeInterval) throws {
        guard elapsed.isFinite, elapsed >= 0, time.isFinite else { throw SessionError.invalidTime }
        guard status == .requiresConfirmation else { throw SessionError.invalidTransition }
        accumulated = min(elapsed, Double(workout.totalSeconds))
        startedAt = time
        pausedAt = nil
        status = .running
    }

    private func elapsed(at time: TimeInterval) -> TimeInterval {
        guard status == .running, let start = startedAt else { return accumulated }
        return min(Double(workout.totalSeconds), accumulated + max(0, time - start))
    }
}
