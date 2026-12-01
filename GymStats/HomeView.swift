import SwiftUI
import SwiftData

struct HomeView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Workout.date, order: .reverse) private var workouts: [Workout]
    @Query(sort: \RoutineTemplate.position) private var routines: [RoutineTemplate]
    @State private var path: [Workout] = []
    @AppStorage("userName") private var userName = ""

    private var active: Workout? { workouts.first { !$0.finished } }
    private var activeRoutines: [RoutineTemplate] { routines.filter { !$0.archived } }
    private var finishedToday: [Workout] {
        workouts.filter { $0.finished && Calendar.current.isDateInToday($0.date) }
    }

    /// Rutinas de hoy que faltan por hacer (puede haber varias el mismo día, o ninguna).
    private var pendingToday: [RoutineTemplate] {
        let today = RoutineLibrary.scheduled(activeRoutines, on: .now)
        let done = finishedToday
        // Entrenar otra rutina en lugar de la prevista también cuenta como hecho.
        if done.count >= today.count { return [] }
        return today.filter { r in !done.contains { $0.routineID == r.uuid } }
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

        BackupNotice(workouts: workouts)

        if let active {
            VStack(alignment: .leading, spacing: 12) {
                Text("Entrenamiento en curso").font(.headline)
                Text(active.title).font(.title2.bold())
                Text("\(active.sets.count) series registradas").foregroundStyle(.secondary)
                Button { path.append(active) } label: {
                    Text("Continuar").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).controlSize(.large)
            }
            .card()
        } else if !pendingToday.isEmpty {
            ForEach(pendingToday, id: \.uuid) { todayCard($0) }
        } else if !finishedToday.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Label("Entreno de hoy completado", systemImage: "checkmark.seal.fill").font(.headline)
                Text("Buen trabajo. A descansar.").foregroundStyle(.secondary)
            }
            .card()
            manualSection
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Label("Hoy descansas", systemImage: "bed.double.fill").font(.title2.bold())
                Text("Hoy no hay rutina.").foregroundStyle(.secondary)
            }
            .card()
            manualSection
        }
    }

    private func todayCard(_ r: RoutineTemplate) -> some View {
        let count = r.activeExercises.count
        return VStack(alignment: .leading, spacing: 12) {
            Text("Hoy toca").font(.headline).foregroundStyle(.secondary)
            Text(r.name).font(.largeTitle.bold())
            Text(count == 0 ? "Añade ejercicios en Configuración → Rutinas" : "\(count) ejercicios")
                .foregroundStyle(.secondary)
            Button { start(r) } label: {
                Text("Iniciar entrenamiento").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent).controlSize(.large)
            .disabled(count == 0)
        }
        .card()
    }

    private var manualSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(activeRoutines.isEmpty ? "Crea una rutina en Configuración → Rutinas" : "¿Entrenar igualmente?")
                .font(.headline)
            ForEach(activeRoutines, id: \.uuid) { r in
                Button { start(r) } label: {
                    HStack {
                        VStack(alignment: .leading) {
                            Text(r.name).font(.body.bold())
                            Text(WeekdayText.describe(r.currentDays)).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "play.fill")
                    }
                }
                .buttonStyle(.bordered)
                .disabled(r.activeExercises.isEmpty)
            }
        }
        .card()
    }

    private func start(_ routine: RoutineTemplate) {
        let w = Workout(routineID: routine.uuid, routineName: routine.name, plan: routine.plan)
        context.insert(w)
        path.append(w)
    }
}
