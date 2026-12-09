import XCTest
import TabataCore
@testable import TabataTimer

/// Coordinator-owned tick and workout-session lifecycle (lock-screen operation).
@MainActor
final class BackgroundSessionCoordinatorTests: XCTestCase {
    private var now: TimeInterval = 0
    private var file: URL!
    private var player: TickPlayer!
    private var link: TickLink!
    private var keeper: FakeKeeper!
    private var ticker: FakeTicker!

    override func setUp() async throws {
        now = 0
        file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        player = TickPlayer(); link = TickLink(); keeper = FakeKeeper(); ticker = FakeTicker()
    }

    private func make() -> SessionCoordinator {
        SessionCoordinator(persistence: SessionPersistence(url: file), now: { [unowned self] in now },
                           watchLink: link, signalPlayer: player, wallNow: { 100 },
                           workoutKeeper: keeper, ticker: ticker)
    }
    private func workout() throws -> Workout {
        try Workout(id: UUID(), name: "Bg", workSeconds: 2, restSeconds: 4, rounds: 2)
    }
    /// Fires the scheduled tick at its due time, as the system would.
    private func fire() throws {
        let delay = try XCTUnwrap(ticker.pending, "no tick scheduled")
        now += delay
        ticker.fire()
    }

    // MARK: Tick

    func testTickRunsCountdownAndPhasesWithoutViewExactlyOnce() throws {
        let c = make()
        XCTAssertNil(ticker.pending, "Idle: no tick")
        try c.startCountdown(workout: workout())
        XCTAssertNotNil(ticker.pending)
        while c.currentSession == nil { try fire() }
        XCTAssertEqual(player.ticks, [3, 2, 1])
        XCTAssertEqual(player.events, [.work])
        // Work 2 s → rest 4 s (beeps 3·2·1) → work → finished.
        while c.phaseState?.phase != .finished { try fire() }
        XCTAssertEqual(player.events, [.work, .rest, .work, .finished])
        XCTAssertEqual(link.signals.map(\.event), [.work, .rest, .work, .finished])
        XCTAssertEqual(player.ticks, [3, 2, 1, 3, 2, 1])
        XCTAssertNil(ticker.pending, "Finished: tick stops")
    }

    func testTickStopsWhilePausedAndResumesAndStopsOnStopAndCancel() throws {
        let c = make()
        try c.startCountdown(workout: workout())
        c.cancelCountdown()
        XCTAssertNil(ticker.pending)
        try c.startCountdown(workout: workout())
        while c.currentSession == nil { try fire() }
        XCTAssertNotNil(ticker.pending)
        try c.pause()
        XCTAssertNil(ticker.pending)
        try c.resume()
        XCTAssertNotNil(ticker.pending)
        try c.stop()
        XCTAssertNil(ticker.pending)
    }

    func testTickDelayIsJustBehindDisplayBoundary() throws {
        let c = make()
        try c.startCountdown(workout: workout())
        now = 0.4; c.refresh()
        XCTAssertEqual(ticker.pending ?? 0, 0.615, accuracy: 0.0001)
    }

    // MARK: Workout session

    func testSessionLifecycleStartPauseResumeStop() throws {
        let c = make()
        XCTAssertEqual(keeper.calls, [])
        try c.startCountdown(workout: workout())
        XCTAssertEqual(keeper.calls, [.start], "Session starts with countdown")
        while c.currentSession == nil { try fire() }
        XCTAssertEqual(keeper.calls, [.start], "No second start when the run begins")
        try c.pause()
        try c.resume()
        XCTAssertEqual(keeper.calls, [.start, .pause, .resume])
        try c.stop()
        XCTAssertEqual(keeper.calls, [.start, .pause, .resume, .end])
    }

    func testSessionEndsOnCountdownCancel() throws {
        let c = make()
        try c.startCountdown(workout: workout())
        c.cancelCountdown()
        XCTAssertEqual(keeper.calls, [.start, .end])
    }

