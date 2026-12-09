import Foundation
import Combine
import TabataCore
import WatchKit

@MainActor
protocol WatchSignalPlayer: AnyObject {
    /// Best effort only. Returning does not establish physical output.
    func play(_ signal: WatchSignal)
}

@MainActor
final class SystemWatchSignalPlayer: WatchSignalPlayer {
    func play(_ signal: WatchSignal) {
        guard WKExtension.shared().applicationState == .active else { return }
        let type: WKHapticType
        switch signal.event {
        case .work: type = .start
        case .rest: type = .directionDown
        case .recovery: type = .stop
        case .finished: type = .success
        }
        WKInterfaceDevice.current().play(type)
    }
}

struct WatchStatusPresentation {
    let title: String
    let certainty: String
    let detail: String?
    let explanation: String
    let isCurrent: Bool
}

@MainActor
final class WatchStatusReceiver: ObservableObject {
    enum ConnectionState { case unknown, reachable, disconnected }
    /// Conservative display freshness, not a countdown or execution guarantee.
    static let statusLifetime: TimeInterval = 15
    @Published private(set) var status: WatchStatus?
    @Published private(set) var connectionState: ConnectionState = .unknown
    @Published private var trustsConnection = false
    @Published private var authorityConflict = false
    private var gate = LiveWatchSignalGate()
    // Observation anchor, not authority or a history: even a rejected first
    // message establishes the UUID against which later observations are compared.
    private var firstObservedGeneration: UUID?
    private let transport: WatchConnectivityReceivingTransport
    private let player: WatchSignalPlayer
    private let wallNow: () -> TimeInterval
    private var isActive = false

    init(transport: WatchConnectivityReceivingTransport? = nil, player: WatchSignalPlayer? = nil,
         wallNow: @escaping () -> TimeInterval = { Date().timeIntervalSince1970 }) {
        self.transport = transport ?? SystemWatchConnectivityTransport()
        self.player = player ?? SystemWatchSignalPlayer()
        self.wallNow = wallNow
        self.transport.onConnectionChange = { [weak self] in self?.connectionDidChange() }
        self.transport.onStatusContext = { [weak self] in self?.receiveContext($0) }
        self.transport.onLiveMessage = { [weak self] in self?.receiveLive($0) }
        self.transport.activate()
        connectionDidChange()
    }

    func setActive(_ active: Bool) {
        if !active { trustsConnection = false }
        isActive = active
        objectWillChange.send()
    }

    private func connectionDidChange() {
        let newState: ConnectionState = !transport.isActivated ? .unknown : (transport.isReachable ? .reachable : .disconnected)
        if newState != .reachable || newState != connectionState { trustsConnection = false }
        connectionState = newState
    }

    private func receiveContext(_ data: Data) {
        guard case .status(let incoming) = try? LiveWatchMessage.decode(data) else { return }
        noteAuthority(incoming.revision.generation)
        let accepted = gate.updateStatus(incoming)
        if accepted { updateDisplay() }
    }

    private func receiveLive(_ data: Data) {
        guard case .signal(let signal) = try? LiveWatchMessage.decode(data) else { return }
        // Observe independently of status acceptance/freshness, including the
        // first rejected message and signals without an embedded status copy.
        noteAuthority(signal.statusRevision.generation)
        if let copy = signal.status { noteAuthority(copy.revision.generation) }
        let previous = gate.currentStatus
        let accepted = gate.accept(signal, receivedAt: wallNow())
        updateDisplay(refreshTrust: accepted || gate.currentStatus != previous)
        guard accepted, isActive, !authorityConflict else { return }
        player.play(signal)
    }

    private func noteAuthority(_ generation: UUID) {
        guard let firstObservedGeneration else {
            self.firstObservedGeneration = generation
            return
        }
        if generation != firstObservedGeneration {
            // Two observed generations are ambiguous regardless of accepted status,
            // timestamps or delivery order. Latch until the receiver is recreated.
            authorityConflict = true
        }
    }

    private func updateDisplay(refreshTrust: Bool = true) {
        status = gate.currentStatus
        if refreshTrust, let status {
            let age = wallNow() - status.generatedAt
            trustsConnection = connectionState == .reachable && age.isFinite && age >= 0 && age < Self.statusLifetime
        }
    }

    func presentation(at now: TimeInterval) -> WatchStatusPresentation {
        let conflictExplanation = "Schließe die Watch-App und öffne sie neu. Prüfe den Stand auf dem iPhone."
        guard let status else {
            return WatchStatusPresentation(title: "Status unbekannt",
                                           certainty: authorityConflict ? "Stand unsicher" : "Noch kein Stand", detail: nil,
                                           explanation: authorityConflict ? conflictExplanation : "Starte dein Training auf dem iPhone.",
                                           isCurrent: false)
        }
        let age = now - status.generatedAt
        let uncertain = authorityConflict || !status.isTimeConfirmed || !age.isFinite || age < 0
        let current = !uncertain && trustsConnection && connectionState == .reachable && age < Self.statusLifetime
        let titles: (String, String)
        switch status.state {
        case .running: titles = ("Training läuft", "Training lief")
        case .paused: titles = ("Training pausiert", "Training war pausiert")
        case .finished: titles = ("Training beendet", "Training war beendet")
        case .idle: titles = ("Kein Training", "Kein Training gemeldet")
        }
        let detail: String?
        if status.state != .idle, let phase = status.phase, let round = status.round, round > 0 {
            let cycle = status.cycle ?? 1
            if let count = status.cycleCount, count > 1 {
                let ofTotal = "Zyklus \(cycle) von \(count)"
                switch phase {
                case .work: detail = "Trainieren · Runde \(round) · " + ofTotal
                case .rest: detail = "Pause · Runde \(round) · " + ofTotal
                case .recovery: detail = "Erholung · nach " + ofTotal
                case .finished: detail = "Geschafft"
                }
            } else {
                // Fallback without a total (older iPhone payload): show the cycle once it proves multiple cycles.
                let cycleSuffix = cycle > 1 ? " · Zyklus \(cycle)" : ""
                switch phase {
                case .work: detail = "Trainieren · Runde \(round)" + cycleSuffix
                case .rest: detail = "Pause · Runde \(round)" + cycleSuffix
                case .recovery: detail = "Erholung nach Zyklus \(cycle)"
                case .finished: detail = "Geschafft"
                }
            }
        } else { detail = nil }
        let explanation: String
        if authorityConflict {
            explanation = conflictExplanation
        }
        else if uncertain { explanation = "Bitte prüfe den Stand auf dem iPhone." }
        else if connectionState != .reachable { explanation = "iPhone nicht erreichbar. Der Stand kann sich geändert haben." }
        else if !current { explanation = "Der Stand ist nicht mehr bestätigt. Prüfe dein iPhone." }
        else { explanation = "Gesteuert auf dem iPhone." }
        return WatchStatusPresentation(title: current ? titles.0 : titles.1,
                                       certainty: uncertain ? "Stand unsicher" : (current ? "Aktueller Stand" : "Zuletzt bekannt"),
                                       detail: detail, explanation: explanation, isCurrent: current)
    }
}
