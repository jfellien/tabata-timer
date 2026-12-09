import SwiftUI

@main
struct TabataTimerWatchApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var receiver: WatchStatusReceiver
    #if DEBUG
    private let testPlayer: WatchUITestPlayer?
    #endif

    init() {
        #if DEBUG
        if let harness = WatchUIHarness.fromLaunchArguments() {
            _receiver = StateObject(wrappedValue: harness.receiver)
            testPlayer = harness.player
            return
        }
        testPlayer = nil
        #endif
        // Owns and activates the actual WCSession adapter for the app lifetime.
        _receiver = StateObject(wrappedValue: WatchStatusReceiver())
    }

    var body: some Scene {
        WindowGroup {
            #if DEBUG
            WatchStatusView(receiver: receiver, testPlayer: testPlayer)
                .onAppear { receiver.setActive(scenePhase == .active) }
                .onChange(of: scenePhase) { _, phase in receiver.setActive(phase == .active) }
            #else
            WatchStatusView(receiver: receiver)
                .onAppear { receiver.setActive(scenePhase == .active) }
                .onChange(of: scenePhase) { _, phase in receiver.setActive(phase == .active) }
            #endif
        }
    }
}
