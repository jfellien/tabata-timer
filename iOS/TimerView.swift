import SwiftUI
import TabataCore

struct TimerView: View {
    @ObservedObject var coordinator: SessionCoordinator
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let phase = coordinator.phaseState?.phase
        let countdown = coordinator.countdownDisplay
        let phaseColor = countdown != nil ? Theme.copper : (phase.map(Theme.color(for:)) ?? Theme.gold)
        ScrollView {
            VStack(spacing: 28) {
                #if DEBUG
                if coordinator.hasTestClock {
                    Button("Test: +10 s") { coordinator.advanceTestClock() }
                        .font(.caption).buttonStyle(.bordered).tint(Theme.ink.opacity(0.6))
                        .accessibilityIdentifier("test-clock-advance")
                    if countdown != nil {
                        Button("Test: Countdown überspringen") { coordinator.skipTestCountdown() }
                            .font(.caption).buttonStyle(.bordered).tint(Theme.ink.opacity(0.6))
                            .accessibilityIdentifier("test-countdown-skip")
                    }
                }
                #endif
                Text(coordinator.currentSession?.workout.name ?? coordinator.countdownWorkout?.name ?? "Training")
                    .font(.serif(.title3)).foregroundStyle(Theme.ink.opacity(0.65))
                    .multilineTextAlignment(.center)
                if let countdown {
                    countdownView(countdown)
                } else if coordinator.currentSession?.status == .requiresConfirmation {
                    recovery
                } else if let state = coordinator.phaseState, let session = coordinator.currentSession {
                    running(state: state, session: session, color: phaseColor)
                }
            }
            .frame(maxWidth: 520).frame(maxWidth: .infinity)
            .padding(.horizontal, 28).padding(.vertical, 20)
        }
        .foregroundStyle(Theme.ink)
        .background {
            ZStack {
                Theme.graphite
                RadialGradient(colors: [phaseColor.opacity(0.16), .clear], center: .top, startRadius: 0, endRadius: 520)
            }
            .ignoresSafeArea()
            .animation(reduceMotion ? nil : .easeInOut(duration: 1.2), value: phase)
        }
        .preferredColorScheme(.dark)
        .navigationBarTitleDisplayMode(.inline)
        // An den Anzeigegrenzen ausgerichteter Takt (monotone Uhr des Coordinators):
        // jede Zahl, auch die 0, steht eine volle Sekunde; Phasenwechsel ohne Verzug.
        // Pausiert, beendet oder ohne Training läuft kein Takt.
        .task(id: TickKey(countdown: countdown != nil, session: coordinator.currentSession?.id,
                          status: coordinator.currentSession?.status, finished: phase == .finished)) {
            while !Task.isCancelled, let wait = coordinator.timeUntilNextDisplayChange() {
                // Kleines Epsilon hinter die Grenze; Unter-/Obergrenze gegen Busy-Loop bzw. Hänger.
                let delay = min(max(wait + 0.015, 0.02), 1.05)
                try? await Task.sleep(for: .seconds(delay))
                if Task.isCancelled { break }
                coordinator.refresh()
            }
        }
    }

    private struct TickKey: Equatable {
        let countdown: Bool
        let session: UUID?
        let status: Session.Status?
        let finished: Bool
    }

    @ViewBuilder
    private func countdownView(_ number: Int) -> some View {
        let total = SessionCoordinator.countdownSeconds
        // 3 only at the exact start (empty ring); ring closes completely on 0.
        let progress = Double(total - number) / Double(total)
        let big = dynamicTypeSize.isAccessibilitySize
        ZStack {
            if !big {
                ProgressRing(progress: progress, color: Theme.copper, lineWidth: 3)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.6), value: progress)
            }
            VStack(spacing: 10) {
                Text("Gleich geht's los")
                    .font(.serif(.title3)).foregroundStyle(Theme.copper)
                Text("\(number)")
                    .font(.system(size: 120, weight: .light).monospacedDigit())
                    .minimumScaleFactor(0.4).lineLimit(1)
                    .contentTransition(reduceMotion ? .identity : .numericText(countsDown: true))
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: number)
                    .accessibilityLabel("\(number)")
                    .accessibilityIdentifier("timer-countdown")
                Text("Trainieren · Runde 1")
                    .font(.footnote.weight(.semibold)).tracking(2)
                    .foregroundStyle(Theme.ink.opacity(0.5))
            }
            .padding(big ? 0 : 44)
        }
        .aspectRatio(big ? nil : 1, contentMode: .fit)
        .frame(maxWidth: 340)
        .padding(.vertical, 8)

        Button(role: .cancel) { coordinator.cancelCountdown() } label: {
            Text("Abbrechen").frame(maxWidth: .infinity).padding(.vertical, 6)
        }
        .buttonStyle(.bordered).tint(Theme.ink.opacity(0.7)).controlSize(.large)
        .accessibilityIdentifier("timer-countdown-cancel")
        .padding(.top, 8)
    }

    private var recovery: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Zeit ungewiss").font(.serif(.largeTitle))
            Text("Die App war geschlossen. Die vergangene Zeit ist unbekannt. Du kannst ab dem letzten gespeicherten Stand fortsetzen oder das Training beenden.")
                .foregroundStyle(Theme.ink.opacity(0.75))
            Button { act { try coordinator.confirmRecovery() } } label: {
                Text("Ab letztem Stand fortsetzen").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent).tint(Theme.sage).controlSize(.large)
            .accessibilityIdentifier("recover-session")
            Button("Training beenden", role: .destructive) { act { try coordinator.stop() } }
                .buttonStyle(.bordered).controlSize(.large).frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private func running(state: PhaseState, session: Session, color: Color) -> some View {
        let workout = session.workout
        let phaseLength: Int = {
            switch state.phase {
            case .work: return workout.workSeconds
            case .rest: return workout.restSeconds
            case .recovery: return workout.recoverySeconds
            case .finished: return 1
            }
        }()
        let phaseProgress = state.phase == .finished ? 1 : 1 - Double(state.displayRemainingSeconds) / Double(max(phaseLength, 1))
        let displayedTime = Theme.clock(state.displayRemainingSeconds)
        let big = dynamicTypeSize.isAccessibilitySize

        ZStack {
            if !big {
                ProgressRing(progress: phaseProgress, color: color, lineWidth: 3)
                    .animation(reduceMotion ? nil : .linear(duration: 0.9), value: phaseProgress)
            }
            VStack(spacing: 10) {
                Text(Theme.name(for: state.phase).uppercased())
                    .font(.footnote.weight(.semibold)).tracking(3)
                    .foregroundStyle(color)
                    .accessibilityIdentifier("timer-phase")
                Text(displayedTime)
                    .font(.system(size: 88, weight: .light, design: .default).monospacedDigit())
                    .minimumScaleFactor(0.4).lineLimit(1)
                    .contentTransition(reduceMotion ? .identity : .numericText(countsDown: true))
                    .accessibilityLabel("Restzeit")
                    .accessibilityValue(displayedTime)
                    .accessibilityIdentifier("timer-remaining")
                Text(state.phase == .recovery ? "Als Nächstes: Zyklus \(state.cycle + 1)" : "Runde \(state.round) von \(workout.rounds)")
                    .font(.serif(.body)).foregroundStyle(Theme.ink.opacity(0.7))
                    .accessibilityIdentifier("timer-round")
                if workout.cycles > 1 {
                    Text("Zyklus \(state.cycle) von \(workout.cycles)")
                        .font(.footnote.weight(.medium)).tracking(1)
                        .foregroundStyle(Theme.ink.opacity(0.5))
                        .accessibilityIdentifier("timer-cycle")
                }
            }
            .padding(big ? 0 : 44)
        }
        .aspectRatio(big ? nil : 1, contentMode: .fit)
        .frame(maxWidth: 340)
        .padding(.vertical, 8)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.8), value: state.phase)

        VStack(alignment: .leading, spacing: 10) {
            ProgressView(value: Double(workout.totalSeconds - state.displayTotalRemainingSeconds), total: Double(workout.totalSeconds))
                .tint(Theme.ink.opacity(0.55)).accessibilityLabel("Gesamtfortschritt")
            Text("Gesamt: noch \(Theme.clock(state.displayTotalRemainingSeconds))")
                .font(.footnote.monospacedDigit()).foregroundStyle(Theme.ink.opacity(0.6))
                .accessibilityIdentifier("timer-total")
        }

        VStack(spacing: 12) {
            if state.phase != .finished {
                Button { act { if session.status == .paused { try coordinator.resume() } else { try coordinator.pause() } } } label: {
                    Text(session.status == .paused ? "Fortsetzen" : "Pause")
                        .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent).tint(Theme.ink).foregroundStyle(Theme.graphite)
                .controlSize(.large)
                .accessibilityIdentifier("timer-toggle")
            }
            Button(role: .destructive) { act { try coordinator.stop() } } label: {
                Text(state.phase == .finished ? "Fertig" : "Training beenden")
                    .frame(maxWidth: .infinity).padding(.vertical, 6)
            }
            .buttonStyle(.bordered).tint(state.phase == .finished ? Theme.gold : Theme.ink.opacity(0.7))
            .controlSize(.large).accessibilityIdentifier("timer-stop")
        }
        .padding(.top, 8)
    }

    private func act(_ action: () throws -> Void) { do { try action() } catch { coordinator.errorMessage = error.localizedDescription } }
}
