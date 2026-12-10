import SwiftUI

@main
@MainActor
struct TabataTimerApp: App {
    // App lifetime, not a timer screen's lifetime: delegate remains retained
    // through navigation and scene changes. Coordinator retains both adapters.
    @StateObject private var coordinator: SessionCoordinator

    init() {
        let bridge = WatchConnectivityBridge()
        let player = PhoneSignalPlayer()
        let keeper = HealthWorkoutSessionKeeper()
        player.isBackgroundAllowed = { [weak keeper] in keeper?.isActive ?? false }
        var workoutKeeper: WorkoutSessionKeeping? = keeper
        #if DEBUG
        var uiTestKeeper: UITestDeniedKeeper?
        #endif
        let persistence: SessionPersistence
        #if DEBUG
        if let token = ProcessInfo.processInfo.environment["UI_TEST_TOKEN"] {
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent("ui-\(token)", isDirectory: true)
            persistence = SessionPersistence(url: directory.appendingPathComponent("session.json"))
            // UI tests stay deterministic: no real Health dialog. UI_TEST_HEALTH
            // selects a fake that refuses (optionally after another message).
            switch ProcessInfo.processInfo.environment["UI_TEST_HEALTH"] {
            case "denied": uiTestKeeper = UITestDeniedKeeper(otherMessageFirst: false)
            case "denied-after-message": uiTestKeeper = UITestDeniedKeeper(otherMessageFirst: true)
            default: uiTestKeeper = nil
            }
            workoutKeeper = uiTestKeeper
        } else { persistence = SessionPersistence() }
        #else
        persistence = SessionPersistence()
        #endif
        // Built here, not lazily inside SwiftUI's first view update: the
        // coordinator publishes its loaded state during init.
        let coordinator = SessionCoordinator(persistence: persistence, watchLink: bridge, signalPlayer: player,
                                             screenAwake: ApplicationScreenAwake(),
                                             workoutKeeper: workoutKeeper, ticker: TaskTicker(),
                                             preparationTimer: TaskTicker(),
                                             liveActivity: LiveActivityController())
        #if DEBUG
        uiTestKeeper?.coordinator = coordinator
        #endif
        _coordinator = StateObject(wrappedValue: coordinator)
    }

    var body: some Scene {
        WindowGroup { WorkoutListView(coordinator: coordinator) }
    }
}

#if DEBUG
/// UI tests only: refuses Health; optionally another message is open first.
@MainActor
final class UITestDeniedKeeper: WorkoutSessionKeeping {
    weak var coordinator: SessionCoordinator?
    private let otherMessageFirst: Bool
    init(otherMessageFirst: Bool) { self.otherMessageFirst = otherMessageFirst }
    func prepare(completion: @escaping @MainActor (WorkoutUnavailableReason?) -> Void) {
        guard otherMessageFirst else { return completion(.denied) }
        coordinator?.errorMessage = "Testmeldung"
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.5))
            completion(.denied)
        }
    }
    func start(onUnavailable: @escaping @MainActor (WorkoutUnavailableReason) -> Void) { onUnavailable(.denied) }
    func pause() {}
    func resume() {}
    func end() {}
}
#endif
