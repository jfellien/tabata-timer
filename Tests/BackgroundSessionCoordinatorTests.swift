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
    private var deferred: [@MainActor () -> Void] = []

    override func setUp() async throws {
        now = 0
        file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        player = TickPlayer(); link = TickLink(); keeper = FakeKeeper(); ticker = FakeTicker(); deferred = []
    }

    private func make() -> SessionCoordinator {
        SessionCoordinator(persistence: SessionPersistence(url: file), now: { [unowned self] in now },
                           watchLink: link, signalPlayer: player, wallNow: { 100 },
                           workoutKeeper: keeper, ticker: ticker,
                           deferMessage: { [unowned self] in deferred.append($0) })
    }
    private func workout() throws -> Workout {
        try Workout(id: UUID(), name: "Bg", workSeconds: 2, restSeconds: 4, rounds: 2)
    }
    /// Runs what the coordinator deferred to the next run-loop turn.
    private func flush() {
        let actions = deferred; deferred = []
        actions.forEach { $0() }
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
        XCTAssertEqual(keeper.calls, [.prepare, .start], "Session starts with countdown")
        while c.currentSession == nil { try fire() }
        XCTAssertEqual(keeper.calls, [.prepare, .start], "No second start when the run begins")
        try c.pause()
        try c.resume()
        XCTAssertEqual(keeper.calls, [.prepare, .start, .pause, .resume])
        try c.stop()
        XCTAssertEqual(keeper.calls, [.prepare, .start, .pause, .resume, .end])
    }

    func testSessionEndsOnCountdownCancel() throws {
        let c = make()
        try c.startCountdown(workout: workout())
        c.cancelCountdown()
        XCTAssertEqual(keeper.calls, [.prepare, .start, .end])
    }

    func testSessionEndsWhenFinished() throws {
        let c = make()
        try c.startCountdown(workout: workout())
        now = 3; c.refresh()
        now = 100; c.refresh()
        XCTAssertEqual(c.phaseState?.phase, .finished)
        XCTAssertEqual(keeper.calls, [.prepare, .start, .end])
        try c.stop()
        XCTAssertEqual(keeper.calls, [.prepare, .start, .end], "No second end")
    }

    func testSessionEndsWhenStartAfterCountdownFails() throws {
        let c = make()
        try c.startCountdown(workout: workout())
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: true) // save fails
        now = 3; c.refresh()
        XCTAssertNil(c.currentSession)
        XCTAssertNotNil(c.errorMessage)
        XCTAssertEqual(keeper.calls, [.prepare, .start, .end])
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

    // MARK: Authorization before countdown (I1)

    func testCountdownWaitsForAuthorizationAnswer() throws {
        keeper.defersPrepare = true
        let c = make()
        try c.startCountdown(workout: workout())
        XCTAssertNil(c.countdownRemaining, "No countdown while the Health dialog is open")
        XCTAssertEqual(player.ticks, [])
        XCTAssertTrue(c.isPreparingStart)
        XCTAssertNil(ticker.pending)
        XCTAssertNoThrow(try c.startCountdown(workout: workout()), "Second tap while preparing is ignored silently")
        XCTAssertEqual(keeper.calls, [.prepare])
        XCTAssertNil(c.errorMessage)
        now = 7 // Time spent in the dialog does not count.
        keeper.answer(nil)
        XCTAssertFalse(c.isPreparingStart)
        XCTAssertEqual(c.countdownRemaining, 3)
        XCTAssertEqual(player.ticks, [3])
        XCTAssertEqual(keeper.calls, [.prepare, .start])
        while c.currentSession == nil { try fire() }
        XCTAssertEqual(player.ticks, [3, 2, 1])
        XCTAssertEqual(player.events, [.work])
    }

    func testDeniedAuthorizationStillStartsCountdownWithoutSessionAndHintsOnce() throws {
        keeper.defersPrepare = true
        let c = make()
        try c.startCountdown(workout: workout())
        keeper.answer(.denied)
        XCTAssertEqual(c.countdownRemaining, 3, "Denial never blocks")
        XCTAssertEqual(c.errorMessage, SessionCoordinator.deniedHint)
        XCTAssertEqual(keeper.calls, [.prepare], "No session without permission")
        c.errorMessage = nil
        while c.currentSession == nil { try fire() }
        XCTAssertEqual(c.phaseState?.phase, .work)
        try c.pause(); try c.resume()
        XCTAssertEqual(keeper.calls, [.prepare])
        try c.stop()
        keeper.defersPrepare = false; keeper.prepareResult = .denied
        try c.startCountdown(workout: workout())
        XCTAssertEqual(c.countdownRemaining, 3)
        XCTAssertNil(c.errorMessage, "Hint is shown only once")
    }

    func testUnsupportedAuthorizationHintsLockText() throws {
        keeper.prepareResult = .unsupported
        let c = make()
        try c.startCountdown(workout: workout())
        XCTAssertEqual(c.countdownRemaining, 3)
        XCTAssertEqual(c.errorMessage, SessionCoordinator.unavailableHint)
    }

    func testCancelWhilePreparingStartsNothing() throws {
        keeper.defersPrepare = true
        let c = make()
        try c.startCountdown(workout: workout())
        c.cancelCountdown()
        XCTAssertFalse(c.isPreparingStart)
        keeper.answer(nil)
        XCTAssertNil(c.countdownRemaining)
        XCTAssertEqual(keeper.calls, [.prepare])
        XCTAssertEqual(player.ticks, [])
    }

    func testSessionStartFailureStillTrainsNoRetryAndFailureText() throws {
        keeper.failOnStart = true
        let c = make()
        try c.startCountdown(workout: workout())
        XCTAssertEqual(c.errorMessage, SessionCoordinator.unavailableHint)
        c.errorMessage = nil
        while c.currentSession == nil { try fire() }
        XCTAssertEqual(c.phaseState?.phase, .work, "Training starts anyway")
        try c.pause(); try c.resume()
        XCTAssertEqual(keeper.calls, [.prepare, .start], "Failed session is not paused/resumed")
        try c.stop()
        XCTAssertEqual(keeper.calls, [.prepare, .start, .end])
        try c.startCountdown(workout: workout())
        XCTAssertEqual(keeper.calls, [.prepare, .start, .end, .prepare, .start])
        XCTAssertNil(c.errorMessage, "Hint is shown only once")
    }

    func testSessionFailureDuringRunHintsAndKeepsTraining() throws {
        let c = make()
        try c.startCountdown(workout: workout())
        while c.currentSession == nil { try fire() }
        keeper.report?(.failed)
        XCTAssertEqual(c.errorMessage, SessionCoordinator.unavailableHint)
        XCTAssertEqual(c.phaseState?.phase, .work)
        XCTAssertNotNil(ticker.pending)
        try c.stop()
        XCTAssertEqual(keeper.calls, [.prepare, .start, .end])
    }

    // MARK: Preparation without time limit (device finding: the Health sheet
    // keeps the app active, so any limit closed the dialog under the user)

    /// Lets 60 s pass: the scheduled tick fires, the app stays active.
    private func letTimePass(_ c: SessionCoordinator) {
        now += 60
        if ticker.pending != nil { ticker.fire() }
        c.refresh()
    }

    func testPreparationWaitsForAnswerWithoutTimeLimit() throws {
        keeper.defersPrepare = true
        let c = make()
        try c.startCountdown(workout: workout())
        c.appActivityChanged(isActive: true) // Device: sheet open, app still active.
        letTimePass(c)
        XCTAssertTrue(c.isPreparingStart, "Still waiting for Health")
        XCTAssertNil(c.countdownRemaining, "No countdown without an answer")
        XCTAssertNil(c.errorMessage)
        XCTAssertEqual(player.ticks, [])
        XCTAssertEqual(keeper.calls, [.prepare])
    }

    func testLateAnswerAfterLongWaitStartsCountdown() throws {
        keeper.defersPrepare = true
        let c = make()
        try c.startCountdown(workout: workout())
        letTimePass(c); letTimePass(c)
        keeper.answer(nil)
        XCTAssertFalse(c.isPreparingStart)
        XCTAssertEqual(c.countdownRemaining, 3)
        XCTAssertEqual(player.ticks, [3])
        XCTAssertEqual(keeper.calls, [.prepare, .start])
        XCTAssertNil(c.errorMessage)
    }

    func testLateDenialAfterLongWaitStartsCountdownWithHint() throws {
        keeper.defersPrepare = true
        let c = make()
        try c.startCountdown(workout: workout())
        letTimePass(c)
        keeper.answer(.denied)
        XCTAssertEqual(c.countdownRemaining, 3)
        XCTAssertEqual(c.errorMessage, SessionCoordinator.deniedHint)
        XCTAssertEqual(keeper.calls, [.prepare])
    }

    func testCountdownWaitsUntilAppIsActiveAgain() throws {
        keeper.defersPrepare = true
        let c = make()
        try c.startCountdown(workout: workout())
        c.appActivityChanged(isActive: false) // Sheet still sliding away.
        keeper.answer(nil)
        XCTAssertNil(c.countdownRemaining, "No countdown while inactive")
        XCTAssertEqual(player.ticks, [])
        XCTAssertTrue(c.isPreparingStart)
        c.appActivityChanged(isActive: true)
        XCTAssertFalse(c.isPreparingStart)
        XCTAssertEqual(c.countdownRemaining, 3)
        XCTAssertEqual(player.ticks, [3])
        XCTAssertEqual(keeper.calls, [.prepare, .start])
    }

    func testDeniedAnswerWhileInactiveAlsoWaitsForActive() throws {
        keeper.defersPrepare = true
        let c = make()
        try c.startCountdown(workout: workout())
        c.appActivityChanged(isActive: false)
        keeper.answer(.denied)
        XCTAssertNil(c.countdownRemaining)
        c.appActivityChanged(isActive: true)
        XCTAssertEqual(c.countdownRemaining, 3)
        XCTAssertEqual(keeper.calls, [.prepare])
    }

    func testActivityChangesWithoutAnswerStartNothing() throws {
        keeper.defersPrepare = true
        let c = make()
        try c.startCountdown(workout: workout())
        c.appActivityChanged(isActive: false)
        c.appActivityChanged(isActive: true)
        letTimePass(c)
        XCTAssertTrue(c.isPreparingStart)
        XCTAssertNil(c.countdownRemaining)
    }

    // MARK: Dismissing messages (N1)

    func testDismissingOpenMessageKeepsFollowingHintUntilItsOwnDismissal() throws {
        keeper.prepareResult = .denied
        let c = make()
        c.errorMessage = "Andere Meldung"
        try c.startCountdown(workout: workout())
        c.dismissMessage("Andere Meldung")
        XCTAssertNil(c.errorMessage, "Dismissal is observed before the next alert")
        flush()
        XCTAssertEqual(c.errorMessage, SessionCoordinator.deniedHint)
        c.dismissMessage("Andere Meldung") // Late duplicate dismissal of the old alert.
        XCTAssertEqual(c.errorMessage, SessionCoordinator.deniedHint, "Hint stays visible")
        c.dismissMessage(SessionCoordinator.deniedHint)
        XCTAssertNil(c.errorMessage)
    }

    // MARK: Hint (I2)

    func testHintWaitsForOpenMessageAndAppearsOnce() throws {
        keeper.prepareResult = .denied
        let c = make()
        c.errorMessage = "Andere Meldung"
        try c.startCountdown(workout: workout())
        XCTAssertEqual(c.errorMessage, "Andere Meldung")
        c.errorMessage = nil
        XCTAssertNil(c.errorMessage)
        flush()
        XCTAssertEqual(c.errorMessage, SessionCoordinator.deniedHint, "Hint follows the other message")
        c.errorMessage = nil
        XCTAssertNil(c.errorMessage)
        try c.stop()
        try c.startCountdown(workout: workout())
        XCTAssertNil(c.errorMessage)
    }

    func testHintTexts() {
        XCTAssertEqual(SessionCoordinator.deniedHint, "Ohne Health-Freigabe läuft der Timer nur, solange die App geöffnet ist.")
        XCTAssertEqual(SessionCoordinator.unavailableHint, "Bei gesperrtem iPhone läuft der Timer hier nicht weiter – lass die App geöffnet.")
    }

    // MARK: Audio session (M2)

    func testAudioSessionReleasedOnceAtEveryWorkoutEnd() throws {
        let c = make()
        try c.startCountdown(workout: workout())
        c.cancelCountdown()
        XCTAssertEqual(player.audioEnded, 1, "Cancelled countdown")
        try c.startCountdown(workout: workout())
        while c.phaseState?.phase != .finished { try fire() }
        XCTAssertEqual(player.audioEnded, 2, "Finished")
        try c.stop()
        XCTAssertEqual(player.audioEnded, 2, "No second release")
        try c.startCountdown(workout: workout())
        while c.currentSession == nil { try fire() }
        try c.pause()
        XCTAssertEqual(player.audioEnded, 2, "Pause keeps the session")
        try c.stop()
        XCTAssertEqual(player.audioEnded, 3, "Stopped")
    }
}

