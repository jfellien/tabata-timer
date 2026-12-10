import XCTest
import TabataCore
@testable import TabataTimer

/// Live Activity lifecycle (lock screen, Dynamic Island) driven by the coordinator.
@MainActor
final class LiveActivityCoordinatorTests: XCTestCase {
    private var now: TimeInterval = 0
    private var wall: TimeInterval = 1_000
    private var file: URL!
    private var activity: FakeLiveActivity!
    private var ticker: LiveTicker!

    override func setUp() async throws {
        now = 0; wall = 1_000
        file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        activity = FakeLiveActivity(); ticker = LiveTicker()
    }

    private func make() -> SessionCoordinator {
        SessionCoordinator(persistence: SessionPersistence(url: file), now: { [unowned self] in now },
                           wallNow: { [unowned self] in wall + now }, ticker: ticker, liveActivity: activity)
    }
    /// Work 20 s, rest 10 s, 2 rounds; optional 2 cycles with 30 s recovery.
    private func workout(cycles: Int = 1) throws -> Workout {
        try Workout(id: UUID(), name: "Abend", workSeconds: 20, restSeconds: 10, rounds: 2,
                    cycles: cycles, recoverySeconds: 30)
    }
    private func fire() throws {
        let delay = try XCTUnwrap(ticker.pending, "no tick scheduled")
        now += delay
        ticker.fire()
    }
    /// Interval in wall time, relative to the wall time at monotonic 0.
    private func assertInterval(_ content: LiveActivityContent, _ start: TimeInterval, _ end: TimeInterval,
                                line: UInt = #line) throws {
        let interval = try XCTUnwrap(content.interval, line: line)
        XCTAssertEqual(interval.lowerBound.timeIntervalSince1970, wall + start, accuracy: 0.001, line: line)
        XCTAssertEqual(interval.upperBound.timeIntervalSince1970, wall + end, accuracy: 0.001, line: line)
    }

    func testStaleActivitiesAreEndedAtLaunchBeforeAnythingElse() throws {
        _ = make()
        XCTAssertEqual(activity.calls, [.endStale])
    }

    func testCountdownStartsActivityOnceWithCountdownStage() throws {
        let c = make()
        try c.startCountdown(workout: workout())
        XCTAssertEqual(activity.calls, [.endStale, .start])
        let content = try XCTUnwrap(activity.last)
        XCTAssertEqual(content.stage, .countdown)
        XCTAssertEqual(content.workoutName, "Abend")
        XCTAssertEqual(content.rounds, 2)
        XCTAssertEqual(content.cycles, 1)
        try assertInterval(content, 0, 3)
        XCTAssertNil(content.pausedSeconds)
        // Countdown seconds tick without updates.
        try fire(); try fire()
        XCTAssertEqual(c.countdownRemaining, 1)
        XCTAssertEqual(activity.calls, [.endStale, .start], "No update per second, no second start")
    }

    func testEveryPhaseChangeUpdatesOnceWithPhaseInterval() throws {
        let c = make()
        try c.startCountdown(workout: workout())
        while c.currentSession == nil { try fire() }
        XCTAssertEqual(activity.calls, [.endStale, .start, .update])
        var content = try XCTUnwrap(activity.last)
        XCTAssertEqual(content.stage, .phase(.work))
        XCTAssertEqual(content.round, 1)
        try assertInterval(content, 3, 23)
        // 20 s of work tick by without any update.
        while c.phaseState?.phase == .work { try fire() }
        XCTAssertEqual(activity.calls, [.endStale, .start, .update, .update])
        content = try XCTUnwrap(activity.last)
        XCTAssertEqual(content.stage, .phase(.rest))
        try assertInterval(content, 23, 33)
        while c.phaseState?.phase == .rest { try fire() }
        XCTAssertEqual(activity.last?.stage, .phase(.work))
        XCTAssertEqual(activity.last?.round, 2)
        XCTAssertEqual(activity.calls.filter { $0 == .update }.count, 3)
    }

    func testCyclesAndRecoveryAreReported() throws {
        let c = make()
        try c.startCountdown(workout: workout(cycles: 2))
        XCTAssertEqual(activity.last?.cycles, 2)
        while c.phaseState?.phase != .recovery { try fire() }
        XCTAssertEqual(activity.last?.stage, .phase(.recovery))
        XCTAssertEqual(activity.last?.cycle, 1)
        while c.phaseState?.phase == .recovery { try fire() }
        XCTAssertEqual(activity.last?.stage, .phase(.work))
        XCTAssertEqual(activity.last?.cycle, 2)
        XCTAssertEqual(activity.last?.round, 1)
    }

