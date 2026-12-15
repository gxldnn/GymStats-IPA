import SwiftUI
import SwiftData

struct SetSliders: View {
    @Binding var weight: Double
    @Binding var reps: Double
    /// Si no es nil, el peso se edita como lastre: el slider mueve este valor y `weight`
    /// se recalcula como peso corporal + lastre.
    var ballast: Binding<Double>? = nil
    var bodyWeight: Double? = nil

    var body: some View {
        VStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                if let ballast {
                    Text("Lastre").font(.subheadline).foregroundStyle(.secondary)
                    HStack {
                        stepButton("minus") { ballast.wrappedValue = max(-50, ballast.wrappedValue - 2.5) }
                        Spacer()
                        Text(ballastLabel(ballast.wrappedValue))
                            .font(.system(size: 40, weight: .bold, design: .rounded))
                            .monospacedDigit()
                        Spacer()
                        stepButton("plus") { ballast.wrappedValue = min(150, ballast.wrappedValue + 2.5) }
                    }
                    Slider(value: ballast, in: -50...150, step: 2.5)
                    if let bodyWeight {
                        Text("Peso total: \(formatWeight(bodyWeight + ballast.wrappedValue)) kg (\(formatWeight(bodyWeight)) kg de ti + \(ballastLabel(ballast.wrappedValue)) de lastre)")
                            .font(.caption).foregroundStyle(.secondary)
                    } else {
                        Label("Define tu peso corporal en Configuración → Perfil para ver el peso total.", systemImage: "exclamationmark.triangle")
                            .font(.caption).foregroundStyle(.orange)
                    }
                } else {
                    Text("Peso").font(.subheadline).foregroundStyle(.secondary)
                    HStack {
                        stepButton("minus") { weight = max(0, weight - 2.5) }
                        Spacer()
                        Text("\(formatWeight(weight)) kg")
                            .font(.system(size: 40, weight: .bold, design: .rounded))
                            .monospacedDigit()
                        Spacer()
                        stepButton("plus") { weight = min(200, weight + 2.5) }
                    }
                    Slider(value: $weight, in: 0...200, step: 2.5)
                }
            }
            .card()

            VStack(alignment: .leading, spacing: 8) {
                Text("Repeticiones").font(.subheadline).foregroundStyle(.secondary)
                HStack {
                    stepButton("minus") { reps = max(1, reps - 1) }
                    Spacer()
                    Text("\(Int(reps)) reps")
                        .font(.system(size: 40, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    Spacer()
                    stepButton("plus") { reps = min(40, reps + 1) }
                }
                Slider(value: $reps, in: 1...40, step: 1)
            }
            .card()
        }
        .sensoryFeedback(.selection, trigger: weight)
        .sensoryFeedback(.selection, trigger: reps)
    }

    private func ballastLabel(_ v: Double) -> String {
        (v >= 0 ? "+" : "") + formatWeight(v) + " kg"
    }

    private func stepButton(_ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.title3.bold()).frame(width: 44, height: 44)
        }
        .buttonStyle(.bordered)
    }
}

struct ExerciseView: View {
    let workout: Workout
    let exercise: ExerciseDef
    @Environment(\.modelContext) private var context
    @Environment(\.appAccent) private var accent
    @Query private var history: [SetEntry]
    @Query private var records: [ManualRecord]

    @State private var variant = ""
    @State private var weight: Double = 20
    @State private var reps: Double = 8
    @State private var savedTick = 0
    @State private var deleteTick = 0
    @State private var prTick = 0
    @State private var prMessage: String?
    @State private var editing: SetEntry?

    init(workout: Workout, exercise: ExerciseDef) {
        self.workout = workout
        self.exercise = exercise
        let name = exercise.name
        _history = Query(filter: #Predicate<SetEntry> { $0.exercise == name },
                         sort: \SetEntry.timestamp)
        _records = Query(filter: #Predicate<ManualRecord> { $0.exercise == name },
                         sort: \ManualRecord.date, order: .reverse)
    }

    private var todaysSets: [SetEntry] {
        workout.sets.filter { $0.exercise == exercise.name }.sorted { $0.timestamp < $1.timestamp }
    }

    private var isWeighted: Bool { exercise.isWeighted(variant) }
    private var bodyWeight: Double? { BodyProfile.weight }

