import SwiftUI
import SwiftData

struct HomeView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.appAccent) private var accent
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
        let doneIDs = Set(finishedToday.map(\.routineID))
        // Cada rutina programada hoy necesita su propio entreno: repetir una no tacha otra,
        // pero entrenar una rutina que no tocaba hoy (en lugar de la prevista) sí cuenta como hecha.
        return today.filter { !doneIDs.contains($0.uuid) }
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
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 6) {
                    Image(systemName: "bolt.fill")
                    Text("Entrenamiento en curso").font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(accent)
                Text(active.title).font(.largeTitle.bold())
                Text("\(active.sets.count) \(active.sets.count == 1 ? "serie registrada" : "series registradas")")
                    .font(.subheadline).foregroundStyle(.secondary)
                Button { path.append(active) } label: {
                    Text("Continuar").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).controlSize(.large).tint(accent)
            }
            .card()
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(accent.opacity(0.35), lineWidth: 1))
        } else if !pendingToday.isEmpty {
            ForEach(pendingToday, id: \.uuid) { todayCard($0) }
        } else if !finishedToday.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.seal.fill").font(.title2).foregroundStyle(accent)
                    Text("Entreno de hoy completado").font(.headline)
                }
                Text("Buen trabajo. A descansar.").font(.subheadline).foregroundStyle(.secondary)
            }
            .card()
            manualSection
        } else {
            emptyTodayCard
            manualSection
        }
    }

    private var emptyTodayCard: some View {
        VStack(spacing: 10) {
            Image(systemName: "bed.double.fill")
                .font(.system(size: 34))
                .foregroundStyle(accent.opacity(0.9))
                .frame(width: 64, height: 64)
                .background(accent.opacity(0.12), in: Circle())
            Text("Hoy descansas").font(.title3.bold())
            Text("No tienes ninguna rutina programada para hoy.")
                .font(.subheadline).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .card()
    }

    private func todayCard(_ r: RoutineTemplate) -> some View {
        let count = r.activeExercises.count
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: "calendar")
                Text("Hoy toca").font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(accent)
            Text(r.name).font(.largeTitle.bold())
            Text(count == 0 ? "Añade ejercicios en Configuración → Rutinas" : "\(count) \(count == 1 ? "ejercicio" : "ejercicios")")
                .font(.subheadline).foregroundStyle(.secondary)
            Button { start(r) } label: {
                Text("Iniciar entrenamiento").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent).controlSize(.large).tint(accent)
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
                        VStack(alignment: .leading, spacing: 2) {
                            Text(r.name).font(.body.weight(.semibold)).foregroundStyle(.primary)
                            Text(WeekdayText.describe(r.currentDays)).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "play.fill").foregroundStyle(accent)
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
