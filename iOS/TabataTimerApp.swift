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
        let persistence: SessionPersistence
        #if DEBUG
        if let token = ProcessInfo.processInfo.environment["UI_TEST_TOKEN"] {
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent("ui-\(token)", isDirectory: true)
            persistence = SessionPersistence(url: directory.appendingPathComponent("session.json"))
        } else { persistence = SessionPersistence() }
        #else
        persistence = SessionPersistence()
        #endif
        _coordinator = StateObject(wrappedValue: SessionCoordinator(persistence: persistence,
                                                                  watchLink: bridge, signalPlayer: player,
                                                                  screenAwake: ApplicationScreenAwake(),
                                                                  workoutKeeper: keeper, ticker: TaskTicker()))
    }

    var body: some Scene {
        WindowGroup { WorkoutListView(coordinator: coordinator) }
    }
}
