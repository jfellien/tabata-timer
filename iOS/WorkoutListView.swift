import SwiftUI
import TabataCore

struct WorkoutListView: View {
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var coordinator: SessionCoordinator
    @State private var workouts: [Workout] = []
    /// Öffnen und Inhalt des Editors hängen an einem einzigen Wert, damit der
    /// Editor nie mit einem veralteten (leeren) Training erscheint.
    @State private var editorTarget: EditorTarget?
    @State private var error: String?
    @State private var localErrorID = UUID()
    private let store: WorkoutStore

    private struct EditorTarget: Identifiable {
        let id = UUID()
        let workout: Workout?
    }

    init(coordinator: SessionCoordinator) {
        self.coordinator = coordinator
        Self.applySerifTitles()
        #if DEBUG
        if let token = ProcessInfo.processInfo.environment["UI_TEST_TOKEN"] {
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent("ui-\(token)", isDirectory: true)
            store = WorkoutStore(url: directory.appendingPathComponent("workouts.json"))
            return
        }
        #endif
        store = WorkoutStore()
    }

    var body: some View {
        NavigationStack {
            Group {
                if coordinator.currentSession != nil || coordinator.countdownRemaining != nil {
                    TimerView(coordinator: coordinator)
                } else {
                    List {
                        if workouts.isEmpty {
                            ContentUnavailableView {
                                Label("Noch keine Trainings", systemImage: "timer")
                            } description: {
                                Text("Erstelle deine erste Vorlage.")
                            }
                            .listRowBackground(Color.clear)
                        }
                        ForEach(workouts, id: \.id) { workout in
                            card(for: workout)
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.hidden)
                                .listRowInsets(EdgeInsets(top: 7, leading: 20, bottom: 7, trailing: 20))
                        }.onDelete { offsets in
                            for index in offsets { perform { try store.delete(id: workouts[index].id) } }
                            load()
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .background(Theme.paper.ignoresSafeArea())
                    .navigationTitle("Trainings")
                    .toolbar { Button("Neu", systemImage: "plus") { editorTarget = EditorTarget(workout: nil) }.accessibilityIdentifier("new-workout") }
                }
            }
            .sheet(item: $editorTarget) { target in
                WorkoutEditorView(workout: target.workout) { workout in
                    do { try store.save(workout); load(); return nil }
                    catch { return "Speichern fehlgeschlagen: \(error.localizedDescription)" }
                }
            }
            .onAppear(perform: load)
            .onChange(of: scenePhase) { _, phase in
                coordinator.appActivityChanged(isActive: phase == .active)
                coordinator.refresh()
            }
            // Each message is its own alert (own identity). The setter runs
            // during a view update and only dismisses; OK clears exactly the
            // presented message, so a hint queued behind it is shown next.
            .alert("Hinweis", isPresented: Binding(get: { shownMessage != nil }, set: { _ in }),
                   presenting: shownMessage) { message in
                Button("OK", role: .cancel) {
                    if message.id == localErrorID { error = nil } else { coordinator.dismissMessage(message.text) }
                }
            } message: { message in Text(message.text) }
        }
        .tint(Theme.tint)
    }

    /// Local errors first, then the coordinator's message.
    private var shownMessage: SessionCoordinator.Message? {
        if let error { return SessionCoordinator.Message(id: localErrorID, text: error) }
        return coordinator.message
    }

    private func card(for workout: Workout) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(workout.name).font(.serif(.title2)).foregroundStyle(.primary)
                Spacer(minLength: 12)
                Text(Theme.clock(workout.totalSeconds))
                    .font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                    .accessibilityLabel("Gesamtdauer \(Theme.duration(workout.totalSeconds))")
            }
            SequenceBar(workSeconds: workout.workSeconds, restSeconds: workout.restSeconds, rounds: workout.rounds, cycles: workout.cycles, recoverySeconds: workout.recoverySeconds, height: 5)
            Text("\(workout.rounds) Runden · \(Theme.duration(workout.workSeconds)) Trainieren · \(Theme.duration(workout.restSeconds)) Pause" + (workout.cycles > 1 ? " · \(workout.cycles) Zyklen · \(Theme.duration(workout.recoverySeconds)) Erholung" : ""))
                .font(.footnote).foregroundStyle(.secondary)
            HStack(spacing: 10) {
                Button { perform { try coordinator.startCountdown(workout: workout) } } label: {
                    Text("Starten").font(.subheadline.weight(.semibold)).padding(.horizontal, 6)
                }
                .buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
                .accessibilityIdentifier("start-\(workout.name)")
                Button("Bearbeiten") { editorTarget = EditorTarget(workout: workout) }
                    .font(.subheadline)
                    .buttonStyle(.bordered).buttonBorderShape(.capsule)
                    .accessibilityIdentifier("edit-\(workout.name)")
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.primary.opacity(0.06)))
        .shadow(color: .black.opacity(0.04), radius: 10, y: 4)
    }

    /// Große Navigationstitel in New York (serif).
    static func applySerifTitles() {
        let large = UIFont.preferredFont(forTextStyle: .largeTitle)
        let inline = UIFont.preferredFont(forTextStyle: .headline)
        let appearance = UINavigationBar.appearance()
        if let d = large.fontDescriptor.withDesign(.serif)?.withSymbolicTraits(.traitBold) {
            appearance.largeTitleTextAttributes = [.font: UIFont(descriptor: d, size: 0)]
        }
        if let d = inline.fontDescriptor.withDesign(.serif) {
            appearance.titleTextAttributes = [.font: UIFont(descriptor: d, size: 0)]
        }
    }

    private func load() {
        do { workouts = try store.load() }
        catch { self.error = "Trainings konnten nicht geladen werden: \(error.localizedDescription)" }
    }
    private func perform(_ action: () throws -> Void) {
        do { try action() } catch { self.error = error.localizedDescription }
    }
}
