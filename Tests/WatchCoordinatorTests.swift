import XCTest
import WatchConnectivity
import TabataCore
@testable import TabataTimer_Watch_App

@MainActor
final class WatchCoordinatorTests: XCTestCase {
    func testUnknownConnectedDisconnectedAndRecoveryRequireFreshStatus() throws {
        let transport = ReceiveTransport()
        transport.isActivated = false
        let model = WatchStatusReceiver(transport: transport, player: RecordingWatchPlayer(), wallNow: { 101 })
        XCTAssertEqual(model.presentation(at: 101).title, "Status unbekannt")
        transport.isActivated = true; transport.onConnectionChange?()
        XCTAssertEqual(model.connectionState, .reachable)
        let current = status()
        XCTAssertEqual(transport.activationCount, 1)
        try transport.context(.status(current))
        XCTAssertEqual(model.presentation(at: 101).title, "Training läuft")
        transport.isReachable = false; transport.onConnectionChange?()
        XCTAssertEqual(model.presentation(at: 101).certainty, "Zuletzt bekannt")
        transport.isReachable = true; transport.onConnectionChange?()
        XCTAssertEqual(model.presentation(at: 101).certainty, "Zuletzt bekannt")
        try transport.context(.status(current))
        XCTAssertEqual(model.presentation(at: 101).certainty, "Aktueller Stand")
    }

    func testStatusOnlyPausedFinishedUnconfirmedOldAndFutureNeverPlay() throws {
        let transport = ReceiveTransport(), player = RecordingWatchPlayer()
        let model = WatchStatusReceiver(transport: transport, player: player, wallNow: { 101 })
        let generation = UUID()
        for (index, state) in [WatchStatus.State.running, .paused, .finished, .idle].enumerated() {
            try transport.context(.status(status(state: state, generation: generation, sequence: UInt64(index + 1))))
            XCTAssertEqual(model.presentation(at: 101).title, ["Training läuft", "Training pausiert", "Training beendet", "Kein Training"][index])
        }
        try transport.context(.status(status(generation: generation, sequence: 5, confirmed: false)))
        XCTAssertEqual(model.presentation(at: 101).certainty, "Stand unsicher")
        try transport.context(.status(status(generation: generation, sequence: 6)))
        XCTAssertEqual(model.presentation(at: 116).certainty, "Zuletzt bekannt")
        XCTAssertEqual(model.presentation(at: 99).certainty, "Stand unsicher")
        XCTAssertTrue(player.events.isEmpty)
    }

    func testLiveFirstDuplicateSameRevisionOldSessionAndExpiredNeverReplay() throws {
        let transport = ReceiveTransport(), player = RecordingWatchPlayer()
        let model = WatchStatusReceiver(transport: transport, player: player, wallNow: { 101 })
        model.setActive(true)
        let first = status()
        let live = signal(first)
        try transport.live(.signal(live)) // No context needed.
        XCTAssertEqual(player.events, [.work])
        XCTAssertEqual(model.status, first)
        try transport.context(.status(first))
        try transport.live(.signal(live))
        try transport.live(.signal(signal(first))) // New ID, same revision.
        let next = status(generation: first.revision.generation, sequence: 2, session: UUID())
        try transport.context(.status(next))
        try transport.live(.signal(signal(first)))
        let expired = signal(next, sentAt: 98)
        try transport.live(.signal(expired))
        try transport.context(.status(next))
        try transport.live(.signal(expired))
        XCTAssertEqual(player.events, [.work])
        XCTAssertEqual(model.status, next)
    }

    func testContextCannotPlaySignalAndInactiveSignalIsConsumedNotSaved() throws {
        let transport = ReceiveTransport(), player = RecordingWatchPlayer()
        let model = WatchStatusReceiver(transport: transport, player: player, wallNow: { 101 })
        let live = signal(status())
        try transport.context(.signal(live))
        XCTAssertNil(model.status)
        try transport.live(.signal(live))
        XCTAssertTrue(player.events.isEmpty)
        model.setActive(true)
        try transport.live(.signal(live))
        XCTAssertTrue(player.events.isEmpty)
    }

