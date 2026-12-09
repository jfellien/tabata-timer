import XCTest
import TabataCore
@testable import TabataTimer

@MainActor
final class LiveWatchCoordinatorTests: XCTestCase {
    func testOneSignalPerObservedTransitionAndEndOnBothDevices() throws {
        let transport = FakeWatchTransport()
        let bridge = WatchConnectivityBridge(transport: transport, wallNow: { 100 })
        let player = FakeSignalPlayer()
        var now: TimeInterval = 0
        let coordinator = makeCoordinator(now: { now }, link: bridge, player: player)
        try coordinator.start(workout: workout())
        XCTAssertTrue(transport.signals.isEmpty)
        now = 20; coordinator.refresh(); coordinator.refresh()
        XCTAssertEqual(transport.signals.map(\.event), [.rest])
        XCTAssertEqual(player.events, [.rest])
        now = 30; coordinator.refresh()
        now = 50; coordinator.refresh(); coordinator.refresh()
        XCTAssertEqual(transport.signals.map(\.event), [.rest, .work, .finished])
        XCTAssertEqual(player.events, [.rest, .work, .finished])
        XCTAssertEqual(transport.statuses.last?.cycleCount, 1)
        XCTAssertEqual(transport.statuses.last?.state, .finished)
        XCTAssertEqual(transport.signals.last?.statusRevision, transport.statuses.last?.revision)
        XCTAssertEqual(transport.signals.last?.status, transport.statuses.last)
        // Deterministic live-first delivery: do not deliver any saved context.
        var gate = LiveWatchSignalGate()
        XCTAssertTrue(gate.accept(try XCTUnwrap(transport.signals.last), receivedAt: 101))
        gate.updateStatus(try XCTUnwrap(transport.statuses.last))
        XCTAssertFalse(gate.accept(try XCTUnwrap(transport.signals.last), receivedAt: 101))
    }

    func testUnreachableAndFailedSendNeverRetryOrStopPhoneTimer() throws {
        let transport = FakeWatchTransport()
        transport.isReachable = false
        let bridge = WatchConnectivityBridge(transport: transport, wallNow: { 100 })
        let player = FakeSignalPlayer()
        var now: TimeInterval = 0
        let coordinator = makeCoordinator(now: { now }, link: bridge, player: player)
        try coordinator.start(workout: workout())
        now = 20; coordinator.refresh()
        XCTAssertTrue(transport.signals.isEmpty)
        XCTAssertEqual(player.events, [.rest])
        transport.isReachable = true
        bridge.connectionDidChange(); coordinator.refresh()
        XCTAssertTrue(transport.signals.isEmpty)
        transport.failSend = true
        now = 30; coordinator.refresh()
        XCTAssertEqual(bridge.connectionState, .failed)
        XCTAssertTrue(transport.deliveredSignals.isEmpty)
        transport.failSend = false
        bridge.connectionDidChange(); coordinator.refresh()
        XCTAssertEqual(transport.signals.count, 1) // One failed attempt, no replay.
        now = 50; coordinator.refresh()
        XCTAssertEqual(coordinator.phaseState?.phase, .finished)
        XCTAssertNil(coordinator.errorMessage)
        XCTAssertEqual(player.events, [.rest, .work, .finished])
    }

    func testTimeJumpEmitsOnlyCurrentPhaseEvenWhenPhaseNameIsUnchanged() throws {
        let transport = FakeWatchTransport()
        let bridge = WatchConnectivityBridge(transport: transport, wallNow: { 100 })
        let player = FakeSignalPlayer()
        var now: TimeInterval = 0
        let coordinator = makeCoordinator(now: { now }, link: bridge, player: player)
        try coordinator.start(workout: workout(rounds: 4))
        now = 60; coordinator.refresh(); coordinator.refresh()
        XCTAssertEqual(transport.signals.count, 1)
        XCTAssertEqual(transport.signals.first?.event, .work)
        XCTAssertEqual(transport.signals.first?.round, 3)
        XCTAssertEqual(player.events, [.work])
        now = 500; coordinator.refresh(); coordinator.refresh()
        XCTAssertEqual(player.events, [.work, .finished])
    }

    func testControlStatusAndRecoveryDoNotCauseSignals() throws {
        let transport = FakeWatchTransport()
        let bridge = WatchConnectivityBridge(transport: transport, wallNow: { 100 })
        let player = FakeSignalPlayer()
        let coordinator = makeCoordinator(now: { 0 }, link: bridge, player: player)
        try coordinator.start(workout: workout())
        try coordinator.pause(); try coordinator.resume(); try coordinator.stop()
        XCTAssertEqual(transport.statuses.map(\.state), [.idle, .running, .paused, .running, .idle])
        XCTAssertTrue(transport.signals.isEmpty)
        XCTAssertTrue(player.events.isEmpty)
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let saved = try Session(id: UUID(), workout: workout(), start: 0)
        try SessionPersistence(url: file).save(saved.snapshot(at: 25))
        let recovered = SessionCoordinator(persistence: SessionPersistence(url: file), now: { 0 },
                                           watchLink: bridge, signalPlayer: player, wallNow: { 100 })
        XCTAssertEqual(transport.statuses.last?.state, .paused)
        XCTAssertEqual(transport.statuses.last?.isTimeConfirmed, false)
        try recovered.confirmRecovery()
        XCTAssertTrue(transport.signals.isEmpty)
        XCTAssertTrue(player.events.isEmpty)
    }