    func testPauseFreezesDisplayAndResumeRestartsInterval() throws {
        let c = make()
        try c.startCountdown(workout: workout())
        while c.currentSession == nil { try fire() }
        now = 8.5; c.refresh()
        let updates = activity.calls.count
        try c.pause()
        XCTAssertEqual(activity.calls.count, updates + 1)
        var content = try XCTUnwrap(activity.last)
        XCTAssertEqual(activity.calls.last, .update)
        XCTAssertNil(content.interval)
        XCTAssertEqual(content.pausedSeconds, c.phaseState?.displayRemainingSeconds)
        XCTAssertEqual(content.pausedSeconds, 14)
        now = 100; c.refresh()
        XCTAssertEqual(activity.calls.count, updates + 1, "No updates while paused")
        try c.resume()
        content = try XCTUnwrap(activity.last)
        XCTAssertEqual(activity.calls.count, updates + 2)
        XCTAssertNil(content.pausedSeconds)
        // 14.5 s of work left from now = 100.
        try assertInterval(content, 94.5, 114.5)
    }

    func testFinishShowsDoneAndEndsAfterShortDelayOnce() throws {
        let c = make()
        try c.startCountdown(workout: workout())
        while c.phaseState?.phase != .finished { try fire() }
        XCTAssertEqual(activity.calls.last, .end)
        XCTAssertEqual(activity.ended.count, 1)
        let final = try XCTUnwrap(activity.ended.first?.final)
        XCTAssertEqual(final.stage, .phase(.finished))
        XCTAssertNil(final.interval)
        XCTAssertEqual(activity.ended.first?.dismissAfter ?? 0, SessionCoordinator.liveActivityDoneDelay)
        XCTAssertGreaterThan(SessionCoordinator.liveActivityDoneDelay, 0)
        let count = activity.calls.count
        try c.stop()
        XCTAssertEqual(activity.calls.count, count, "Already ended: stop adds nothing")
    }

    func testStopEndsImmediately() throws {
        let c = make()
        try c.startCountdown(workout: workout())
        while c.currentSession == nil { try fire() }
        try c.stop()
        XCTAssertEqual(activity.calls.last, .end)
        XCTAssertNil(activity.ended.last?.final)
        XCTAssertEqual(activity.ended.last?.dismissAfter, 0)
    }

    func testStopWhilePausedEndsImmediately() throws {
        let c = make()
        try c.startCountdown(workout: workout())
        while c.currentSession == nil { try fire() }
        try c.pause()
        try c.stop()
        XCTAssertEqual(activity.ended.count, 1)
        XCTAssertNil(activity.ended.last?.final)
    }

    func testCancelCountdownEndsImmediatelyAndNewStartStartsAgain() throws {
        let c = make()
        try c.startCountdown(workout: workout())
        c.cancelCountdown()
        XCTAssertEqual(activity.calls, [.endStale, .start, .end])
        XCTAssertEqual(activity.ended.last?.dismissAfter, 0)
        try c.startCountdown(workout: workout())
        XCTAssertEqual(activity.calls, [.endStale, .start, .end, .start])
    }