    func testRejectedRestartWithReversedClockCannotKeepOldStatusCurrent() throws {
        let transport = ReceiveTransport(), player = RecordingWatchPlayer()
        let model = WatchStatusReceiver(transport: transport, player: player, wallNow: { 101 })
        let old = status()
        try transport.context(.status(old))
        let restarted = status(generatedAt: 99)
        try transport.context(.status(restarted))
        XCTAssertEqual(model.status, old)
        XCTAssertEqual(model.presentation(at: 101).certainty, "Stand unsicher")
        XCTAssertNotEqual(model.presentation(at: 101).title, "Training läuft")
        try transport.context(.status(old))
        XCTAssertEqual(model.presentation(at: 101).certainty, "Stand unsicher")
        model.setActive(true)
        try transport.live(.signal(signal(restarted, sentAt: 100)))
        XCTAssertTrue(player.events.isEmpty)
    }

    func testFutureFirstSignalStillRecordsGenerationBeforeOlderContext() throws {
        let transport = ReceiveTransport(), player = RecordingWatchPlayer()
        let model = WatchStatusReceiver(transport: transport, player: player, wallNow: { 100 })
        model.setActive(true)
        let firstA = status(generatedAt: 100.1)
        let futureA = signal(firstA, sentAt: 100.1)
        try transport.live(.signal(futureA)) // iPhone clock slightly ahead: gate rejects.
        XCTAssertNil(model.status)
        XCTAssertTrue(player.events.isEmpty)

        let olderB = status(generatedAt: 99.9)
        try transport.context(.status(olderB)) // Gate may accept; observation must remain conflicted.
        XCTAssertEqual(model.status, olderB)
        XCTAssertFalse(model.presentation(at: 100).isCurrent)
        XCTAssertEqual(model.presentation(at: 100).certainty, "Stand unsicher")
        XCTAssertNotEqual(model.presentation(at: 100).title, "Training läuft")
        try transport.live(.signal(signal(olderB, sentAt: 99.9)))
        try transport.live(.signal(futureA))
        try transport.context(.status(olderB))
        XCTAssertEqual(model.presentation(at: 100).certainty, "Stand unsicher")
        XCTAssertTrue(player.events.isEmpty)
    }

    func testRejectedConflictingSignalsShowUncertaintyWithoutAcceptedStatus() throws {
        let transport = ReceiveTransport(), player = RecordingWatchPlayer()
        let model = WatchStatusReceiver(transport: transport, player: player, wallNow: { 100 })
        model.setActive(true)
        for _ in 0..<2 {
            let future = status(generatedAt: 100.1)
            try transport.live(.signal(signal(future, sentAt: 100.1)))
        }
        XCTAssertNil(model.status)
        XCTAssertFalse(model.presentation(at: 100).isCurrent)
        XCTAssertEqual(model.presentation(at: 100).certainty, "Stand unsicher")
        XCTAssertEqual(model.presentation(at: 100).explanation,
                       "Schließe die Watch-App und öffne sie neu. Prüfe den Stand auf dem iPhone.")
        XCTAssertTrue(player.events.isEmpty)
    }

    func testRejectedFirstSignalOfSingleGenerationDoesNotReplayOrBlockFreshSignal() throws {
        let transport = ReceiveTransport(), player = RecordingWatchPlayer()
        var now: TimeInterval = 100
        let model = WatchStatusReceiver(transport: transport, player: player, wallNow: { now })
        model.setActive(true)
        let first = status(generatedAt: 100.1)
        let future = signal(first, sentAt: 100.1)
        try transport.live(.signal(future))
        XCTAssertNil(model.status)
        now = 100.2
        try transport.context(.status(first))
        XCTAssertTrue(model.presentation(at: now).isCurrent)
        try transport.live(.signal(future)) // Rejected ID stays consumed after clock catches up.
        XCTAssertTrue(player.events.isEmpty)
        let next = status(generation: first.revision.generation, sequence: 2,
                          session: first.sessionID!, generatedAt: now)
        let fresh = signal(next, sentAt: now)
        try transport.live(.signal(fresh))
        try transport.live(.signal(fresh))
        XCTAssertTrue(model.presentation(at: now).isCurrent)
        XCTAssertEqual(player.events, [.work])
    }

