import Foundation
import HealthKit

/// HealthKit workout session (iPhone, iOS 26+) that lets the timer keep running
/// while the iPhone is locked. Asks only for permission to write workouts and
/// never saves anything: the builder's data is discarded at the end.
/// Below iOS 26, without Health or on any error/denial it reports
/// `onUnavailable` and the app behaves as before (foreground only).
@MainActor
final class HealthWorkoutSessionKeeper: NSObject, WorkoutSessionKeeping {
    private let store = HKHealthStore()
    /// Identifies the current start; late callbacks of earlier starts are ignored.
    private var attempt = 0
    private var onUnavailable: (@MainActor (WorkoutUnavailableReason) -> Void)?
    private var wantsPaused = false
    private var session: AnyObject?   // HKWorkoutSession
    private var builder: AnyObject?   // HKLiveWorkoutBuilder

    /// True while a workout session is active (used for background output).
    private(set) var isActive = false

    /// Settles the permission before the countdown (dialog only on first use).
    /// Always answers: nil = session possible, otherwise the reason.
    func prepare(completion: @escaping @MainActor (WorkoutUnavailableReason?) -> Void) {
        guard #available(iOS 26, *), HKHealthStore.isHealthDataAvailable() else { return completion(.unsupported) }
        let type = HKObjectType.workoutType()
        switch store.authorizationStatus(for: type) {
        case .sharingAuthorized: return completion(nil)
        case .sharingDenied: return completion(.denied)
        default: break
        }
        store.requestAuthorization(toShare: [type], read: []) { [weak self] _, error in
            Task { @MainActor in
                guard let self else { return completion(.failed) }
                if self.store.authorizationStatus(for: type) == .sharingAuthorized { completion(nil) }
                else { completion(error == nil ? .denied : .failed) }
            }
        }
    }

    func start(onUnavailable: @escaping @MainActor (WorkoutUnavailableReason) -> Void) {
        end()
        attempt += 1
        let token = attempt
        self.onUnavailable = onUnavailable
        wantsPaused = false
        guard #available(iOS 26, *), HKHealthStore.isHealthDataAvailable() else { return fail(token, .unsupported) }
        // E.g. after recovery without a new preparation: never ask here.
        guard store.authorizationStatus(for: HKObjectType.workoutType()) == .sharingAuthorized else { return fail(token, .denied) }
        startSession(token)
    }

    func pause() {
        wantsPaused = true
        if #available(iOS 26, *) { (session as? HKWorkoutSession)?.pause() }
    }

    func resume() {
        wantsPaused = false
        if #available(iOS 26, *) { (session as? HKWorkoutSession)?.resume() }
    }

    func end() {
        attempt += 1 // Invalidates pending authorization and delegate callbacks.
        onUnavailable = nil
        isActive = false
        if #available(iOS 26, *) {
            let builder = self.builder as? HKLiveWorkoutBuilder
            if let session = session as? HKWorkoutSession {
                session.delegate = nil
                session.end()
            }
            builder?.discardWorkout() // Nothing is saved in Health.
        }
        session = nil
        builder = nil
    }

    private func fail(_ token: Int, _ reason: WorkoutUnavailableReason = .failed) {
        guard token == attempt, let onUnavailable else { return }
        end()
        onUnavailable(reason)
    }

    private func startSession(_ token: Int) {
        guard #available(iOS 26, *) else { return fail(token, .unsupported) }
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = .highIntensityIntervalTraining
        configuration.locationType = .indoor
        do {
            let session = try HKWorkoutSession(healthStore: store, configuration: configuration)
            let builder = session.associatedWorkoutBuilder()
            session.delegate = self
            self.session = session
            self.builder = builder
            let start = Date()
            session.startActivity(with: start)
            builder.beginCollection(withStart: start) { _, _ in }
            isActive = true
            if wantsPaused { session.pause() }
        } catch {
            fail(token)
        }
    }
}

extension HealthWorkoutSessionKeeper: HKWorkoutSessionDelegate {
    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState,
                                    from fromState: HKWorkoutSessionState, date: Date) {
        guard toState == .ended || toState == .stopped else { return }
        let id = ObjectIdentifier(workoutSession)
        Task { @MainActor in self.sessionLost(id) }
    }

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        let id = ObjectIdentifier(workoutSession)
        Task { @MainActor in self.sessionLost(id) }
    }

    /// Ended or failed by the system (we detach the delegate before ending ourselves).
    private func sessionLost(_ id: ObjectIdentifier) {
        guard let session, ObjectIdentifier(session) == id else { return }
        fail(attempt)
    }
}
