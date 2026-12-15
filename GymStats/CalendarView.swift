import SwiftUI
import SwiftData

private enum DayStatus { case trained, missed, today, scheduled, rest }

struct CalendarTabView: View {
    @Query(sort: \Workout.date) private var workouts: [Workout]
    @Query(sort: \SetEntry.timestamp) private var allSets: [SetEntry]
    @Query(sort: \RoutineTemplate.position) private var routines: [RoutineTemplate]
    @Environment(\.appAccent) private var accent
    @Environment(\.modelContext) private var context
    @AppStorage("startDate") private var startTime: Double = 0
    @AppStorage("stagnationEnabled") private var stagnationEnabled = true
    @AppStorage("stagnationDays") private var stagnationDays = 28

    @State private var path: [Workout] = []
    @State private var confirmDelete = false

    @State private var month: Date = Calendar.es.date(from: Calendar.es.dateComponents([.year, .month], from: .now))!
    @State private var selected: Date = Calendar.es.startOfDay(for: .now)

    private let cal = Calendar.es
    private let weekdayNames = ["L", "M", "X", "J", "V", "S", "D"]

    // MARK: Datos

    private var today: Date { cal.startOfDay(for: .now) }

    private var trainedDays: [Date: [Workout]] {
        Dictionary(grouping: workouts.filter { !$0.sets.isEmpty }, by: { cal.startOfDay(for: $0.date) })
    }

    private var firstDay: Date {
        let start = startTime > 0 ? cal.startOfDay(for: Date(timeIntervalSince1970: startTime)) : today
        return min(start, trainedDays.keys.min() ?? start)
    }

    private func status(_ d: Date) -> DayStatus {
        if trainedDays[d] != nil { return .trained }
        let rest = scheduled(d).isEmpty
        if d == today { return rest ? .rest : .today }
        if rest { return .rest }
        if d < today { return d >= firstDay ? .missed : .rest }
        return .scheduled
    }

    private func scheduled(_ d: Date) -> [RoutineTemplate] { RoutineLibrary.scheduled(routines, on: d) }

    private func weekStart(_ d: Date) -> Date {
        cal.dateInterval(of: .weekOfYear, for: d)?.start ?? d
    }

    private func previousWeek(_ w: Date) -> Date {
        cal.date(byAdding: .weekOfYear, value: -1, to: w) ?? w.addingTimeInterval(-7 * 86400)
    }

    /// Días de entreno para cumplir una semana: los que tenía programados (4 si no había ninguno).
    private func target(_ week: Date) -> Int {
        let days = (0..<7).filter { i in
            guard let d = cal.date(byAdding: .day, value: i, to: week) else { return false }
            return !scheduled(d).isEmpty
        }.count
        return days == 0 ? 4 : days
    }

    /// Una semana cuenta como cumplida al entrenar tantos días como había programados (lunes a domingo).
    private var streaks: (current: Int, best: Int, thisWeek: Int, target: Int) {
        var counts: [Date: Int] = [:]
        for d in trainedDays.keys { counts[weekStart(d), default: 0] += 1 }

        let thisWeek = weekStart(today)
        var w = thisWeek
        if (counts[w] ?? 0) < target(w) { w = previousWeek(w) }   // la semana en curso no rompe la racha
        var current = 0
        while (counts[w] ?? 0) >= target(w) {
            current += 1
            w = previousWeek(w)
        }

        let done = counts.filter { $0.value >= target($0.key) }.keys.sorted()
        var best = 0, run = 0
        var prev: Date?
        for d in done {
            if let p = prev, cal.date(byAdding: .weekOfYear, value: 1, to: p) == d { run += 1 } else { run = 1 }
            best = max(best, run)
            prev = d
        }
        return (current, best, counts[thisWeek] ?? 0, target(thisWeek))
    }