    func testDifferentGenerationSignalWithoutStatusCopyStillMarksUncertainty() throws {
        let transport = ReceiveTransport(), player = RecordingWatchPlayer()
        let model = WatchStatusReceiver(transport: transport, player: player, wallNow: { 101 })
        model.setActive(true)
        let current = status()
        try transport.context(.status(current))
        let otherProcess = WatchSignal(id: UUID(), sessionID: current.sessionID!, event: .work, round: 1,
                                       statusRevision: WatchStatusRevision(generation: UUID(), sequence: 1), sentAt: 100)
        try transport.live(.signal(otherProcess))
        XCTAssertFalse(model.presentation(at: 101).isCurrent)
        XCTAssertEqual(model.presentation(at: 101).certainty, "Stand unsicher")
        try transport.live(.signal(signal(current)))
        XCTAssertFalse(model.presentation(at: 101).isCurrent)
        XCTAssertTrue(player.events.isEmpty)
    }

    func testArrivalOrderCannotProveProcessOrderAfterClockRollback() throws {
        let transport = ReceiveTransport(), player = RecordingWatchPlayer()
        let model = WatchStatusReceiver(transport: transport, player: player, wallNow: { 100.7 })
        model.setActive(true)
        // B is the older process but generated at 100.5. New A starts after a
        // clock rollback at 100; asynchronous reception delivers A before B.
        let newA = status(generatedAt: 100)
        let oldB = status(generatedAt: 100.5)
        try transport.context(.status(newA))
        XCTAssertTrue(model.presentation(at: 100.7).isCurrent)
        try transport.context(.status(oldB)) // Gate accepts by wall time, not true process order.
        let newerA = status(generation: newA.revision.generation, sequence: 2,
                            session: newA.sessionID!, generatedAt: 100.1)
        try transport.context(.status(newerA)) // Gate rejects the actual new process.
        XCTAssertEqual(model.status, oldB)
        XCTAssertFalse(model.presentation(at: 100.7).isCurrent)
        XCTAssertEqual(model.presentation(at: 100.7).certainty, "Stand unsicher")
        XCTAssertNotEqual(model.presentation(at: 100.7).title, "Training läuft")
        XCTAssertEqual(model.presentation(at: 100.7).explanation,
                       "Schließe die Watch-App und öffne sie neu. Prüfe den Stand auf dem iPhone.")

        try transport.live(.signal(signal(newerA, sentAt: 100.1)))
        let lateOldB = status(generation: oldB.revision.generation, sequence: 2,
                              session: oldB.sessionID!, generatedAt: 100.6)
        let oldLive = signal(lateOldB, sentAt: 100.6)
        try transport.live(.signal(oldLive)) // A later old signal cannot resolve the conflict.
        try transport.context(.status(lateOldB))
        try transport.live(.signal(oldLive))
        model.setActive(false); model.setActive(true)
        XCTAssertFalse(model.presentation(at: 100.7).isCurrent)
        XCTAssertEqual(model.presentation(at: 100.7).certainty, "Stand unsicher")
        XCTAssertTrue(player.events.isEmpty)
    }

