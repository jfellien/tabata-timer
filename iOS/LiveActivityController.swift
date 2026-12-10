import ActivityKit
import Foundation
import TabataCore

/// ActivityKit adapter: one Live Activity per workout. Disabled or
/// unavailable Live Activities and every ActivityKit error are ignored
/// silently; the timer never depends on them.
@MainActor
final class LiveActivityController: LiveActivityPresenting {
    private var activity: Activity<TabataActivityAttributes>?
    /// Ended with "Geschafft", still visible until its dismissal delay passes.
    private var finishing: Activity<TabataActivityAttributes>?
    /// ActivityKit calls are async; chaining keeps start → update → end in order.
    private var queue: Task<Void, Never>?

    /// Grace after the expected phase end before the system marks the content
    /// as outdated (e.g. the app was terminated in the background).
    static let staleGrace: TimeInterval = 30
    /// Paused content has no end; after this long it counts as outdated
    /// (e.g. the app was terminated while paused).
    static let pausedStaleAfter: TimeInterval = 600

    func endStale() {
        let leftovers = Activity<TabataActivityAttributes>.activities
        guard !leftovers.isEmpty else { return }
        enqueue {
            for leftover in leftovers { await leftover.end(nil, dismissalPolicy: .immediate) }
        }
    }

    func dismissFinished() {
        guard let finishing else { return }
        self.finishing = nil
        enqueue { await finishing.end(nil, dismissalPolicy: .immediate) }
    }

    func start(_ content: LiveActivityContent) {
        if activity != nil { end(nil, dismissAfter: 0) }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let attributes = TabataActivityAttributes(workoutName: content.workoutName,
                                                  rounds: content.rounds, cycles: content.cycles)
        activity = try? Activity.request(attributes: attributes, content: Self.activityContent(content), pushType: nil)
    }

    func update(_ content: LiveActivityContent) {
        guard let activity else { return }
        let next = Self.activityContent(content)
        enqueue { await activity.update(next) }
    }

    func end(_ final: LiveActivityContent?, dismissAfter: TimeInterval) {
        guard let activity else { return }
        self.activity = nil
        finishing = dismissAfter > 0 ? activity : nil
        let last = final.map(Self.activityContent)
        let policy: ActivityUIDismissalPolicy = dismissAfter > 0 ? .after(Date().addingTimeInterval(dismissAfter)) : .immediate
        enqueue { await activity.end(last, dismissalPolicy: policy) }
    }

    private func enqueue(_ work: @escaping @Sendable () async -> Void) {
        let previous = queue
        queue = Task {
            await previous?.value
            await work()
        }
    }

    private static func activityContent(_ content: LiveActivityContent) -> ActivityContent<TabataActivityAttributes.ContentState> {
        let phase: Phase?
        switch content.stage {
        case .countdown: phase = nil
        case .phase(let value): phase = value
        }
        let state = TabataActivityAttributes.ContentState(
            phase: phase, round: content.round, cycle: content.cycle,
            start: content.interval?.lowerBound, end: content.interval?.upperBound,
            pausedSeconds: content.pausedSeconds)
        let stale: Date?
        if let interval = content.interval { stale = interval.upperBound.addingTimeInterval(staleGrace) }
        else if content.pausedSeconds != nil { stale = Date().addingTimeInterval(pausedStaleAfter) }
        else { stale = nil }
        return ActivityContent(state: state, staleDate: stale)
    }
}