    private var cells: [Date?] {
        let count = cal.range(of: .day, in: .month, for: month)?.count ?? 30
        let offset = (cal.component(.weekday, from: month) - cal.firstWeekday + 7) % 7
        var out: [Date?] = Array(repeating: nil, count: offset)
        for i in 0..<count { out.append(cal.date(byAdding: .day, value: i, to: month)) }
        return out
    }

    private var stagnantExercises: [String] {
        guard stagnationEnabled else { return [] }
        let days = max(14, stagnationDays)
        let threshold = cal.date(byAdding: .day, value: -days, to: .now) ?? .now
        let recentCutoff = cal.date(byAdding: .day, value: -14, to: .now) ?? .now
        let groups = Dictionary(grouping: allSets.filter { $0.weight > 0 }, by: { "\($0.exercise)|\($0.variant)" })
        return groups.compactMap { key, entries in
            let sessions = Dictionary(grouping: entries, by: { cal.startOfDay(for: $0.timestamp) })
            guard sessions.count >= 3,
                  let latest = entries.map(\.timestamp).max(), latest >= recentCutoff,
                  let best = entries.max(by: { $0.weight < $1.weight }),
                  best.timestamp < threshold else { return nil }
            return key.components(separatedBy: "|").first
        }.uniqued()
    }