    /// El lastre que se desliza; al cambiarlo, `weight` pasa a ser peso corporal + lastre.
    private var ballastBinding: Binding<Double> {
        Binding(
            get: { weight - (bodyWeight ?? 0) },
            set: { weight = (bodyWeight ?? 0) + $0 }
        )
    }

    private func weightLabel(_ w: Double) -> String {
        guard isWeighted, let bodyWeight else { return "\(formatWeight(w)) kg" }
        let ballast = w - bodyWeight
        return "\(formatWeight(w)) kg total (\(ballast >= 0 ? "+" : "")\(formatWeight(ballast)) kg lastre)"
    }

    /// Series del historial que cuentan para la variante elegida.
    private var relevantHistory: [SetEntry] {
        history.filter { exercise.variants.isEmpty || $0.variant == variant }
    }

    /// Última sesión anterior a la actual para este ejercicio.
    private var lastSession: (date: String, text: String)? {
        let cal = Calendar.es
        let others = relevantHistory.filter { $0.workout?.persistentModelID != workout.persistentModelID }
        guard let lastDay = others.map({ cal.startOfDay(for: $0.timestamp) }).max() else { return nil }
        let session = others
            .filter { cal.startOfDay(for: $0.timestamp) == lastDay }
            .sorted { $0.timestamp < $1.timestamp }

        var groups: [(weight: Double, reps: [Int])] = []
        for s in session {
            if let last = groups.last, last.weight == s.weight {
                groups[groups.count - 1].reps.append(s.reps)
            } else {
                groups.append((s.weight, [s.reps]))
            }
        }
        let text = groups
            .map { "\(weightLabel($0.weight)) × \($0.reps.map(String.init).joined(separator: ", "))" }
            .joined(separator: "  ·  ")
        return (esDate(lastDay, .dateTime.day().month(.abbreviated)), text)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if !exercise.variants.isEmpty {
                    Picker("Variante", selection: $variant) {
                        ForEach(exercise.variants, id: \.self) { Text($0).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }

                if let last = lastSession {
                    VStack(alignment: .leading, spacing: 4) {
                        Label("Última vez · \(last.date)", systemImage: "clock.arrow.circlepath")
                            .font(.footnote).foregroundStyle(.secondary)
                        Text(last.text).font(.headline)
                    }
                    .card()
                }

                SetSliders(weight: $weight, reps: $reps,
                          ballast: isWeighted ? ballastBinding : nil,
                          bodyWeight: isWeighted ? bodyWeight : nil)

                manualPRCard

                Button { save() } label: {
                    Label(exercise.targetSets > 0
                        ? "Guardar serie \(todaysSets.count + 1) de \(exercise.targetSets)"
                        : "Guardar serie \(todaysSets.count + 1)", systemImage: "checkmark.circle.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).controlSize(.large)

                if !todaysSets.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(workout.finished ? "Series del entreno" : "Series de hoy").font(.headline)
                        ForEach(Array(todaysSets.enumerated()), id: \.element.persistentModelID) { i, s in
                            HStack(spacing: 12) {
                                Text("\(i + 1)").font(.headline).foregroundStyle(.secondary).frame(width: 24)
                                VStack(alignment: .leading) {
                                    Text("\(weightLabel(s.weight)) × \(s.reps)").font(.body.bold())
                                    if !s.variant.isEmpty {
                                        Text(s.variant).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                Button { editing = s } label: { Image(systemName: "pencil") }
                                    .buttonStyle(.bordered)
                                Button(role: .destructive) { delete(s) } label: { Image(systemName: "trash") }
                                    .buttonStyle(.bordered)
                            }
                            if i < todaysSets.count - 1 { Divider() }
                        }
                    }
                    .card()
                }
            }
            .padding()
        }
        .background(Theme.background)
        .navigationTitle(exercise.name)
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.success, trigger: savedTick)
        .sensoryFeedback(.warning, trigger: deleteTick)
        .sensoryFeedback(.impact(weight: .heavy), trigger: prTick)
        .overlay(alignment: .top) { prBanner }
        .sheet(item: $editing) { EditSetView(entry: $0, weighted: exercise.isWeighted($0.variant), bodyWeight: bodyWeight) }
        .onAppear {
            // Siempre se abre con la variante por defecto del ejercicio
            variant = exercise.defaultVariant ?? exercise.variants.first ?? ""
            apply(exercise.variants.isEmpty ? lastSet(variant: nil) : lastSet(variant: variant))
        }
        .onChange(of: variant) { _, v in apply(lastSet(variant: v)) }
    }

    private var manualRecord: ManualRecord? {
        records.first { $0.variant == variant }
    }

    private var manualPRCard: some View {
        HStack(spacing: 8) {
            Image(systemName: "medal.fill").foregroundStyle(.yellow)
            Text("PR").font(.caption.bold())
            if let record = manualRecord {
                Text("\(weightLabel(record.weight)) × \(record.reps)")
                    .font(.caption).foregroundStyle(accent)
            } else {
                Text("Sin marcar").font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            Button { markRecord() } label: {
                Label("Marcar", systemImage: "flag")
                    .font(.caption)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(.vertical, 4)
    }

    private func markRecord() {
        if let record = manualRecord {
            record.weight = weight
            record.reps = Int(reps)
            record.date = .now
        } else {
            context.insert(ManualRecord(exercise: exercise.name, variant: variant, weight: weight, reps: Int(reps)))
        }
        try? context.save()
    }

    @ViewBuilder
    private var prBanner: some View {
        if let m = prMessage {
            HStack(spacing: 12) {
                Image(systemName: "trophy.fill").font(.title).foregroundStyle(.white)
                VStack(alignment: .leading, spacing: 2) {
                    Text("¡Nuevo récord!").font(.headline)
                    Text(m).font(.subheadline)
                }
                Spacer()
            }
            .foregroundStyle(.white)
            .padding(14)
            .background(accent, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .padding(.horizontal)
            .padding(.top, 8)
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }

    private func lastSet(variant: String?) -> SetEntry? {
        if let variant {
            return history.last { $0.variant == variant }
        }
        return history.last
    }

    private func apply(_ entry: SetEntry?) {
        guard let entry else { return }
        weight = entry.weight
        reps = min(40, max(1, Double(entry.reps)))
    }

    private func delete(_ entry: SetEntry) {
        withAnimation(.snappy) {
            workout.sets.removeAll { $0.persistentModelID == entry.persistentModelID }
            context.delete(entry)
            try? context.save()
        }
        deleteTick += 1
    }

    private func save() {
        // Récords: se comparan con el historial previo de este ejercicio y variante
        var records: [String] = []
        let prior = relevantHistory
        if weight > 0, !prior.isEmpty {
            let bestWeight = prior.map(\.weight).max() ?? 0
            let best1RM = prior.map { estimated1RM($0.weight, $0.reps) }.max() ?? 0
            let new1RM = estimated1RM(weight, Int(reps))
            if weight > bestWeight { records.append("Peso máx. \(formatWeight(weight)) kg") }
            if new1RM > best1RM + 0.01 {
                records.append("1RM est. \(formatWeight((new1RM * 10).rounded() / 10)) kg")
            }
        }

        let s = SetEntry(exercise: exercise.name, variant: variant, weight: weight, reps: Int(reps))
        // En entrenos de días pasados la serie se fecha en ese día
        if !Calendar.es.isDate(workout.date, inSameDayAs: .now) {
            s.timestamp = workout.date.addingTimeInterval(Double(workout.sets.count) * 60)
        }
        context.insert(s)
        s.workout = workout
        try? context.save()
        savedTick += 1
        // El temporizador se activa exclusivamente al guardar esta serie.
        RestTimer.shared.start()

        if !records.isEmpty { showPR(records.joined(separator: "  ·  ")) }
    }

    private func showPR(_ text: String) {
        withAnimation(.spring) { prMessage = text }
        prTick += 1
        let tick = prTick
        Task {
            try? await Task.sleep(for: .seconds(3.5))
            if prTick == tick { withAnimation { prMessage = nil } }
        }
    }
}

struct EditSetView: View {
    @Bindable var entry: SetEntry
    var weighted = false
    var bodyWeight: Double? = nil
    @Environment(\.dismiss) private var dismiss

    private var ballastBinding: Binding<Double> {
        Binding(
            get: { entry.weight - (bodyWeight ?? 0) },
            set: { entry.weight = (bodyWeight ?? 0) + $0 }
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                SetSliders(
                    weight: $entry.weight,
                    reps: Binding(
                        get: { Double(entry.reps) },
                        set: { entry.reps = Int($0) }
                    ),
                    ballast: weighted ? ballastBinding : nil,
                    bodyWeight: weighted ? bodyWeight : nil
                )
                .padding()
            }
            .background(Theme.background)
            .navigationTitle("Editar serie")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Listo") { dismiss() } }
            }
        }
        .presentationDetents([.large])
    }
}
