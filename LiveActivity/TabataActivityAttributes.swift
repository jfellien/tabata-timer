import ActivityKit
import Foundation
import TabataCore

/// Shared by the app (starts and updates) and the widget extension (draws).
struct TabataActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// nil: the 3-second countdown before the first phase.
        var phase: Phase?
        var round: Int
        var cycle: Int
        /// Running countdown or phase in wall-clock time; nil while paused or finished.
        var start: Date?
        var end: Date?
        /// Frozen remaining seconds while paused.
        var pausedSeconds: Int?

        var interval: ClosedRange<Date>? {
            guard let start, let end, start <= end else { return nil }
            return start...end
        }
        var isPaused: Bool { pausedSeconds != nil }
    }

    var workoutName: String
    var rounds: Int
    var cycles: Int
}
