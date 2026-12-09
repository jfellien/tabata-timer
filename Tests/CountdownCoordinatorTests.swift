import XCTest
import TabataCore
@testable import TabataTimer

@MainActor
final class CountdownCoordinatorTests: XCTestCase {
    private var now: TimeInterval = 0
    private var file: URL!
    private var player: RecordingPlayer!
    private var link: RecordingLink!
    private var screen: RecordingScreen!

    override func setUp() async throws {
        now = 0
        file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        player = RecordingPlayer(); link = RecordingLink(); screen = RecordingScreen()
    }

    private func make() -> SessionCoordinator {
        SessionCoordinator(persistence: SessionPersistence(url: file), now: { [unowned self] in now },
                           watchLink: link, signalPlayer: player, wallNow: { 100 }, screenAwake: screen)
    }
    private func workout() throws -> Workout {
        try Workout(id: UUID(), name: "Count", workSeconds: 20, restSeconds: 10, rounds: 2)
    }

    func testCountdownBeepsEachNumberOnceThenStartsWithOneWorkSignal() throws {
        let c = make()
        XCTAssertFalse(screen.isIdleTimerDisabled)
        try c.startCountdown(workout: workout())
        XCTAssertEqual(c.countdownRemaining, 3)
        XCTAssertNil(c.currentSession)
        XCTAssertNil(try SessionPersistence(url: file).load(), "Countdown is not persisted")
        XCTAssertEqual(player.ticks, [3])
        XCTAssertTrue(screen.isIdleTimerDisabled)
        XCTAssertEqual(link.statuses.last?.state ?? .idle, .idle)
        now = 0.5; c.refresh(); c.refresh()
        XCTAssertEqual(player.ticks, [3])
        now = 1.0; c.refresh(); c.refresh()
        XCTAssertEqual(c.countdownRemaining, 2)
        now = 2.2; c.refresh()
        XCTAssertEqual(c.countdownRemaining, 1)
        XCTAssertEqual(player.ticks, [3, 2, 1])
        XCTAssertTrue(player.events.isEmpty); XCTAssertTrue(link.signals.isEmpty)
        now = 3.0; c.refresh(); c.refresh()
        XCTAssertNil(c.countdownRemaining)
        XCTAssertEqual(c.phaseState?.phase, .work)
        XCTAssertEqual(c.phaseState?.remainingSeconds, 20)
        XCTAssertNotNil(try SessionPersistence(url: file).load())
        XCTAssertEqual(player.events, [.work])
        XCTAssertEqual(link.signals.map(\.event), [.work])
        XCTAssertEqual(link.signals.first?.status, link.statuses.last)
        XCTAssertEqual(link.statuses.last?.state, .running)
        XCTAssertEqual(player.ticks, [3, 2, 1])
        XCTAssertTrue(screen.isIdleTimerDisabled)
        now = 4; c.refresh()
        XCTAssertEqual(player.events, [.work])
        XCTAssertEqual(c.phaseState?.remainingSeconds, 19)
    }

    func testStartTimeIsCountdownEndAndMissedBeepsAreNotReplayed() throws {
        let c = make()
        try c.startCountdown(workout: workout())
        now = 2.5; c.refresh()
        XCTAssertEqual(player.ticks, [3, 1])
        now = 8; c.refresh()
        XCTAssertEqual(player.ticks, [3, 1])
        XCTAssertEqual(c.phaseState?.remainingSeconds, 15)
        XCTAssertEqual(player.events.count, 1)
        XCTAssertEqual(link.signals.count, 1)
    }

    func testJumpOverWholeCountdownPlaysNoBeepButOneStartSignal() throws {
        let c = make()
        try c.startCountdown(workout: workout())
        now = 5; c.refresh()
        XCTAssertEqual(player.ticks, [3])
        XCTAssertEqual(player.events, [.work])
        XCTAssertEqual(link.signals.count, 1)
    }

    func testCancelDuringCountdownCreatesNoSessionNoSignal() throws {
        let c = make()
        try c.startCountdown(workout: workout())
        XCTAssertThrowsError(try c.startCountdown(workout: workout()))
        XCTAssertThrowsError(try c.pause())
        now = 1.5; c.refresh()
        c.cancelCountdown()
        XCTAssertNil(c.countdownRemaining)
        XCTAssertFalse(screen.isIdleTimerDisabled)
        now = 10; c.refresh()
        XCTAssertNil(c.currentSession)
        XCTAssertNil(try SessionPersistence(url: file).load())
        XCTAssertTrue(player.events.isEmpty); XCTAssertTrue(link.signals.isEmpty)
        XCTAssertEqual(player.ticks, [3, 2])
        XCTAssertTrue(link.statuses.allSatisfy { $0.state == .idle })
        // Stop also cancels a countdown.
        try c.startCountdown(workout: workout())
        try c.stop()
        now = 20; c.refresh()
        XCTAssertNil(c.currentSession); XCTAssertNil(c.countdownRemaining)
        XCTAssertFalse(screen.isIdleTimerDisabled)
    }

