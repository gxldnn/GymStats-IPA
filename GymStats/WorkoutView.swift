import SwiftUI
import SwiftData

struct WorkoutView: View {
    @Bindable var workout: Workout
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.appAccent) private var accent
    @State private var confirmFinish = false
    @State private var confirmCancel = false

    private var cancelTitle: String { workout.finished ? "Eliminar entrenamiento" : "Cancelar entrenamiento" }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                if workout.finished {
                    Text(esDate(workout.date, .dateTime.weekday(.wide).day().month(.wide)).capitalized)
                        .font(.subheadline).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                ForEach(workout.routine.exercises) { ex in
                    let count = workout.sets.filter { $0.exercise == ex.name }.count
                    NavigationLink {
                        ExerciseView(workout: workout, exercise: ex)
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(ex.name).font(.headline).foregroundStyle(.primary)
                                Text(count == 0 ? "Sin series" : "\(count) \(count == 1 ? "serie" : "series")")
                                    .font(.subheadline)
                                    .foregroundStyle(count == 0 ? Color.secondary : accent)
                            }
                            Spacer()
                            if count > 0 {
                                Text("\(count)")
                                    .font(.title3.bold())
                                    .frame(minWidth: 36, minHeight: 36)
                                    .background(accent.opacity(0.25), in: Circle())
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
        .navigationTitle(workout.routine.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button(role: .destructive) { confirmCancel = true } label: {
                        Label(cancelTitle, systemImage: "xmark.circle")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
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
            dismiss()
        }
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
