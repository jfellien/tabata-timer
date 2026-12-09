import SwiftUI

struct WatchStatusView: View {
    @ObservedObject var receiver: WatchStatusReceiver
    #if DEBUG
    var testPlayer: WatchUITestPlayer? = nil
    #endif

    var body: some View {
        // One display invalidation at the freshness boundary, never a phase tick,
        // remaining-time calculation, signal trigger, or locally running timer.
        TimelineView(.explicit([Date(), Date(timeIntervalSince1970: (receiver.status?.generatedAt ?? 0) + WatchStatusReceiver.statusLifetime)])) { context in
            let stand = receiver.presentation(at: context.date.timeIntervalSince1970)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 6) {
                        Image(systemName: stand.isCurrent ? "iphone.radiowaves.left.and.right" : "iphone")
                            .accessibilityHidden(true)
                        Text(stand.certainty).font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(stand.isCurrent ? Color.mint : Color.orange)
                    .accessibilityIdentifier("watch-certainty")

                    Text(stand.title)
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("watch-status")
                    if let detail = stand.detail {
                        Text(detail).font(.headline).foregroundStyle(.secondary)
                            .accessibilityIdentifier("watch-phase")
                    }
                    Rectangle().fill(.white.opacity(0.15)).frame(height: 1).accessibilityHidden(true)
                    Text(stand.explanation).font(.footnote).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    #if DEBUG
                    if let testPlayer {
                        Text("Signale: \(testPlayer.count)")
                            .font(.caption2)
                            .accessibilityIdentifier("watch-test-output-count")
                    }
                    #endif
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 6)
                .padding(.vertical, 8)
            }
        }
    }
}

#if DEBUG
import TabataCore

/// Opt-in UI harness only. No workout, timer, persistence, controls or real output.
/// Production and Debug launches without the exact argument use WCSession.
@MainActor
final class WatchUITestPlayer: WatchSignalPlayer {
    private(set) var count = 0
    func play(_ signal: WatchSignal) { count += 1 }
}

@MainActor
private final class WatchUITestTransport: WatchConnectivityReceivingTransport {
    var isActivated = false
    var isReachable = true
    var onConnectionChange: (() -> Void)?
    var onStatusContext: ((Data) -> Void)?
    var onLiveMessage: ((Data) -> Void)?
    func activate() {}
    func context(_ status: WatchStatus) { onStatusContext?(try! LiveWatchMessage.status(status).encoded()) }
    func live(_ signal: WatchSignal) { onLiveMessage?(try! LiveWatchMessage.signal(signal).encoded()) }
}

@MainActor
struct WatchUIHarness {
    let receiver: WatchStatusReceiver
    let player: WatchUITestPlayer
    static func fromLaunchArguments() -> Self? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "--watch-status-ui-test"), arguments.indices.contains(index + 1) else { return nil }
        let mode = arguments[index + 1]
        guard ["unknown", "connected", "disconnected", "restart", "signals", "cycles", "recovery"].contains(mode) else { return nil }
        let transport = WatchUITestTransport(), player = WatchUITestPlayer()
        let now = Date().timeIntervalSince1970
        let receiver = WatchStatusReceiver(transport: transport, player: player, wallNow: { now })
        receiver.setActive(true)
        if mode != "unknown" {
            transport.isActivated = true; transport.onConnectionChange?()
            let status = WatchStatus(sessionID: UUID(), state: .running, phase: mode == "recovery" ? .recovery : .work,
                                     round: 1, cycle: mode == "cycles" ? 1 : mode == "recovery" ? 1 : nil,
                                     cycleCount: mode == "cycles" || mode == "recovery" ? 2 : nil,
                                     revision: WatchStatusRevision(generation: UUID(), sequence: 1),
                                     generatedAt: now, isTimeConfirmed: true)
            if mode == "signals" {
                let signal = WatchSignal(id: UUID(), sessionID: status.sessionID!, event: .work, round: 1,
                                         statusRevision: status.revision, sentAt: now, status: status)
                transport.live(signal); transport.context(status); transport.live(signal)
                transport.live(WatchSignal(id: UUID(), sessionID: status.sessionID!, event: .work, round: 1,
                                           statusRevision: status.revision, sentAt: now - 4, status: status))
            } else { transport.context(status) }
            if mode == "disconnected" { transport.isReachable = false; transport.onConnectionChange?() }
            if mode == "restart" {
                transport.context(WatchStatus(sessionID: UUID(), state: .paused, phase: .work, round: 1,
                                              revision: WatchStatusRevision(generation: UUID(), sequence: 1),
                                              generatedAt: now - 10, isTimeConfirmed: false))
            }
        }
        return Self(receiver: receiver, player: player)
    }
}
#endif
