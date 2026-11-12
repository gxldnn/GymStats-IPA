import SwiftUI
import SwiftData

struct HomeView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Workout.date, order: .reverse) private var workouts: [Workout]
    @State private var path: [Workout] = []
    @AppStorage("userName") private var userName = ""

    private var active: Workout? { workouts.first { !$0.finished } }
    private var todayRoutine: RoutineKind? { RoutineKind.forDate(.now) }
    private var finishedToday: Workout? {
        workouts.first { $0.finished && Calendar.current.isDateInToday($0.date) }
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 16) { content }
                    .padding()
            }
            .background(Theme.background)
            .navigationTitle("Sesión")
            .navigationDestination(for: Workout.self) { WorkoutView(workout: $0) }
        }
    }

    @ViewBuilder
    private var content: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(userName.isEmpty ? "Hola" : "Hola, \(userName)").font(.title2.bold())
                Text(esDate(.now, .dateTime.weekday(.wide).day().month(.wide)).capitalized)
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            AvatarView(size: 52)
        }

        if let active {
            VStack(alignment: .leading, spacing: 12) {
                Text("Entrenamiento en curso").font(.headline)
                Text(active.routine.title).font(.title2.bold())
                Text("\(active.sets.count) series registradas").foregroundStyle(.secondary)
                Button { path.append(active) } label: {
                    Text("Continuar").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).controlSize(.large)
            }
            .card()
        } else if finishedToday != nil {
            VStack(alignment: .leading, spacing: 8) {
                Label("Entreno de hoy completado", systemImage: "checkmark.seal.fill").font(.headline)
                Text("Buen trabajo. A descansar.").foregroundStyle(.secondary)
            }
            .card()
            manualSection
        } else if let r = todayRoutine {
            VStack(alignment: .leading, spacing: 12) {
                Text("Hoy toca").font(.headline).foregroundStyle(.secondary)
                Text(r.title).font(.largeTitle.bold())
                Text("\(r.exercises.count) ejercicios").foregroundStyle(.secondary)
                Button { start(r) } label: {
                    Text("Iniciar entrenamiento").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).controlSize(.large)
            }
            .card()
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Label("Hoy descansas", systemImage: "bed.double.fill").font(.title2.bold())
                Text("Hoy no hay rutina.").foregroundStyle(.secondary)
            }
            .card()
            manualSection
        }
    }

    private var manualSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("¿Entrenar igualmente?").font(.headline)
            ForEach(RoutineKind.allCases, id: \.self) { r in
                Button { start(r) } label: {
                    HStack {
                        VStack(alignment: .leading) {
                            Text(r.title).font(.body.bold())
                            Text(r.days).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "play.fill")
                    }
                }
                .buttonStyle(.bordered)
            }
        }
        .card()
    }

    private func start(_ routine: RoutineKind) {
        let w = Workout(routine: routine)
        context.insert(w)
        path.append(w)
    }
}
