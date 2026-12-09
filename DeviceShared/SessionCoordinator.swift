import Foundation
import Combine
import TabataCore

@MainActor
protocol PhoneSignalPlaying: AnyObject {
    func play(_ event: Phase)
    /// Short bright beep for the 3-2-1 start countdown.
    func playCountdownTick(_ number: Int)
}

extension PhoneSignalPlaying {
    func playCountdownTick(_ number: Int) {}
}

/// Keeps the display awake while a workout is active (foreground only).
@MainActor
protocol ScreenAwakeControlling: AnyObject {
    var isIdleTimerDisabled: Bool { get set }
}

/// Keeps the app running in the background (e.g. a HealthKit workout session)
/// while a workout is active. Failures and denials are reported once per
/// start via `onUnavailable`; they never block the timer.
@MainActor
protocol WorkoutSessionKeeping: AnyObject {
    func start(onUnavailable: @escaping @MainActor () -> Void)
    func pause()
    func resume()
    func end()
}

/// Single pending one-shot tick; scheduling replaces the previous one.
@MainActor
protocol CoordinatorTicking: AnyObject {
    func schedule(after delay: TimeInterval, _ action: @escaping @MainActor () -> Void)
    func cancel()
}

/// The iPhone owns the monotonic timer. Adapters receive observations only;
/// transport failures never become timer-control or persistence errors.
@MainActor
final class SessionCoordinator: ObservableObject {
    @Published private(set) var currentSession: Session?
    @Published private(set) var phaseState: PhaseState?
    @Published var errorMessage: String?
    /// Seconds left in the non-persisted start countdown (3, 2, 1); nil otherwise.
    @Published private(set) var countdownRemaining: Int?
    /// Displayed countdown number: 3 only at the exact start, then 2 · 1 · 0
    /// (0 for the whole last second). Beeps keep following `countdownRemaining`.
    @Published private(set) var countdownDisplay: Int?
    static let countdownSeconds = 3
    private var countdown: (workout: Workout, end: TimeInterval)?
    private let screenAwake: ScreenAwakeControlling?
    private let workoutKeeper: WorkoutSessionKeeping?
    private let ticker: CoordinatorTicking?
    private enum KeeperState { case none, running, paused, failed }
    private var keeperState: KeeperState = .none
    private var backgroundHintShown = false
    var countdownWorkout: Workout? { countdown?.workout }
    /// Identity of the last rest/recovery countdown beep (iPhone only).
    private struct BreakTick: Equatable { let sessionID: UUID; let cycle: Int; let round: Int; let phase: Phase; let number: Int }
    private var lastBreakTick: BreakTick?
    private let persistence: SessionPersistence
    private let now: () -> TimeInterval
    private var loadFailed = false
    private let watchLink: WatchLink?
    private let signalPlayer: PhoneSignalPlaying?
    private let wallNow: () -> TimeInterval
    private let generation = UUID()
    private var revisionSequence: UInt64 = 0
    private var lastPublishedStatus: WatchStatus?
    #if DEBUG
    private final class TestClock { var time: TimeInterval = 0 }
    private var testClock: TestClock?
    var hasTestClock: Bool { testClock != nil }
    func advanceTestClock() {
        guard let testClock else { return }
        testClock.time += 10
        refresh()
    }
    /// Advances the frozen test clock exactly to the end of the countdown.
    func skipTestCountdown() {
        guard let testClock, let countdown else { return }
        testClock.time = countdown.end
        refresh()
    }
    #endif