    func testScreenStaysAwakeWhilePausedAndReleasesWhenFinishedOrStopped() throws {
        let c = make()
        try c.startCountdown(workout: workout())
        now = 3; c.refresh()
        try c.pause()
        XCTAssertTrue(screen.isIdleTimerDisabled)
        try c.resume()
        now = 53; c.refresh()
        XCTAssertEqual(c.phaseState?.phase, .finished)
        XCTAssertFalse(screen.isIdleTimerDisabled)
        try c.stop()
        XCTAssertFalse(screen.isIdleTimerDisabled)
    }

    func testRecoveryQuestionKeepsScreenAwakeAndRecoveryHasNoSignal() throws {
        let session = try Session(id: UUID(), workout: workout(), start: 0)
        try SessionPersistence(url: file).save(session.snapshot(at: 7))
        let c = make()
        XCTAssertEqual(c.currentSession?.status, .requiresConfirmation)
        XCTAssertTrue(screen.isIdleTimerDisabled)
        try c.confirmRecovery()
        XCTAssertTrue(screen.isIdleTimerDisabled)
        XCTAssertTrue(player.events.isEmpty); XCTAssertTrue(link.signals.isEmpty)
        try c.stop()
        XCTAssertFalse(screen.isIdleTimerDisabled)
    }

    func testCountdownDisplayShowsZeroWithFullRingBeforeStart() throws {
        let c = make()
        try c.startCountdown(workout: workout())
        XCTAssertEqual(c.countdownDisplay, 3)
        now = 0.1; c.refresh()
        XCTAssertEqual(c.countdownDisplay, 2)
        XCTAssertEqual(player.ticks, [3], "Töne zeitlich unverändert")
        now = 1.5; c.refresh()
        XCTAssertEqual(c.countdownDisplay, 1)
        XCTAssertEqual(player.ticks, [3, 2])
        now = 2.5; c.refresh()
        XCTAssertEqual(c.countdownDisplay, 0)
        XCTAssertNil(c.currentSession)
        XCTAssertEqual(player.ticks, [3, 2, 1])
        now = 3; c.refresh()
        XCTAssertNil(c.countdownDisplay)
        XCTAssertEqual(c.phaseState?.displayRemainingSeconds, 20)
    }

    // MARK: Ausrichtung des Anzeige-Takts

    func testTimeUntilNextDisplayChange() throws {
        let c = make()
        XCTAssertNil(c.timeUntilNextDisplayChange(), "Kein Training: kein Takt")
        try c.startCountdown(workout: workout())
        XCTAssertEqual(try XCTUnwrap(c.timeUntilNextDisplayChange()), 1.0, accuracy: 1e-9)
        now = 0.25
        XCTAssertEqual(try XCTUnwrap(c.timeUntilNextDisplayChange()), 0.75, accuracy: 1e-9)
        now = 3; c.refresh()
        XCTAssertEqual(try XCTUnwrap(c.timeUntilNextDisplayChange()), 1.0, accuracy: 1e-9, "An Grenze")
        now = 3.3
        XCTAssertEqual(try XCTUnwrap(c.timeUntilNextDisplayChange()), 0.7, accuracy: 1e-9)
        try c.pause()
        XCTAssertNil(c.timeUntilNextDisplayChange(), "Pausiert: kein Takt")
        try c.resume()
        now = 53.5; c.refresh()
        XCTAssertEqual(c.phaseState?.phase, .finished)
        XCTAssertNil(c.timeUntilNextDisplayChange(), "Geschafft: kein Takt")
    }

    func testRecoveryQuestionHasNoTick() throws {
        try SessionPersistence(url: file).save(Session(id: UUID(), workout: workout(), start: 0).snapshot(at: 7))
        XCTAssertNil(make().timeUntilNextDisplayChange())
    }

    func testPersistenceAtMostOncePerSecond() throws {
        let c = try running(Workout(id: UUID(), name: "P", workSeconds: 20, restSeconds: 10, rounds: 2))
        now = 5; c.refresh()
        XCTAssertEqual(try savedElapsed(), 5, accuracy: 1e-9)
        now = 5.4; c.refresh()
        now = 5.9; c.refresh()
        XCTAssertEqual(try savedElapsed(), 5, accuracy: 1e-9, "Feiner Refresh persistiert nicht häufiger")
        now = 6.0; c.refresh()
        XCTAssertEqual(try savedElapsed(), 6, accuracy: 1e-9)
        try c.pause()
        XCTAssertEqual(try savedElapsed(), 6, accuracy: 1e-9, "Steuerung persistiert weiterhin sofort")
    }

