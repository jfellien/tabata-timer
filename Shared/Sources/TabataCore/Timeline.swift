import Foundation

public enum Phase: String, Codable, Equatable, Sendable {
    case work, rest, recovery, finished
}

public struct PhaseState: Equatable, Sendable {
    public let phase: Phase
    /// One-based; the finished state retains the last round.
    /// Round numbers restart in every cycle; during recovery this is the last round.
    public let round: Int
    /// One-based; during recovery the cycle just completed, when finished the last cycle.
    public let cycle: Int
    /// Positive fractional seconds are rounded up for display.
    public let remainingSeconds: Int
    public let totalRemainingSeconds: Int
    /// Display values: the full number only at the exact phase start, then
    /// counts down to 0, which stays visible for the last second. Signals and
    /// the Watch keep using `remainingSeconds`.
    public let displayRemainingSeconds: Int
    public let displayTotalRemainingSeconds: Int

    public init(phase: Phase, round: Int, cycle: Int, remainingSeconds: Int, totalRemainingSeconds: Int,
                partialSecond: Bool = false) {
        self.phase = phase; self.round = round; self.cycle = cycle
        self.remainingSeconds = remainingSeconds; self.totalRemainingSeconds = totalRemainingSeconds
        let offset = partialSecond ? 1 : 0
        displayRemainingSeconds = max(0, remainingSeconds - offset)
        displayTotalRemainingSeconds = max(0, totalRemainingSeconds - offset)
    }
}

public enum Timeline {
    public static func state(for workout: Workout, elapsed: TimeInterval) -> PhaseState {
        let elapsed = elapsed.isNaN ? 0 : max(0, elapsed)
        if elapsed >= Double(workout.totalSeconds) {
            return PhaseState(phase: .finished, round: workout.rounds, cycle: workout.cycles,
                              remainingSeconds: 0, totalRemainingSeconds: 0)
        }
        // Integer division avoids floating-point rounding across phase boundaries.
        let wholeSeconds = Int(elapsed.rounded(.down))
        let totalRemaining = workout.totalSeconds - wholeSeconds
        let partial = elapsed > Double(wholeSeconds)
        var cycle = 1
        var position = wholeSeconds
        if workout.cycles > 1 {
            // Cannot overflow: with two or more cycles this period fits in totalSeconds.
            let period = workout.cycleSeconds + workout.recoverySeconds
            cycle = wholeSeconds / period + 1
            position = wholeSeconds % period
            if position >= workout.cycleSeconds {
                return PhaseState(phase: .recovery, round: workout.rounds, cycle: cycle,
                                  remainingSeconds: period - position, totalRemainingSeconds: totalRemaining, partialSecond: partial)
            }
        }
        if workout.rounds == 1 {
            return PhaseState(phase: .work, round: 1, cycle: cycle, remainingSeconds: workout.workSeconds - position,
                              totalRemainingSeconds: totalRemaining, partialSecond: partial)
        }
        let roundLength = workout.workSeconds + workout.restSeconds
        let round = position / roundLength + 1
        let offset = position % roundLength
        if offset < workout.workSeconds {
            return PhaseState(phase: .work, round: round, cycle: cycle, remainingSeconds: workout.workSeconds - offset,
                              totalRemainingSeconds: totalRemaining, partialSecond: partial)
        }
        return PhaseState(phase: .rest, round: round, cycle: cycle, remainingSeconds: roundLength - offset,
                          totalRemainingSeconds: totalRemaining, partialSecond: partial)
    }
}
