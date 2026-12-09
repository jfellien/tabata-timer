import Foundation
import Combine
import WatchConnectivity
import TabataCore

@MainActor
protocol WatchConnectivityTransport: AnyObject {
    var isActivated: Bool { get }
    var isReachable: Bool { get }
    var onConnectionChange: (() -> Void)? { get set }
    func activate()
    func updateApplicationContext(_ context: [String: Any]) throws
    func sendMessage(_ message: [String: Any], errorHandler: @escaping (Error) -> Void)
}

/// Receiver callbacks carry one payload at a time. Context never represents output.
@MainActor
protocol WatchConnectivityReceivingTransport: AnyObject {
    var isActivated: Bool { get }
    var isReachable: Bool { get }
    var onConnectionChange: (() -> Void)? { get set }
    var onStatusContext: ((Data) -> Void)? { get set }
    var onLiveMessage: ((Data) -> Void)? { get set }
    func activate()
}

/// Sender boundary: latest-state transport and ephemeral live transport are
/// intentionally separate. No transferUserInfo, retries, or stored live events.
@MainActor
final class WatchConnectivityBridge: ObservableObject, WatchLink {
    enum ConnectionState: Equatable { case unknown, unavailable, reachable, failed }
    @Published private(set) var connectionState: ConnectionState = .unknown
    private let transport: WatchConnectivityTransport
    private let wallNow: () -> TimeInterval
    private var latestStatus: WatchStatus?

    init(transport: WatchConnectivityTransport? = nil, wallNow: @escaping () -> TimeInterval = { Date().timeIntervalSince1970 }) {
        self.transport = transport ?? SystemWatchConnectivityTransport()
        self.wallNow = wallNow
        self.transport.onConnectionChange = { [weak self] in self?.connectionDidChange() }
        self.transport.activate()
        connectionDidChange()
    }

    func publishStatus(_ status: WatchStatus) {
        latestStatus = status
        publishLatestStatus()
    }

    func sendLiveSignal(_ signal: WatchSignal) {
        guard transport.isActivated, transport.isReachable else {
            connectionState = transport.isActivated ? .unavailable : .unknown
            return
        }
        guard signal.protocolVersion == LiveWatchMessage.protocolVersion,
              signal.isFresh(at: wallNow()) else { return }
        do {
            let data = try LiveWatchMessage.signal(signal).encoded()
            transport.sendMessage([LiveWatchMessage.payloadKey: data]) { [weak self] _ in
                self?.connectionState = .failed
            }
        } catch { connectionState = .failed }
    }

    func connectionDidChange() {
        connectionState = !transport.isActivated ? .unknown : (transport.isReachable ? .reachable : .unavailable)
        // Activation/reconnection may refresh state only, never a missed signal.
        publishLatestStatus()
    }

    private func publishLatestStatus() {
        guard transport.isActivated, let latestStatus else { return }
        do {
            let data = try LiveWatchMessage.status(latestStatus).encoded()
            try transport.updateApplicationContext([LiveWatchMessage.payloadKey: data])
        } catch { connectionState = .failed }
    }
}

@MainActor
final class SystemWatchConnectivityTransport: NSObject, WatchConnectivityTransport, WatchConnectivityReceivingTransport, WCSessionDelegate {
    private let session: WCSession?
    var onConnectionChange: (() -> Void)?
    var onStatusContext: ((Data) -> Void)?
    var onLiveMessage: ((Data) -> Void)?
    var isActivated: Bool { session?.activationState == .activated }
    var isReachable: Bool { session?.isReachable == true }

    override init() {
        session = WCSession.isSupported() ? WCSession.default : nil
        super.init()
        session?.delegate = self
    }
    func activate() { session?.activate() }
    func updateApplicationContext(_ context: [String: Any]) throws {
        try session?.updateApplicationContext(context)
    }
    func sendMessage(_ message: [String: Any], errorHandler: @escaping (Error) -> Void) {
        session?.sendMessage(message, replyHandler: nil, errorHandler: { error in
            Task { @MainActor in errorHandler(error) }
        })
    }
    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        let data = session.receivedApplicationContext[LiveWatchMessage.payloadKey] as? Data
        Task { @MainActor [weak self] in
            self?.onConnectionChange?()
            // Restored context is display-only and still subject to age checks.
            if let data { self?.onStatusContext?(data) }
        }
    }
    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        guard let data = applicationContext[LiveWatchMessage.payloadKey] as? Data else { return }
        Task { @MainActor [weak self] in self?.onStatusContext?(data) }
    }
    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        guard let data = message[LiveWatchMessage.payloadKey] as? Data else { return }
        // Exactly one immediate gate attempt on arrival at the UI actor; no replay.
        Task { @MainActor [weak self] in self?.onLiveMessage?(data) }
    }
    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any], replyHandler: @escaping ([String: Any]) -> Void) {
        self.session(session, didReceiveMessage: message)
        // Acknowledges receipt only, not acceptance or physical haptic output.
        replyHandler(["received": true])
    }
    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        Task { @MainActor [weak self] in self?.onConnectionChange?() }
    }
    #if os(iOS)
    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {
        Task { @MainActor [weak self] in self?.onConnectionChange?() }
    }
    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        Task { @MainActor [weak self] in
            self?.onConnectionChange?()
            self?.activate() // Follow the newly selected paired Watch, without replay.
        }
    }
    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor [weak self] in self?.onConnectionChange?() }
    }
    #endif
}