    func testActivationSendsOnlyLatestStatusNeverSavedLiveSignal() throws {
        let transport = FakeWatchTransport()
        transport.isActivated = false
        let bridge = WatchConnectivityBridge(transport: transport, wallNow: { 100 })
        let revision = WatchStatusRevision(generation: UUID(), sequence: 1)
        let status = WatchStatus(sessionID: UUID(), state: .running, phase: .work, round: 1,
                                 revision: revision, generatedAt: 100, isTimeConfirmed: true)
        bridge.publishStatus(status)
        bridge.sendLiveSignal(WatchSignal(id: UUID(), sessionID: status.sessionID!, event: .work, round: 1,
                                          statusRevision: revision, sentAt: 100))
        XCTAssertTrue(transport.statuses.isEmpty)
        XCTAssertTrue(transport.signals.isEmpty)
        transport.isActivated = true
        bridge.connectionDidChange()
        XCTAssertEqual(transport.statuses, [status])
        XCTAssertTrue(transport.signals.isEmpty)
        bridge.sendLiveSignal(WatchSignal(id: UUID(), sessionID: status.sessionID!, event: .work, round: 1,
                                          statusRevision: revision, sentAt: 96))
        XCTAssertTrue(transport.signals.isEmpty)
    }

    func testRecoveryToNextCycleSignalsExactlyOnce() throws {
        let transport = FakeWatchTransport()
        let bridge = WatchConnectivityBridge(transport: transport, wallNow: { 100 })
        let player = FakeSignalPlayer()
        var now: TimeInterval = 0
        let coordinator = makeCoordinator(now: { now }, link: bridge, player: player)
        try coordinator.start(workout: Workout(id: UUID(), name: "Zyklen", workSeconds: 20, restSeconds: 10, rounds: 2,
                                               cycles: 2, recoverySeconds: 30))
        now = 49; coordinator.refresh()
        player.events.removeAll(); transport.signals.removeAll()
        now = 50; coordinator.refresh(); coordinator.refresh()
        XCTAssertEqual(player.events, [.recovery])
        XCTAssertEqual(transport.signals.map(\.event), [.recovery])
        XCTAssertEqual(transport.signals.last?.cycle, 1)
        XCTAssertEqual(transport.statuses.last?.cycle, 1)
        XCTAssertEqual(transport.statuses.last?.cycleCount, 2)
        XCTAssertEqual(transport.signals.last?.status?.cycleCount, 2)
        now = 79; coordinator.refresh()
        now = 80; coordinator.refresh(); coordinator.refresh()
        XCTAssertEqual(player.events, [.recovery, .work])
        XCTAssertEqual(transport.signals.map(\.event), [.recovery, .work])
        let signal = try XCTUnwrap(transport.signals.last)
        XCTAssertEqual(signal.round, 1)
        XCTAssertEqual(signal.cycle, 2)
        XCTAssertEqual(transport.statuses.last?.cycle, 2)
        var gate = LiveWatchSignalGate()
        XCTAssertTrue(gate.accept(signal, receivedAt: 101))
    }

    func testTimeJumpToSameRoundInNextCycleSignals() throws {
        let transport = FakeWatchTransport()
        let bridge = WatchConnectivityBridge(transport: transport, wallNow: { 100 })
        let player = FakeSignalPlayer()
        var now: TimeInterval = 0
        let coordinator = makeCoordinator(now: { now }, link: bridge, player: player)
        try coordinator.start(workout: Workout(id: UUID(), name: "Zyklen", workSeconds: 20, restSeconds: 10, rounds: 2,
                                               cycles: 2, recoverySeconds: 30))
        now = 85; coordinator.refresh(); coordinator.refresh()
        XCTAssertEqual(player.events, [.work])
        XCTAssertEqual(transport.signals.map(\.cycle), [2])
    }

    private func workout(rounds: Int = 2) throws -> Workout {
        try Workout(id: UUID(), name: "Live", workSeconds: 20, restSeconds: 10, rounds: rounds)
    }
    private func makeCoordinator(now: @escaping () -> TimeInterval, link: WatchLink, player: PhoneSignalPlaying) -> SessionCoordinator {
        SessionCoordinator(persistence: SessionPersistence(url: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)),
                           now: now, watchLink: link, signalPlayer: player, wallNow: { 100 })
    }
}

@MainActor
private final class FakeSignalPlayer: PhoneSignalPlaying {
    var events: [Phase] = []
    func play(_ event: Phase) { events.append(event) }
}

@MainActor
private final class FakeWatchTransport: WatchConnectivityTransport {
    var isActivated = true
    var isReachable = true
    var failSend = false
    var onConnectionChange: (() -> Void)?
    var statuses: [WatchStatus] = []
    var signals: [WatchSignal] = []
    var deliveredSignals: [WatchSignal] = []
    func activate() {}
    func updateApplicationContext(_ context: [String: Any]) throws {
        guard let data = context[LiveWatchMessage.payloadKey] as? Data,
              case .status(let status) = try LiveWatchMessage.decode(data) else { XCTFail("Context must only contain status"); return }
        statuses.append(status)
    }
    func sendMessage(_ message: [String: Any], errorHandler: @escaping (Error) -> Void) {
        guard let data = message[LiveWatchMessage.payloadKey] as? Data,
              case .signal(let signal) = try? LiveWatchMessage.decode(data) else { XCTFail("Live message must contain signal"); return }
        signals.append(signal)
        if failSend { errorHandler(NSError(domain: "fake", code: 1)) }
        else { deliveredSignals.append(signal) }
    }
}