    func testSessionEndsWhenFinished() throws {
        let c = make()
        try c.startCountdown(workout: workout())
        now = 3; c.refresh()
        now = 100; c.refresh()
        XCTAssertEqual(c.phaseState?.phase, .finished)
        XCTAssertEqual(keeper.calls, [.start, .end])
        try c.stop()
        XCTAssertEqual(keeper.calls, [.start, .end], "No second end")
    }

    func testSessionEndsWhenStartAfterCountdownFails() throws {
        let c = make()
        try c.startCountdown(workout: workout())
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: true) // save fails
        now = 3; c.refresh()
        XCTAssertNil(c.currentSession)
        XCTAssertNotNil(c.errorMessage)
        XCTAssertEqual(keeper.calls, [.start, .end])
        XCTAssertNil(ticker.pending)
    }

    func testRecoveryStartsNoSessionUntilConfirmed() throws {
        let w = try workout()
        try SessionPersistence(url: file).save(Session(id: UUID(), workout: w, start: 0).snapshot(at: 1))
        let c = make()
        c.refresh()
        XCTAssertEqual(c.currentSession?.status, .requiresConfirmation)
        XCTAssertEqual(keeper.calls, [])
        XCTAssertNil(ticker.pending)
        try c.confirmRecovery()
        XCTAssertEqual(keeper.calls, [.start])
        XCTAssertNotNil(ticker.pending)
        try c.stop()
        XCTAssertEqual(keeper.calls, [.start, .end])
    }

    func testRecoveryDeclinedStartsNoSession() throws {
        let w = try workout()
        try SessionPersistence(url: file).save(Session(id: UUID(), workout: w, start: 0).snapshot(at: 1))
        let c = make()
        try c.stop()
        XCTAssertEqual(keeper.calls, [])
    }

    func testDeniedSessionStillTrainsAndHintsOnce() throws {
        keeper.failOnStart = true
        let c = make()
        try c.startCountdown(workout: workout())
        XCTAssertEqual(c.errorMessage, SessionCoordinator.backgroundUnavailableHint)
        c.errorMessage = nil
        while c.currentSession == nil { try fire() }
        XCTAssertEqual(c.phaseState?.phase, .work, "Training starts anyway")
        XCTAssertEqual(keeper.calls, [.start], "No retry within the same run")
        try c.pause(); try c.resume()
        XCTAssertEqual(keeper.calls, [.start], "Failed session is not paused/resumed")
        try c.stop()
        XCTAssertEqual(keeper.calls, [.start, .end])
        try c.startCountdown(workout: workout())
        XCTAssertEqual(keeper.calls, [.start, .end, .start])
        XCTAssertNil(c.errorMessage, "Hint is shown only once")
    }

    func testSessionFailureDuringRunHintsAndKeepsTraining() throws {
        let c = make()
        try c.startCountdown(workout: workout())
        while c.currentSession == nil { try fire() }
        keeper.report?()
        XCTAssertEqual(c.errorMessage, SessionCoordinator.backgroundUnavailableHint)
        XCTAssertEqual(c.phaseState?.phase, .work)
        XCTAssertNotNil(ticker.pending)
        try c.stop()
        XCTAssertEqual(keeper.calls, [.start, .end])
    }
}

@MainActor
private final class FakeKeeper: WorkoutSessionKeeping {
    enum Call: Equatable { case start, pause, resume, end }
    var calls: [Call] = []
    var failOnStart = false
    var report: (() -> Void)?
    func start(onUnavailable: @escaping @MainActor () -> Void) {
        calls.append(.start)
        report = onUnavailable
        if failOnStart { onUnavailable() }
    }
    func pause() { calls.append(.pause) }
    func resume() { calls.append(.resume) }
    func end() { calls.append(.end) }
}

@MainActor
private final class FakeTicker: CoordinatorTicking {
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
private final class TickPlayer: PhoneSignalPlaying {
    var events: [Phase] = []
    var ticks: [Int] = []
    func play(_ event: Phase) { events.append(event) }
    func playCountdownTick(_ number: Int) { ticks.append(number) }
}

@MainActor
private final class TickLink: WatchLink {
    var signals: [WatchSignal] = []
    func publishStatus(_ status: WatchStatus) {}
    func sendLiveSignal(_ signal: WatchSignal) { signals.append(signal) }
}
