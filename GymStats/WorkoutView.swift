import SwiftUI
import SwiftData

struct WorkoutView: View {
    @Bindable var workout: Workout
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.appAccent) private var accent
    @State private var confirmFinish = false
    @State private var confirmCancel = false
    @Query private var routines: [RoutineTemplate]
    @State private var editingRoutine: RoutineTemplate?
    @State private var confirmApply = false

    init(workout: Workout) { self.workout = workout }

    private var routine: RoutineTemplate? { routines.first { $0.uuid == workout.routineID && !$0.archived } }

    private var cancelTitle: String { workout.finished ? "Eliminar entrenamiento" : "Cancelar entrenamiento" }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                if workout.finished {
                    Text(esDate(workout.date, .dateTime.weekday(.wide).day().month(.wide)).capitalized)
                        .font(.subheadline).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                ForEach(workout.displayExercises) { ex in
                    let count = workout.sets.filter { $0.exercise == ex.name }.count
                    let target = ex.targetSets
                    let done = target > 0 && count >= target
                    NavigationLink {
                        ExerciseView(workout: workout, exercise: ex)
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(ex.name).font(.headline).foregroundStyle(.primary)
                                Text(count == 0 ? (target > 0 ? "0/\(target) series" : "Sin series")
                                    : target > 0 ? "\(count)/\(target) series" : "\(count) \(count == 1 ? "serie" : "series")")
                                    .font(.subheadline)
                                    .foregroundStyle(count == 0 ? Color.secondary : (done ? accent : Color.primary))
                            }
                            Spacer()
                            if count > 0 {
                                Text(target > 0 ? "\(count)/\(target)" : "\(count)")
                                    .font(.title3.bold())
                                    .frame(minWidth: 36, minHeight: 36)
                                    .padding(.horizontal, target > 0 ? 6 : 0)
                                    .background((done ? accent : accent.opacity(0.25)), in: Capsule())
                                    .foregroundStyle(done ? Color.white : Color.primary)
                            }
                            Image(systemName: "chevron.right").foregroundStyle(.secondary)
                        }
                        .card()
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    if workout.finished { finish() } else { confirmFinish = true }
                } label: {
                    Text(workout.finished ? "Guardar y volver" : "Finalizar entrenamiento")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).controlSize(.large)
                .tint(workout.finished ? accent : .red)
                .padding(.top, 8)
            }
            .padding()
        }
        .background(Theme.background)
        .navigationTitle(workout.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    if let routine {
                        Button { editingRoutine = routine } label: {
                            Label("Editar rutina", systemImage: "slider.horizontal.3")
                        }
                    }
                    Button(role: .destructive) { confirmCancel = true } label: {
                        Label(cancelTitle, systemImage: "xmark.circle")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .sheet(item: $editingRoutine, onDismiss: offerChanges) { r in
            NavigationStack {
                RoutineEditorView(routine: r)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) { Button("Listo") { editingRoutine = nil } }
                    }
            }
        }
        .confirmationDialog("¿Usar los cambios también en este entreno?", isPresented: $confirmApply, titleVisibility: .visible) {
            Button("Aplicar a este entreno") { applyChanges() }
            Button("Solo a los próximos", role: .cancel) {}
        } message: {
            Text("Las series que ya has registrado no se pierden en ningún caso.")
        }
        .confirmationDialog("¿\(cancelTitle)?", isPresented: $confirmCancel, titleVisibility: .visible) {
            Button(cancelTitle, role: .destructive) { discard() }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Se borrará este entrenamiento y sus \(workout.sets.count) series. No se puede deshacer.")
        }
        .confirmationDialog("¿Finalizar entrenamiento?", isPresented: $confirmFinish, titleVisibility: .visible) {
            Button("Finalizar", role: .destructive) { finish() }
            Button("Seguir entrenando", role: .cancel) {}
        } message: {
            if workout.sets.isEmpty {
                Text("No has registrado ninguna serie, se descartará.")
            } else {
                let volume = workout.sets.reduce(0) { $0 + $1.weight * Double($1.reps) }
                Text("\(workout.sets.count) series · \(Int(volume)) kg de volumen total")
            }
        }
    }

    private func finish() {
        if workout.sets.isEmpty {
            discard()
        } else {
            workout.finished = true
            try? context.save()
            BackupManager.shared.autoBackup(context)
            dismiss()
        }
    }

    /// El entreno guarda su propia lista de ejercicios; al editar la rutina se pregunta si actualizarla.
    private func offerChanges() {
        if let routine, routine.plan != workout.plan { confirmApply = true }
    }

    private func applyChanges() {
        guard let routine else { return }
        workout.plan = routine.plan
        try? context.save()
    }

    private func discard() {
        let w = workout
        dismiss()
        DispatchQueue.main.async {
            context.delete(w)
            try? context.save()
        }
    }
}