    private var stagnationCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Posible estancamiento", systemImage: "exclamationmark.triangle.fill")
                .font(.headline).foregroundStyle(.orange)
            Text("No has superado tu mejor peso recientemente en: \(stagnantExercises.joined(separator: ", ")). Revisa la técnica, recuperación y planificación; valora aumentar progresivamente la intensidad o cambiar la estrategia.")
                .font(.subheadline).foregroundStyle(.secondary)
        }
        .card()
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.orange.opacity(0.45), lineWidth: 1))
    }

    private var monthDays: [Date] { cells.compactMap { $0 } }
    private var trainedCount: Int { monthDays.filter { status($0) == .trained }.count }
    private var missedCount: Int { monthDays.filter { status($0) == .missed }.count }

    // MARK: Vista

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 16) {
                    streakCard
                    if !stagnantExercises.isEmpty {
                        stagnationCard
                    }
                    summary
                    calendarCard
                    detail(for: selected)
                }
                .padding()
            }
            .background(Theme.background)
            .navigationTitle("Calendario")
            .navigationDestination(for: Workout.self) { WorkoutView(workout: $0) }
            .sensoryFeedback(.selection, trigger: selected)
            .onAppear(perform: cleanUpEmptyWorkouts)
            .confirmationDialog("¿Eliminar el entreno de este día?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Eliminar entreno", role: .destructive) { deleteDay(selected) }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("Se borrarán todas sus series. No se puede deshacer.")
            }
        }
    }

    private var streakCard: some View {
        let st = streaks
        return HStack(spacing: 14) {
            Image(systemName: "flame.fill")
                .font(.largeTitle)
                .foregroundStyle(st.current > 0 ? Color.orange : Color.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(st.current) \(st.current == 1 ? "semana" : "semanas") de racha")
                    .font(.headline)
                Text("Mejor racha: \(st.best)").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 6) {
                HStack(spacing: 5) {
                    ForEach(0..<st.target, id: \.self) { i in
                        Circle()
                            .fill(i < st.thisWeek ? accent : Color.white.opacity(0.15))
                            .frame(width: 12, height: 12)
                    }
                }
                Text("\(min(st.thisWeek, st.target))/\(st.target) esta semana").font(.caption).foregroundStyle(.secondary)
            }
        }
        .card()
    }

    private var summary: some View {
        let total = trainedCount + missedCount
        let pct = total == 0 ? "–" : "\(Int(Double(trainedCount) / Double(total) * 100))%"
        return HStack(spacing: 12) {
            chip("\(trainedCount)", "Entrenos", accent)
            chip("\(missedCount)", "Faltas", .red)
            chip(pct, "Asistencia", .white)
        }
    }

    private func chip(_ value: String, _ label: String, _ color: Color) -> some View {
        VStack(spacing: 3) {
            Text(value).font(.title2.bold()).foregroundStyle(color)
            Text(label).font(.caption.weight(.medium)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var calendarCard: some View {
        VStack(spacing: 12) {
            HStack {
                Button { changeMonth(-1) } label: { Image(systemName: "chevron.left").frame(width: 40, height: 40) }
                Spacer()
                Text(esDate(month, .dateTime.month(.wide).year()).capitalized)
                    .font(.title3.bold())
                Spacer()
                Button { changeMonth(1) } label: { Image(systemName: "chevron.right").frame(width: 40, height: 40) }
            }

            // Grid normal (no "lazy"): un mes son como mucho 42 celdas, y al no reciclar
            // vistas se evita el parpadeo de texto de otra celda que daba LazyVGrid aquí
            // dentro del ScrollView al deslizar.
            VStack(spacing: 8) {
                HStack(spacing: 6) {
                    ForEach(0..<7, id: \.self) { i in
                        Text(weekdayNames[i]).font(.caption.bold()).foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                    }
                }
                let rows = cells.chunked(into: 7)
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    HStack(spacing: 6) {
                        ForEach(Array(row.enumerated()), id: \.offset) { _, d in
                            Group {
                                if let d { dayCell(d) } else { Color.clear.frame(height: 48) }
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                }
            }
        }
        .card()
    }

    private func changeMonth(_ delta: Int) {
        if let m = cal.date(byAdding: .month, value: delta, to: month) {
            withAnimation(.snappy) { month = m }
        }
    }

    private func dayCell(_ d: Date) -> some View {
        let st = status(d)
        let isSelected = d == selected
        let isToday = d == today
        let number = cal.component(.day, from: d)

        return Button {
            withAnimation(.snappy) { selected = d }
        } label: {
            ZStack {
                Circle()
                    .fill(fill(st))
                    .overlay(Circle().stroke(stroke(st), lineWidth: isToday ? 2.5 : 2))
                    .frame(width: 40, height: 40)
                Text("\(number)")
                    .font(.callout.weight(isToday ? .bold : .semibold))
                    .foregroundStyle(st == .rest || st == .scheduled ? Color.secondary : Color.white)
                if st == .missed {
                    Image(systemName: "xmark")
                        .font(.system(size: 8, weight: .heavy))
                        .foregroundStyle(.red)
                        .offset(y: 16)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .background(isSelected ? Color.white.opacity(0.12) : Color.clear,
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(isSelected ? accent.opacity(0.5) : Color.clear, lineWidth: 1.5)
            )
        }
        .buttonStyle(.plain)
    }

    private func fill(_ st: DayStatus) -> Color {
        switch st {
        case .trained: accent
        case .missed: Color.red.opacity(0.18)
        default: Color.clear
        }
    }

    private func stroke(_ st: DayStatus) -> Color {
        switch st {
        case .missed: Color.red.opacity(0.8)
        case .today: accent
        case .scheduled: Color.white.opacity(0.15)
        default: Color.clear
        }
    }

    // MARK: Detalle del día

    @ViewBuilder
    private func detail(for d: Date) -> some View {
        let planned = scheduled(d).map(\.name).joined(separator: " + ")
        let dateText = esDate(d, .dateTime.weekday(.wide).day().month(.wide))

        switch status(d) {
        case .trained:
            trainedCard(d)
        case .missed:
            missedCard(planned, dateText)
            createCard(d)
        case .today:
            infoCard("Hoy toca \(planned)", "Aún no has entrenado. ¡A por ello!", "flame.fill", accent)
            createCard(d)
        case .scheduled:
            infoCard("Previsto: \(planned)", dateText.capitalized, "calendar.badge.clock", .secondary)
        case .rest:
            infoCard("Día de descanso", dateText.capitalized, "bed.double.fill", .secondary)
            if d <= today { createCard(d) }
        }
    }

    private func trainedCard(_ d: Date) -> some View {
        let ws = trainedDays[d] ?? []
        let all = ws.flatMap { $0.sets }
        let grouped = Dictionary(grouping: all, by: { $0.exercise })
        var order: [String] = []
        for name in ws.flatMap({ $0.displayExercises.map(\.name) }) where grouped[name] != nil && !order.contains(name) {
            order.append(name)
        }
        let volume = all.reduce(0) { $0 + $1.weight * Double($1.reps) }

        return VStack(alignment: .leading, spacing: 10) {
            Label("Entreno completado", systemImage: "checkmark.circle.fill")
                .font(.headline).foregroundStyle(accent)
            Text(ws.map(\.title).joined(separator: " + ")).font(.title3.bold())
            Text("\(all.count) series · \(Int(volume)) kg de volumen")
                .font(.subheadline).foregroundStyle(.secondary)
            Divider()
            ForEach(order, id: \.self) { name in
                HStack {
                    Text(name)
                    Spacer()
                    Text("\(grouped[name]?.count ?? 0) series").foregroundStyle(.secondary)
                }
                .font(.subheadline)
            }
            Divider()
            HStack(spacing: 10) {
                if let first = ws.first {
                    Button { path.append(first) } label: {
                        Label("Editar series", systemImage: "pencil").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
                Button(role: .destructive) { confirmDelete = true } label: {
                    Label("Eliminar", systemImage: "trash").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
        }
        .card()
    }

    private func createCard(_ d: Date) -> some View {
        let planned = Set(scheduled(d).map(\.uuid))
        return VStack(alignment: .leading, spacing: 10) {
            Text("Registrar entreno de este día").font(.headline)
            Text("Añade las series a mano para que cuente en el calendario y en el progreso.")
                .font(.footnote).foregroundStyle(.secondary)
            ForEach(routines.filter { !$0.archived }, id: \.uuid) { r in
                Button { createWorkout(on: d, routine: r) } label: {
                    HStack {
                        Text(r.name)
                        if planned.contains(r.uuid) { Text("· toca").foregroundStyle(.secondary) }
                        Spacer()
                        Image(systemName: "plus.circle.fill")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(r.activeExercises.isEmpty)
            }
        }
        .card()
    }

    private func createWorkout(on d: Date, routine: RoutineTemplate) {
        let date = cal.isDateInToday(d) ? Date.now : (cal.date(bySettingHour: 12, minute: 0, second: 0, of: d) ?? d)
        let w = Workout(date: date, routineID: routine.uuid, routineName: routine.name, plan: routine.plan)
        w.finished = true
        context.insert(w)
        path.append(w)
    }

    private func deleteDay(_ d: Date) {
        for w in trainedDays[d] ?? [] { context.delete(w) }
        try? context.save()
    }

    /// Elimina entrenos creados desde el calendario que se quedaron sin series.
    private func cleanUpEmptyWorkouts() {
        for w in workouts where w.finished && w.sets.isEmpty { context.delete(w) }
        try? context.save()
    }

    private func missedCard(_ planned: String, _ dateText: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill").font(.title2).foregroundStyle(.red)
                Text("Faltaste al gym").font(.headline)
            }
            Text("\(dateText.capitalized) te tocaba \(planned) y no registraste ninguna serie.")
                .font(.subheadline).foregroundStyle(.secondary)
            Text("No pasa nada: vuelve a la rutina en la siguiente sesión.")
                .font(.footnote).foregroundStyle(.secondary)
        }
        .card()
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.red.opacity(0.10))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.red.opacity(0.5), lineWidth: 1)
        )
    }

    private func infoCard(_ title: String, _ subtitle: String, _ icon: String, _ color: Color) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.title2).foregroundStyle(color)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .card()
    }
}

private extension Array where Element: Hashable {
    func uniqued() -> [Element] { Array(Set(self)).sorted { String(describing: $0) < String(describing: $1) } }
}

private extension Array {
    func chunked(into size: Int) -> [[Element]] {
        stride(from: 0, to: count, by: size).map { Array(self[$0..<Swift.min($0 + size, count)]) }
    }
}
