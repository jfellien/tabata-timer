import Foundation

/// Validated, immutable value; copying it into a session freezes its settings.
public struct Workout: Codable, Equatable, Sendable {
    public enum ValidationError: Error, Equatable {
        case emptyName, nonPositiveValue, durationOverflow
    }

    public let id: UUID
    public let name: String
    public let workSeconds: Int
    public let restSeconds: Int
    public let rounds: Int
    /// Whole repetitions of all rounds; recovery replaces the rest between cycles.
    public let cycles: Int
    /// Stored even for one cycle, where it is never used by the timeline.
    public let recoverySeconds: Int

    /// One cycle: rests only between rounds, never a final rest.
    public var cycleSeconds: Int {
        (workSeconds * rounds) + (restSeconds * (rounds - 1))
    }

    /// Recovery only between cycles, never after the last one.
    public var totalSeconds: Int {
        (cycleSeconds * cycles) + (recoverySeconds * (cycles - 1))
    }

    public init(id: UUID, name: String, workSeconds: Int, restSeconds: Int, rounds: Int,
                cycles: Int = 1, recoverySeconds: Int = 60) throws {
        if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw ValidationError.emptyName
        }
        if workSeconds < 1 || restSeconds < 1 || rounds < 1 || cycles < 1 || recoverySeconds < 1 {
            throw ValidationError.nonPositiveValue
        }
        let (workTotal, workOverflow) = workSeconds.multipliedReportingOverflow(by: rounds)
        let (restTotal, restOverflow) = restSeconds.multipliedReportingOverflow(by: rounds - 1)
        let (cycleTotal, sumOverflow) = workTotal.addingReportingOverflow(restTotal)
        let (cyclesTotal, cyclesOverflow) = cycleTotal.multipliedReportingOverflow(by: cycles)
        let (recoveryTotal, recoveryOverflow) = recoverySeconds.multipliedReportingOverflow(by: cycles - 1)
        let (total, totalOverflow) = cyclesTotal.addingReportingOverflow(recoveryTotal)
        // Every whole second used by the TimeInterval timeline must be exact.
        guard !workOverflow, !restOverflow, !sumOverflow, !cyclesOverflow, !recoveryOverflow, !totalOverflow,
              UInt64(total) <= 9_007_199_254_740_991 else {
            throw ValidationError.durationOverflow
        }
        self.id = id
        self.name = name
        self.workSeconds = workSeconds
        self.restSeconds = restSeconds
        self.rounds = rounds
        self.cycles = cycles
        self.recoverySeconds = recoverySeconds
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, workSeconds, restSeconds, rounds, cycles, recoverySeconds
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(id: values.decode(UUID.self, forKey: .id),
                      name: values.decode(String.self, forKey: .name),
                      workSeconds: values.decode(Int.self, forKey: .workSeconds),
                      restSeconds: values.decode(Int.self, forKey: .restSeconds),
                      rounds: values.decode(Int.self, forKey: .rounds),
                      // Workouts saved before cycles existed keep their behaviour.
                      cycles: values.decodeIfPresent(Int.self, forKey: .cycles) ?? 1,
                      recoverySeconds: values.decodeIfPresent(Int.self, forKey: .recoverySeconds) ?? 60)
    }
}