    init(persistence: SessionPersistence = SessionPersistence(), now: (() -> TimeInterval)? = nil,
         watchLink: WatchLink? = nil, signalPlayer: PhoneSignalPlaying? = nil,
         wallNow: @escaping () -> TimeInterval = { Date().timeIntervalSince1970 },
         screenAwake: ScreenAwakeControlling? = nil,
         workoutKeeper: WorkoutSessionKeeping? = nil, ticker: CoordinatorTicking? = nil) {
        self.persistence = persistence
        self.screenAwake = screenAwake
        self.workoutKeeper = workoutKeeper
        self.ticker = ticker
        self.watchLink = watchLink
        self.signalPlayer = signalPlayer
        self.wallNow = wallNow
        let clock = MonotonicTimeSource()
        #if DEBUG
        if now == nil, ProcessInfo.processInfo.environment["UI_TEST_TOKEN"] != nil,
           ProcessInfo.processInfo.environment["UI_TEST_CLOCK"] == "1" {
            let testClock = TestClock()
            self.testClock = testClock
            self.now = { testClock.time }
        } else {
            self.now = now ?? { clock.now() }
        }
        #else
        self.now = now ?? { clock.now() }
        #endif
        do { currentSession = try persistence.load(); updateState() }
        catch { loadFailed = true; errorMessage = "Sitzung konnte nicht geladen werden: \(error.localizedDescription)" }
    }

    /// Begins the 3-second countdown. Nothing is persisted and no Watch status
    /// changes until the countdown ends; the session then starts exactly at
    /// the countdown end.
    func startCountdown(workout: Workout) throws {
        guard !loadFailed, currentSession == nil, countdown == nil else { throw ControlError.unavailable }
        _ = try Session(id: UUID(), workout: workout, start: 0) // Validate before counting down.
        countdown = (workout, now() + TimeInterval(Self.countdownSeconds))
        countdownRemaining = Self.countdownSeconds
        countdownDisplay = Self.countdownSeconds
        signalPlayer?.playCountdownTick(Self.countdownSeconds)
        updateScreenAwake()
    }

    func cancelCountdown() {
        guard countdown != nil else { return }
        countdown = nil
        countdownRemaining = nil
        countdownDisplay = nil
        updateScreenAwake()
    }

    /// Observes the countdown: each number beeps once when observed; numbers
    /// skipped by a time jump are not replayed.
    private func refreshCountdown() {
        guard let countdown else { return }
        let left = countdown.end - now()
        let remaining = Int(left.rounded(.up))
        if remaining > 0 {
            let display = left >= Double(Self.countdownSeconds) ? Self.countdownSeconds : max(0, remaining - 1)
            if countdownDisplay != display { countdownDisplay = display }
            guard let shown = countdownRemaining, remaining < shown else { return }
            countdownRemaining = remaining
            signalPlayer?.playCountdownTick(remaining)
            return
        }
        self.countdown = nil
        countdownRemaining = nil
        countdownDisplay = nil
        do {
            try begin(workout: countdown.workout, at: countdown.end)
        } catch {
            errorMessage = "Training konnte nicht gestartet werden: \(error.localizedDescription)"
            updateScreenAwake()
            return
        }
        // The start is the one observed transition: same signal path as any phase change.
        guard let session = currentSession, let phaseState, let status = lastPublishedStatus else { return }
        signalPlayer?.play(phaseState.phase)
        watchLink?.sendLiveSignal(WatchSignal(id: UUID(), sessionID: session.id, event: phaseState.phase,
                                             round: phaseState.round, cycle: phaseState.cycle,
                                             statusRevision: status.revision, sentAt: wallNow(), status: status))
    }

    /// Immediate start without countdown or signal (baseline only).
    func start(workout: Workout) throws {
        guard countdown == nil else { throw ControlError.unavailable }
        try begin(workout: workout, at: now())
    }

    private func begin(workout: Workout, at start: TimeInterval) throws {
        guard !loadFailed, currentSession == nil else { throw ControlError.unavailable }
        let session = try Session(id: UUID(), workout: workout, start: start)
        try persistence.save(session.snapshot(at: now()))
        currentSession = session
        updateState()
    }

    func pause() throws {
        guard var session = currentSession, phaseState?.phase != .finished else { throw ControlError.unavailable }
        let time = now()
        try session.pause(at: time)
        try persistence.save(session.snapshot(at: time))
        currentSession = session
        updateState()
    }