    func testStartFailureAfterCountdownEndsImmediately() throws {
        let c = make()
        try c.startCountdown(workout: workout())
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: true) // save fails
        now = 3; c.refresh()
        XCTAssertNil(c.currentSession)
        XCTAssertEqual(activity.calls, [.endStale, .start, .end])
        XCTAssertNil(activity.ended.last?.final)
    }

    func testRecoveryQuestionShowsNothingUntilConfirmedAndDeclineShowsNothing() throws {
        let w = try workout()
        try SessionPersistence(url: file).save(Session(id: UUID(), workout: w, start: 0).snapshot(at: 1))
        let c = make()
        c.refresh()
        XCTAssertEqual(c.currentSession?.status, .requiresConfirmation)
        XCTAssertEqual(activity.calls, [.endStale])
        try c.confirmRecovery()
        XCTAssertEqual(activity.calls, [.endStale, .start])
        XCTAssertEqual(activity.last?.stage, .phase(.work))
        try c.stop()
        XCTAssertEqual(activity.calls, [.endStale, .start, .end])

        try SessionPersistence(url: file).save(Session(id: UUID(), workout: w, start: 0).snapshot(at: 1))
        activity = FakeLiveActivity()
        let declined = make()
        try declined.stop()
        XCTAssertEqual(activity.calls, [.endStale])
    }

    // MARK: With a workout keeper

    private func makeWithKeeper(_ keeper: LiveKeeper) -> SessionCoordinator {
        SessionCoordinator(persistence: SessionPersistence(url: file), now: { [unowned self] in now },
                           wallNow: { [unowned self] in wall + now }, workoutKeeper: keeper, ticker: ticker,
                           deferMessage: { _ in }, liveActivity: activity)
    }

    func testNoActivityWithoutWorkoutSession() throws {
        for reason in [WorkoutUnavailableReason.denied, .unsupported, .failed] {
            activity = FakeLiveActivity()
            let keeper = LiveKeeper(); keeper.prepareResult = reason
            let c = makeWithKeeper(keeper)
            try c.startCountdown(workout: workout())
            while c.currentSession == nil { try fire() }
            try c.pause(); try c.resume()
            try c.stop()
            XCTAssertEqual(activity.calls, [.endStale], "\(reason): would freeze when locked")
        }
    }

    func testActivityWithWorkoutSessionAndEndedWhenSessionFails() throws {
        let keeper = LiveKeeper()
        let c = makeWithKeeper(keeper)
        try c.startCountdown(workout: workout())
        XCTAssertEqual(activity.calls, [.endStale, .start])
        while c.currentSession == nil { try fire() }
        XCTAssertEqual(activity.calls, [.endStale, .start, .update])
        keeper.report?(.failed)
        c.refresh()
        XCTAssertEqual(activity.calls, [.endStale, .start, .update, .end])
        XCTAssertNil(activity.ended.last?.final)
    }

    func testRestartShortlyAfterFinishDismissesDoneActivityFirst() throws {
        let c = make()
        try c.startCountdown(workout: workout())
        while c.phaseState?.phase != .finished { try fire() }
        try c.stop()
        try c.startCountdown(workout: workout())
        XCTAssertEqual(Array(activity.calls.suffix(3)), [.end, .dismissFinished, .start])
        // Only once: a later restart has nothing left to dismiss.
        c.cancelCountdown()
        try c.startCountdown(workout: workout())
        XCTAssertEqual(Array(activity.calls.suffix(3)), [.start, .end, .start])
    }

    func testWithoutAdapterNothingBreaks() throws {
        let c = SessionCoordinator(persistence: SessionPersistence(url: file), now: { [unowned self] in now })
        try c.startCountdown(workout: workout())
        now = 3; c.refresh()
        XCTAssertEqual(c.phaseState?.phase, .work)
    }
}

@MainActor
private final class FakeLiveActivity: LiveActivityPresenting {
    enum Call: Equatable { case endStale, start, update, end, dismissFinished }
    var calls: [Call] = []
    var last: LiveActivityContent?
    var ended: [(final: LiveActivityContent?, dismissAfter: TimeInterval)] = []
    func endStale() { calls.append(.endStale) }
    func dismissFinished() { calls.append(.dismissFinished) }
    func start(_ content: LiveActivityContent) { calls.append(.start); last = content }
    func update(_ content: LiveActivityContent) { calls.append(.update); last = content }
    func end(_ final: LiveActivityContent?, dismissAfter: TimeInterval) {
        calls.append(.end); ended.append((final, dismissAfter))
        if let final { last = final }
    }
}

@MainActor
private final class LiveTicker: CoordinatorTicking {
    private(set) var pending: TimeInterval?
    private var action: (@MainActor () -> Void)?
    func schedule(after delay: TimeInterval, _ action: @escaping @MainActor () -> Void) {
        pending = delay; self.action = action
    }
    func cancel() { pending = nil; action = nil }
    func fire() {
        let action = action
        pending = nil; self.action = nil
        action?()
    }
}

@MainActor
private final class LiveKeeper: WorkoutSessionKeeping {
    var prepareResult: WorkoutUnavailableReason?
    var report: ((WorkoutUnavailableReason) -> Void)?
    func prepare(completion: @escaping @MainActor (WorkoutUnavailableReason?) -> Void) { completion(prepareResult) }
    func start(onUnavailable: @escaping @MainActor (WorkoutUnavailableReason) -> Void) { report = onUnavailable }
    func pause() {}
    func resume() {}
    func end() {}
}
