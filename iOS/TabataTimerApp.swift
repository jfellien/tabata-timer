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
        let persistence: SessionPersistence
        #if DEBUG
        if let token = ProcessInfo.processInfo.environment["UI_TEST_TOKEN"] {
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent("ui-\(token)", isDirectory: true)
            persistence = SessionPersistence(url: directory.appendingPathComponent("session.json"))
            // UI tests stay deterministic: no Health dialog/hint (keeper is covered by unit tests).
            workoutKeeper = nil
        } else { persistence = SessionPersistence() }
        #else
        persistence = SessionPersistence()
        #endif
        // Built here, not lazily inside SwiftUI's first view update: the
        // coordinator publishes its loaded state during init.
        let coordinator = SessionCoordinator(persistence: persistence, watchLink: bridge, signalPlayer: player,
                                             screenAwake: ApplicationScreenAwake(),
                                             workoutKeeper: workoutKeeper, ticker: TaskTicker(),
                                             preparationTimer: TaskTicker())
        _coordinator = StateObject(wrappedValue: coordinator)
    }

    var body: some Scene {
        WindowGroup { WorkoutListView(coordinator: coordinator) }
    }
}