    func resume() throws {
        guard var session = currentSession, phaseState?.phase != .finished else { throw ControlError.unavailable }
        let time = now()
        try session.resume(at: time)
        try persistence.save(session.snapshot(at: time))
        currentSession = session
        updateState()
    }

    /// Explicitly resume from the last checkpoint, without estimating absent time.
    func confirmRecovery() throws {
        guard var session = currentSession else { throw ControlError.unavailable }
        let time = now()
        let checkpoint = try session.snapshot(at: time)
        try session.confirmRecovery(elapsed: checkpoint.elapsed, at: time)
        try persistence.save(session.snapshot(at: time))
        currentSession = session
        updateState()
    }

    func stop() throws {
        guard !loadFailed else { throw ControlError.unavailable }
        cancelCountdown()
        try persistence.save(nil)
        currentSession = nil
        updateState()
    }

    /// Seconds until the displayed number next changes (display changes just
    /// after each whole second of elapsed time). nil when nothing ticks:
    /// no workout, paused, finished or awaiting recovery confirmation.
    func timeUntilNextDisplayChange() -> TimeInterval? {
        if let countdown {
            let left = max(0, countdown.end - now())
            let fraction = left - left.rounded(.down)
            return fraction > 0 ? fraction : min(1, max(left, 0.001))
        }
        guard let session = currentSession, session.status == .running,
              phaseState?.phase != .finished,
              let elapsed = try? session.snapshot(at: now()).elapsed else { return nil }
        let fraction = elapsed - elapsed.rounded(.down)
        return fraction > 0 ? 1 - fraction : 1
    }

    /// Whole elapsed second of the last periodic checkpoint: aligned refreshes
    /// may come more often, the checkpoint is still written at most once per second.
    private var lastPersistedSecond: Int?

    func refresh() {
        defer { scheduleTick() }
        if countdown != nil { refreshCountdown(); return }
        updateState()
        guard let session = currentSession, session.status == .running,
              let snapshot = try? session.snapshot(at: now()) else { return }
        let second = Int(snapshot.elapsed.rounded(.down))
        guard second != lastPersistedSecond else { return }
        do { try persistence.save(snapshot); lastPersistedSecond = second }
        catch { errorMessage = "Sitzung konnte nicht gespeichert werden: \(error.localizedDescription)" }
    }

    /// Last 3 displayed seconds of rest/recovery: one beep per number, only
    /// while running and confirmed; skipped numbers are not replayed.
    private func playBreakTickIfNeeded() {
        guard let session = currentSession, session.status == .running, let state = phaseState,
              state.phase == .rest || state.phase == .recovery,
              (1...3).contains(state.remainingSeconds) else { return }
        let tick = BreakTick(sessionID: session.id, cycle: state.cycle, round: state.round,
                             phase: state.phase, number: state.remainingSeconds)
        guard tick != lastBreakTick else { return }
        lastBreakTick = tick
        signalPlayer?.playCountdownTick(tick.number)
    }

    /// Screen-awake (foreground), workout session (background) and the
    /// coordinator tick all follow the same state.
    private func updateScreenAwake() {
        let active = countdown != nil || (currentSession != nil && phaseState?.phase != .finished)
        if screenAwake?.isIdleTimerDisabled != active { screenAwake?.isIdleTimerDisabled = active }
        updateWorkoutSession()
        scheduleTick()
    }

    /// Coordinator-owned tick just behind the next display/phase boundary;
    /// independent of any view, so signals also fire in the background.
    /// One pending tick at most: rescheduling replaces it, nil cancels.
    private func scheduleTick() {
        guard let ticker else { return }
        guard let wait = timeUntilNextDisplayChange() else { ticker.cancel(); return }
        // Small epsilon behind the boundary; bounds against busy loop or stalls.
        ticker.schedule(after: min(max(wait + 0.015, 0.02), 1.05)) { [weak self] in self?.refresh() }
    }