    private func savedElapsed() throws -> TimeInterval {
        let object = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any]
        let snapshot = try XCTUnwrap(object?["snapshot"] as? [String: Any])
        return try XCTUnwrap(snapshot["elapsed"] as? Double)
    }

    // MARK: Pausen-Countdown (Pause und Erholung)

    private func running(_ w: Workout) throws -> SessionCoordinator {
        let c = make()
        try c.start(workout: w) // Sofortstart ohne Start-Countdown, Start bei 0.
        return c
    }
    private func step(_ c: SessionCoordinator, _ times: ClosedRange<Int>) {
        for t in times { now = TimeInterval(t); c.refresh(); c.refresh() }
    }

    func testRestBeepsLastThreeSecondsOnceThenOneWorkSignal() throws {
        let c = try running(Workout(id: UUID(), name: "R", workSeconds: 20, restSeconds: 10, rounds: 2))
        step(c, 0...26)
        XCTAssertEqual(player.ticks, [], "Work und frühe Pause piepen nicht")
        step(c, 27...29)
        XCTAssertEqual(player.ticks, [3, 2, 1])
        XCTAssertEqual(player.events, [.rest])
        step(c, 30...31)
        XCTAssertEqual(player.ticks, [3, 2, 1])
        XCTAssertEqual(player.events, [.rest, .work])
        step(c, 32...50)
        XCTAssertEqual(player.ticks, [3, 2, 1], "Work-Phase ohne Töne")
        XCTAssertEqual(player.events, [.rest, .work, .finished])
        XCTAssertEqual(link.signals.count, 3, "Keine zusätzlichen Watch-Nachrichten")
    }

    func testRecoveryAndEachRoundAndCycleBeepOwnCountdown() throws {
        let c = try running(Workout(id: UUID(), name: "Z", workSeconds: 20, restSeconds: 10, rounds: 2,
                                    cycles: 2, recoverySeconds: 30))
        // Zyklus: W20 R10 W20 | Erholung 30 | W20 R10 W20 = 160 s
        step(c, 0...160)
        XCTAssertEqual(player.ticks, [3, 2, 1, 3, 2, 1, 3, 2, 1], "Pause Z1, Erholung, Pause Z2")
        XCTAssertEqual(player.events, [.rest, .work, .recovery, .work, .rest, .work, .finished])
    }

    func testJumpPlaysOnlyCurrentNumber() throws {
        let c = try running(Workout(id: UUID(), name: "J", workSeconds: 20, restSeconds: 10, rounds: 2))
        step(c, 0...25)
        now = 29; c.refresh()
        XCTAssertEqual(player.ticks, [1])
    }

    func testPauseDuringBeepDoesNotRepeatAfterResume() throws {
        let c = try running(Workout(id: UUID(), name: "P", workSeconds: 20, restSeconds: 10, rounds: 2))
        step(c, 0...28)
        XCTAssertEqual(player.ticks, [3, 2])
        try c.pause()
        now = 100; c.refresh()
        try c.resume(); c.refresh()
        XCTAssertEqual(player.ticks, [3, 2])
        now = 101; c.refresh()
        XCTAssertEqual(player.ticks, [3, 2, 1])
    }

    func testShortRestBeepsOnlyAvailableSeconds() throws {
        let c = try running(Workout(id: UUID(), name: "S", workSeconds: 20, restSeconds: 2, rounds: 2))
        step(c, 0...22)
        XCTAssertEqual(player.ticks, [2, 1])
    }

    func testUnconfirmedRecoveryDoesNotBeep() throws {
        let w = try Workout(id: UUID(), name: "U", workSeconds: 20, restSeconds: 10, rounds: 2)
        try SessionPersistence(url: file).save(Session(id: UUID(), workout: w, start: 0).snapshot(at: 28))
        let c = make()
        c.refresh()
        XCTAssertEqual(player.ticks, [])
    }
}

@MainActor
private final class RecordingPlayer: PhoneSignalPlaying {
    var events: [Phase] = []
    var ticks: [Int] = []
    func play(_ event: Phase) { events.append(event) }
    func playCountdownTick(_ number: Int) { ticks.append(number) }
}

@MainActor
private final class RecordingLink: WatchLink {
    var statuses: [WatchStatus] = []
    var signals: [WatchSignal] = []
    func publishStatus(_ status: WatchStatus) { statuses.append(status) }
    func sendLiveSignal(_ signal: WatchSignal) { signals.append(signal) }
}

@MainActor
private final class RecordingScreen: ScreenAwakeControlling {
    var isIdleTimerDisabled = false
}