@MainActor
private final class FakeKeeper: WorkoutSessionKeeping {
    enum Call: Equatable { case prepare, start, pause, resume, end }
    var calls: [Call] = []
    var failOnStart = false
    /// nil: answers immediately with `prepareResult`; otherwise held until `answer`.
    var defersPrepare = false
    var prepareResult: WorkoutUnavailableReason?
    private var pendingPrepare: (@MainActor (WorkoutUnavailableReason?) -> Void)?
    var report: ((WorkoutUnavailableReason) -> Void)?
    func prepare(completion: @escaping @MainActor (WorkoutUnavailableReason?) -> Void) {
        calls.append(.prepare)
        if defersPrepare { pendingPrepare = completion } else { completion(prepareResult) }
    }
    func answer(_ result: WorkoutUnavailableReason?) {
        let completion = pendingPrepare; pendingPrepare = nil
        completion?(result)
    }
    func start(onUnavailable: @escaping @MainActor (WorkoutUnavailableReason) -> Void) {
        calls.append(.start)
        report = onUnavailable
        if failOnStart { onUnavailable(.failed) }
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
    var audioEnded = 0
    func workoutAudioEnded() { audioEnded += 1 }
}

@MainActor
private final class TickLink: WatchLink {
    var signals: [WatchSignal] = []
    func publishStatus(_ status: WatchStatus) {}
    func sendLiveSignal(_ signal: WatchSignal) { signals.append(signal) }
}
