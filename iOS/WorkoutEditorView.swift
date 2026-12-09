import SwiftUI
import TabataCore

struct WorkoutEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.locale) private var locale
    private let workout: Workout?
    private let save: (Workout) -> String?
    @State private var name: String
    @State private var work: DurationInput
    @State private var rest: DurationInput
    @State private var rounds: String
    @State private var cycles: String
    @State private var recovery: DurationInput
    @State private var error: String?

    init(workout: Workout?, save: @escaping (Workout) -> String?) {
        self.workout = workout; self.save = save
        _name = State(initialValue: workout?.name ?? "")
        _work = State(initialValue: DurationInput(seconds: workout?.workSeconds ?? 20))
        _rest = State(initialValue: DurationInput(seconds: workout?.restSeconds ?? 10))
        _rounds = State(initialValue: workout.map { String($0.rounds) } ?? "8")
        _cycles = State(initialValue: workout.map { String($0.cycles) } ?? "1")
        _recovery = State(initialValue: DurationInput(seconds: workout?.recoverySeconds ?? 60))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Vorlage") {
                    TextField("Name", text: $name).accessibilityIdentifier("workout-name")
                }
                if let error { Text(error).foregroundStyle(.red).accessibilityIdentifier("validation-error") }
                preview
                Section("Dauer und Runden") {
                    durationRow("Trainieren", input: $work, fieldID: "work-seconds", labelID: "work-label", unitID: "work-unit")
                    durationRow("Pause", input: $rest, fieldID: "rest-seconds", labelID: "rest-label", unitID: "rest-unit")
                    roundsRow
                }
                Section {
                    countRow("Zyklen", text: $cycles, fieldID: "cycles", labelID: "cycles-label")
                    durationRow("Erholungspause", input: $recovery, fieldID: "recovery-seconds", labelID: "recovery-label", unitID: "recovery-unit")
                        .disabled(!hasMultipleCycles)
                        .opacity(hasMultipleCycles ? 1 : 0.45)
                } header: { Text("Wiederholung") } footer: {
                    Text(hasMultipleCycles
                         ? "Zwischen zwei Zyklen folgt die Erholungspause statt der Rundenpause."
                         : "Mit mehr als einem Zyklus wird der Ablauf wiederholt, getrennt durch eine Erholungspause.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.paper.ignoresSafeArea())
            .navigationTitle(workout == nil ? "Neues Training" : "Training bearbeiten")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Sichern") { submit() }.accessibilityIdentifier("save-workout") }
            }
            .onAppear { work.setLocale(locale); rest.setLocale(locale); recovery.setLocale(locale) }
            .onChange(of: locale) { _, newLocale in work.setLocale(newLocale); rest.setLocale(newLocale); recovery.setLocale(newLocale) }
        }
    }

    @ViewBuilder
    private var preview: some View {
        if let w = work.seconds, let r = rest.seconds, let n = Int(rounds), w > 0, r >= 0, n > 0, n <= 500,
           let c = Int(cycles), c > 0, c <= 50, let e = c > 1 ? recovery.seconds : 0,
           let total = try? Workout(id: UUID(), name: "Vorschau", workSeconds: w, restSeconds: r, rounds: n, cycles: c, recoverySeconds: max(e, 1)).totalSeconds {
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("Ablauf").font(.serif(.headline))
                        Spacer()
                        Text(Theme.clock(total)).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    SequenceBar(workSeconds: w, restSeconds: r, rounds: n, cycles: c, recoverySeconds: e, height: 6)
                    HStack(spacing: 14) {
                        legend("Trainieren", color: Theme.copper)
                        legend("Pause", color: Theme.sage.opacity(0.55))
                        if c > 1 { legend("Erholung", color: Theme.slate) }
                    }
                    .font(.caption).foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Vorschau: \(n) Runden\(c > 1 ? ", \(c) Zyklen" : ""), Gesamtdauer \(Theme.duration(total))")
            }
        }
    }

    private func legend(_ title: String, color: Color) -> some View {
        HStack(spacing: 6) { Capsule().fill(color).frame(width: 14, height: 5); Text(title) }
    }

    private var rowLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 12))
    }

    private func durationRow(_ title: String, input: Binding<DurationInput>, fieldID: String, labelID: String, unitID: String) -> some View {
        rowLayout {
            Text(title).accessibilityIdentifier(labelID)
            HStack(spacing: 8) {
                TextField(title, text: Binding(get: { input.wrappedValue.text }, set: { input.wrappedValue.edit($0) }))
                    .keyboardType(input.wrappedValue.unit == .minutes ? .decimalPad : .numberPad)
                    .accessibilityLabel("\(title), \(input.wrappedValue.unit.title)")
                    .accessibilityIdentifier(fieldID)
                Picker("Einheit für \(title)", selection: Binding(get: { input.wrappedValue.unit }, set: { input.wrappedValue.select($0) })) {
                    ForEach(DurationInput.Unit.allCases, id: \.self) { unit in
                        Text(unit.title).tag(unit)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .accessibilityLabel("Einheit für \(title)")
                .accessibilityIdentifier(unitID)
                .fixedSize()
            }
        }
    }

    private var roundsRow: some View {
        countRow("Runden", text: $rounds, fieldID: "rounds", labelID: "rounds-label")
    }

    private var hasMultipleCycles: Bool { (Int(cycles) ?? 1) > 1 }

    private func countRow(_ title: String, text: Binding<String>, fieldID: String, labelID: String) -> some View {
        rowLayout {
            Text(title).accessibilityIdentifier(labelID)
            TextField(title, text: text)
                .keyboardType(.numberPad)
                .accessibilityLabel(title)
                .accessibilityIdentifier(fieldID)
        }
    }

    private func submit() {
        guard let workValue = work.seconds, let restValue = rest.seconds, let roundValue = Int(rounds) else {
            error = "Bitte gültige positive Zeiten und ganze Runden eingeben."; return
        }
        guard let cycleValue = Int(cycles), cycleValue >= 1 else {
            error = "Bitte eine ganze Zahl von mindestens 1 Zyklus eingeben."; return
        }
        guard let recoveryValue = recovery.seconds else {
            error = "Bitte eine gültige positive Erholungspause eingeben."; return
        }
        do {
            let item = try Workout(id: workout?.id ?? UUID(), name: name.trimmingCharacters(in: .whitespacesAndNewlines), workSeconds: workValue, restSeconds: restValue, rounds: roundValue, cycles: cycleValue, recoverySeconds: recoveryValue)
            if let message = save(item) { error = message } else { dismiss() }
        } catch Workout.ValidationError.emptyName { error = "Bitte einen Namen eingeben." }
        catch Workout.ValidationError.durationOverflow { error = "Die Dauer ist zu groß." }
        catch { self.error = "Bitte gültige positive Zeiten und ganze Runden eingeben." }
    }
}