    func testGenerationConflictPersistsUntilReceiverRestartWithoutReplayingSignals() throws {
        let transport = ReceiveTransport(), player = RecordingWatchPlayer()
        let model = WatchStatusReceiver(transport: transport, player: player, wallNow: { 103 })
        model.setActive(true)
        let generationA = status(generatedAt: 100)
        let generationB = status(generatedAt: 101)
        try transport.context(.status(generationA))
        XCTAssertTrue(model.presentation(at: 103).isCurrent)
        try transport.context(.status(generationB))
        XCTAssertEqual(model.status, generationB)
        XCTAssertFalse(model.presentation(at: 103).isCurrent) // Even a plausible switch is ambiguous.

        try transport.context(.status(generationA))
        try transport.live(.signal(signal(generationA, sentAt: 102)))
        let laterB = status(generation: generationB.revision.generation, sequence: 2,
                            session: generationB.sessionID!, generatedAt: 102)
        try transport.context(.status(laterB))
        let suppressed = signal(laterB, sentAt: 102)
        try transport.live(.signal(suppressed))
        try transport.live(.signal(suppressed))
        XCTAssertEqual(model.status, laterB)
        XCTAssertEqual(model.presentation(at: 103).certainty, "Stand unsicher")
        XCTAssertTrue(player.events.isEmpty)

        let reopenedTransport = ReceiveTransport(), reopenedPlayer = RecordingWatchPlayer()
        let reopened = WatchStatusReceiver(transport: reopenedTransport, player: reopenedPlayer, wallNow: { 103 })
        reopened.setActive(true)
        XCTAssertNil(reopened.status)
        try reopenedTransport.context(.status(laterB)) // Fresh context only; no old live messages transferred.
        XCTAssertTrue(reopened.presentation(at: 103).isCurrent)
        XCTAssertTrue(reopenedPlayer.events.isEmpty)
        XCTAssertTrue(player.events.isEmpty)
    }

    func testUnknownRejectedGenerationCannotBeClearedByOldCurrentGeneration() throws {
        let transport = ReceiveTransport(), player = RecordingWatchPlayer()
        let model = WatchStatusReceiver(transport: transport, player: player, wallNow: { 101 })
        model.setActive(true)
        let generationA = status(generatedAt: 100)
        try transport.context(.status(generationA))
        let unknownB = status(generatedAt: 99)
        try transport.context(.status(unknownB)) // Unrecognised restart with reversed clock.
        XCTAssertEqual(model.status, generationA)
        XCTAssertEqual(model.presentation(at: 101).certainty, "Stand unsicher")

        try transport.context(.status(generationA))
        let newerOldA = status(generation: generationA.revision.generation, sequence: 2,
                               session: generationA.sessionID!, generatedAt: 100.5)
        try transport.context(.status(newerOldA))
        let suppressed = signal(newerOldA, sentAt: 100.5)
        try transport.live(.signal(suppressed))
        XCTAssertEqual(model.status, newerOldA)
        XCTAssertFalse(model.presentation(at: 101).isCurrent)
        XCTAssertEqual(model.presentation(at: 101).certainty, "Stand unsicher")
        XCTAssertTrue(player.events.isEmpty)

        let confirmedB = status(generation: unknownB.revision.generation, sequence: 2,
                                session: unknownB.sessionID!, generatedAt: 100.75)
        try transport.context(.status(confirmedB)) // Wall-time acceptance is not proof of process order.
        XCTAssertFalse(model.presentation(at: 101).isCurrent)
        XCTAssertEqual(model.presentation(at: 101).certainty, "Stand unsicher")
        try transport.live(.signal(signal(confirmedB, sentAt: 100.75)))
        try transport.live(.signal(suppressed)) // Never replay the previously suppressed signal.
        XCTAssertTrue(player.events.isEmpty)
    }

    func testRealWCAdapterDelegateInjectionActivatesAndDecodesBothChannels() async throws {
        let adapter = SystemWatchConnectivityTransport()
        let player = RecordingWatchPlayer()
        let model = WatchStatusReceiver(transport: adapter, player: player, wallNow: { 101 })
        model.setActive(true)
        let first = status()
        let live = signal(first)
        let liveReceived = expectation(description: "WC live first without context")
        let originalLive = adapter.onLiveMessage
        adapter.onLiveMessage = { data in originalLive?(data); liveReceived.fulfill() }
        adapter.session(WCSession.default, didReceiveMessage: payload(.signal(live)))
        await fulfillment(of: [liveReceived], timeout: 3)
        XCTAssertEqual(player.events, [.work])
        XCTAssertEqual(model.status, first)

        let contextReceived = expectation(description: "WC context delivered")
        let originalContext = adapter.onStatusContext
        adapter.onStatusContext = { data in originalContext?(data); contextReceived.fulfill() }
        adapter.session(WCSession.default, didReceiveApplicationContext: payload(.status(first)))
        await fulfillment(of: [contextReceived], timeout: 3)
        XCTAssertEqual(player.events, [.work]) // Context is never an output.

        let rejectedDeliveries = expectation(description: "WC duplicate and expired")
        rejectedDeliveries.expectedFulfillmentCount = 2
        adapter.onLiveMessage = { data in originalLive?(data); rejectedDeliveries.fulfill() }
        let receipt = expectation(description: "Receipt is not haptic success")
        adapter.session(WCSession.default, didReceiveMessage: payload(.signal(live)), replyHandler: { reply in
            XCTAssertEqual(reply["received"] as? Bool, true)
            XCTAssertNil(reply["played"])
            receipt.fulfill()
        })
        adapter.session(WCSession.default, didReceiveMessage: payload(.signal(signal(first, sentAt: 98))))
        await fulfillment(of: [receipt, rejectedDeliveries], timeout: 3)
        XCTAssertEqual(player.events, [.work])
    }