    /// Countdown and confirmed running → session runs; paused → paused;
    /// idle, finished or awaiting recovery confirmation → no session.
    /// A paused session restored at launch starts no session until resumed.
    private func updateWorkoutSession() {
        guard let workoutKeeper else { return }
        enum Desired { case none, running, paused }
        let desired: Desired
        if countdown != nil { desired = .running }
        else if let session = currentSession, phaseState != nil, phaseState?.phase != .finished {
            switch session.status {
            case .running: desired = .running
            case .paused: desired = .paused
            case .requiresConfirmation: desired = .none
            }
        } else { desired = .none }

        switch (keeperState, desired) {
        case (.none, .running):
            keeperState = .running
            workoutKeeper.start { [weak self] in self?.workoutSessionUnavailable() }
        case (.running, .paused): keeperState = .paused; workoutKeeper.pause()
        case (.paused, .running): keeperState = .running; workoutKeeper.resume()
        case (.running, .none), (.paused, .none), (.failed, .none):
            keeperState = .none; workoutKeeper.end()
        default: break
        }
    }

    /// Denied, unsupported or failed: training continues in the foreground;
    /// one subtle hint per app run, no retry until the workout ends.
    private func workoutSessionUnavailable() {
        guard keeperState == .running || keeperState == .paused else { return }
        keeperState = .failed
        guard !backgroundHintShown else { return }
        backgroundHintShown = true
        if errorMessage == nil { errorMessage = Self.backgroundUnavailableHint }
    }

    private func updateState() {
        defer { updateScreenAwake() }
        let previousPhase = phaseState
        let previousSessionID = lastPublishedStatus?.sessionID
        if let session = currentSession, session.status != .requiresConfirmation {
            do { phaseState = try session.state(at: now()) }
            catch { phaseState = nil; errorMessage = "Zeit konnte nicht gelesen werden: \(error.localizedDescription)" }
        } else { phaseState = nil }
        playBreakTickIfNeeded()

        let state: WatchStatus.State
        let confirmed = currentSession == nil || (currentSession?.status != .requiresConfirmation && phaseState != nil)
        if currentSession == nil { state = .idle }
        else if phaseState?.phase == .finished { state = .finished }
        else if currentSession?.status != .running || !confirmed { state = .paused }
        else { state = .running }

        // Countdown ticks do not create revisions or signals. Include round and
        // cycle in transition identity: a delayed observation may land in work
        // again, and round numbers repeat in every cycle.
        let old = lastPublishedStatus
        let changed = old == nil || old?.sessionID != currentSession?.id || old?.state != state ||
            old?.phase != phaseState?.phase || old?.round != phaseState?.round ||
            old?.cycle != phaseState?.cycle || old?.isTimeConfirmed != confirmed
        guard changed else { return }
        revisionSequence += 1
        let revision = WatchStatusRevision(generation: generation, sequence: revisionSequence)
        let status = WatchStatus(sessionID: currentSession?.id, state: state, phase: phaseState?.phase,
                                 round: phaseState?.round, cycle: phaseState?.cycle,
                                 cycleCount: currentSession?.workout.cycles, revision: revision, generatedAt: wallNow(),
                                 isTimeConfirmed: confirmed)
        lastPublishedStatus = status
        watchLink?.publishStatus(status)

        guard let previousPhase, let phaseState, let session = currentSession,
              previousSessionID == session.id,
              previousPhase.phase != phaseState.phase || previousPhase.round != phaseState.round ||
                previousPhase.cycle != phaseState.cycle else { return }
        // Exactly one observed transition, no iteration through absent phases.
        // Status publication itself never produces output; both adapters receive
        // the same local transition independently of Watch availability.
        signalPlayer?.play(phaseState.phase)
        watchLink?.sendLiveSignal(WatchSignal(id: UUID(), sessionID: session.id, event: phaseState.phase,
                                             round: phaseState.round, cycle: phaseState.cycle, statusRevision: revision, sentAt: wallNow(), status: status))
    }

    static let backgroundUnavailableHint = "Ohne Health-Freigabe läuft der Timer nur, solange die App geöffnet ist."

    enum ControlError: LocalizedError {
        case unavailable
        var errorDescription: String? { "Diese Aktion ist gerade nicht möglich." }
    }
}