    func testDetailShowsCycleOfTotalOnlyForMultiCycleWorkouts() throws {
        func detail(_ phase: Phase, round: Int, cycle: Int?, count: Int?) throws -> String? {
            let transport = ReceiveTransport()
            transport.isActivated = true
            let model = WatchStatusReceiver(transport: transport, player: RecordingWatchPlayer(), wallNow: { 101 })
            try transport.context(.status(WatchStatus(sessionID: UUID(), state: .running, phase: phase, round: round,
                                                      cycle: cycle, cycleCount: count,
                                                      revision: WatchStatusRevision(generation: UUID(), sequence: 1),
                                                      generatedAt: 100, isTimeConfirmed: true)))
            return model.presentation(at: 101).detail
        }
        XCTAssertEqual(try detail(.work, round: 1, cycle: 1, count: 2), "Trainieren · Runde 1 · Zyklus 1 von 2")
        XCTAssertEqual(try detail(.rest, round: 2, cycle: 2, count: 3), "Pause · Runde 2 · Zyklus 2 von 3")
        XCTAssertEqual(try detail(.recovery, round: 2, cycle: 1, count: 2), "Erholung · nach Zyklus 1 von 2")
        XCTAssertEqual(try detail(.work, round: 1, cycle: 1, count: 1), "Trainieren · Runde 1")
        XCTAssertEqual(try detail(.work, round: 1, cycle: 1, count: nil), "Trainieren · Runde 1")
        XCTAssertEqual(try detail(.work, round: 1, cycle: 2, count: nil), "Trainieren · Runde 1 · Zyklus 2")
    }

    private func status(state: WatchStatus.State = .running, generation: UUID = UUID(), sequence: UInt64 = 1,
                        session: UUID = UUID(), generatedAt: TimeInterval = 100, confirmed: Bool = true) -> WatchStatus {
        WatchStatus(sessionID: state == .idle ? nil : session, state: state,
                    phase: state == .finished ? .finished : .work, round: 1,
                    revision: WatchStatusRevision(generation: generation, sequence: sequence),
                    generatedAt: generatedAt, isTimeConfirmed: confirmed)
    }
    private func signal(_ status: WatchStatus, sentAt: TimeInterval = 100) -> WatchSignal {
        WatchSignal(id: UUID(), sessionID: status.sessionID!, event: status.phase!, round: status.round!,
                    statusRevision: status.revision, sentAt: sentAt, status: status)
    }
    private func payload(_ message: LiveWatchMessage) -> [String: Any] {
        [LiveWatchMessage.payloadKey: try! message.encoded()]
    }
}

@MainActor
final class RecordingWatchPlayer: WatchSignalPlayer {
    var events: [Phase] = []
    func play(_ signal: WatchSignal) { events.append(signal.event) }
}

@MainActor
private final class ReceiveTransport: WatchConnectivityReceivingTransport {
    var isActivated = true
    var isReachable = true
    var onConnectionChange: (() -> Void)?
    var onStatusContext: ((Data) -> Void)?
    var onLiveMessage: ((Data) -> Void)?
    var activationCount = 0
    func activate() { activationCount += 1 }
    func context(_ message: LiveWatchMessage) throws { onStatusContext?(try message.encoded()) }
    func live(_ message: LiveWatchMessage) throws { onLiveMessage?(try message.encoded()) }
}
