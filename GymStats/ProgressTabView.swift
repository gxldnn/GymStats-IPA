import SwiftUI
import SwiftData
import Charts

struct DayPoint: Identifiable {
    let date: Date
    let value: Double
    var id: Date { date }
}

private enum GlobalMetric: String, CaseIterable, Identifiable {
    case strength = "Fuerza"
    case volume = "Volumen"
    var id: String { rawValue }
}

private enum ExerciseMetric: String, CaseIterable, Identifiable {
    case weight = "Peso"
    case e1rm = "1RM"
    case volume = "Volumen"
    case reps = "Reps"
    var id: String { rawValue }

    var unit: String {
        switch self {
        case .weight, .e1rm, .volume: "kg"
        case .reps: "reps"
        }
    }

    var title: String {
        switch self {
        case .weight: "Peso máximo por sesión"
        case .e1rm: "1RM estimado por sesión"
        case .volume: "Volumen por sesión"
        case .reps: "Repeticiones máximas por sesión"
        }
    }
}

struct ProgressTabView: View {
    @Query(sort: \SetEntry.timestamp) private var sets: [SetEntry]
    @Environment(\.appAccent) private var accent

    @State private var globalMetric: GlobalMetric = .strength
    @State private var exerciseName = "Press inclinado"
    @State private var variantFilter = "Todas"
    @State private var metric: ExerciseMetric = .weight

    private let cal = Calendar.es

    private var allExercises: [ExerciseDef] { RoutineKind.allCases.flatMap { $0.exercises } }
    private var currentDef: ExerciseDef? { allExercises.first { $0.name == exerciseName } }

    // MARK: Cálculo de datos

    /// Índice de fuerza: 1RM estimado de cada ejercicio respecto a su primera sesión (100 = inicio).
    private var strengthPoints: [DayPoint] {
        var best: [String: [Date: Double]] = [:]
        for s in sets where s.weight > 0 {
            let key = "\(s.exercise)|\(s.variant)"
            let day = cal.startOfDay(for: s.timestamp)
            let e1rm = s.weight * (1 + Double(s.reps) / 30)
            best[key, default: [:]][day] = max(best[key]?[day] ?? 0, e1rm)
        }
        var byDay: [Date: [Double]] = [:]
        for (_, days) in best {
            guard let first = days.keys.min(), let base = days[first], base > 0 else { continue }
            for (day, value) in days { byDay[day, default: []].append(value / base * 100) }
        }
        return byDay
            .map { DayPoint(date: $0.key, value: $0.value.reduce(0, +) / Double($0.value.count)) }
            .sorted { $0.date < $1.date }
    }

    private var volumePoints: [DayPoint] {
        let grouped = Dictionary(grouping: sets, by: { cal.startOfDay(for: $0.timestamp) })
        return grouped
            .map { DayPoint(date: $0.key, value: $0.value.reduce(0) { $0 + $1.weight * Double($1.reps) }) }
            .sorted { $0.date < $1.date }
    }

    private var exercisePoints: [DayPoint] {
        let filtered = sets.filter {
            $0.exercise == exerciseName && (variantFilter == "Todas" || $0.variant == variantFilter)
        }
        let grouped = Dictionary(grouping: filtered, by: { cal.startOfDay(for: $0.timestamp) })
        return grouped
            .map { DayPoint(date: $0.key, value: value(for: $0.value)) }
            .sorted { $0.date < $1.date }
    }

    private func value(for ss: [SetEntry]) -> Double {
        switch metric {
        case .weight: ss.map(\.weight).max() ?? 0
        case .e1rm: ss.map { $0.weight * (1 + Double($0.reps) / 30) }.max() ?? 0
        case .volume: ss.reduce(0) { $0 + $1.weight * Double($1.reps) }
        case .reps: Double(ss.map(\.reps).max() ?? 0)
        }
    }

    private struct PRRow: Identifiable {
        let id: String
        let name: String
        let variant: String
        let best: String
        let oneRM: String?
        let date: String
    }

    private var prRows: [PRRow] {
        var rows: [PRRow] = []
        for def in allExercises {
            let variants = def.variants.isEmpty ? [""] : def.variants
            for v in variants {
                let ss = sets.filter { $0.exercise == def.name && $0.variant == v }
                guard let top = ss.max(by: { ($0.weight, Double($0.reps)) < ($1.weight, Double($1.reps)) }) else { continue }
                let date = esDate(top.timestamp, .dateTime.day().month(.abbreviated))
                if top.weight > 0 {
                    let best1RM = ss.map { estimated1RM($0.weight, $0.reps) }.max() ?? 0
                    rows.append(PRRow(id: "\(def.name)|\(v)", name: def.name, variant: v,
                                      best: "\(formatWeight(top.weight)) kg × \(top.reps)",
                                      oneRM: "1RM est. \(formatWeight((best1RM * 10).rounded() / 10)) kg",
                                      date: date))
                } else {
                    let maxReps = ss.map(\.reps).max() ?? 0
                    rows.append(PRRow(id: "\(def.name)|\(v)", name: def.name, variant: v,
                                      best: "\(maxReps) reps", oneRM: nil, date: date))
                }
            }
        }
        return rows
    }

    private var recordsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("🏆 Récords personales").font(.title3.bold())
            let rows = prRows
            if rows.isEmpty {
                Text("Cuando registres series aparecerán aquí tus mejores marcas.")
                    .font(.subheadline).foregroundStyle(.secondary)
            } else {
                ForEach(Array(rows.enumerated()), id: \.element.id) { i, r in
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(r.name).font(.subheadline.bold())
                            if !r.variant.isEmpty {
                                Text(r.variant).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(r.best).font(.subheadline.bold()).foregroundStyle(accent)
                            if let o = r.oneRM { Text(o).font(.caption).foregroundStyle(.secondary) }
                            Text(r.date).font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                    if i < rows.count - 1 { Divider() }
                }
            }
        }
        .card()
    }

    // MARK: Vista

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    globalSection
                    recordsSection
                    exerciseSection
                }
                .padding()
            }
            .background(Theme.background)
            .navigationTitle("Progreso")
        }
    }

    private var globalSection: some View {
        let sessions = Set(sets.map { cal.startOfDay(for: $0.timestamp) }).count
        let totalVolume = sets.reduce(0) { $0 + $1.weight * Double($1.reps) }

        return VStack(alignment: .leading, spacing: 14) {
            Text("Progreso global").font(.title3.bold())

            HStack(spacing: 10) {
                tile("\(sessions)", "Sesiones")
                tile("\(sets.count)", "Series")
                tile(String(format: "%.1f t", totalVolume / 1000), "Volumen total")
            }

            Picker("Métrica", selection: $globalMetric) {
                ForEach(GlobalMetric.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)

            if globalMetric == .strength {
                Text("Fuerza media respecto a tu primera sesión (100 = inicio)")
                    .font(.footnote).foregroundStyle(.secondary)
                chart(points: strengthPoints, unit: "índice", bars: false)
            } else {
                Text("Volumen total por sesión (kg × reps)")
                    .font(.footnote).foregroundStyle(.secondary)
                chart(points: volumePoints, unit: "kg", bars: true)
            }
        }
        .card()
    }

    private var exerciseSection: some View {
        let points = exercisePoints

        return VStack(alignment: .leading, spacing: 14) {
            Text("Por ejercicio").font(.title3.bold())

            Picker("Ejercicio", selection: $exerciseName) {
                ForEach(RoutineKind.allCases, id: \.self) { routine in
                    Section(routine.title) {
                        ForEach(routine.exercises) { Text($0.name).tag($0.name) }
                    }
                }
            }
            .pickerStyle(.menu)
            .onChange(of: exerciseName) { _, _ in variantFilter = "Todas" }

            if let def = currentDef, !def.variants.isEmpty {
                Picker("Variante", selection: $variantFilter) {
                    Text("Todas").tag("Todas")
                    ForEach(def.variants, id: \.self) { Text($0).tag($0) }
                }
                .pickerStyle(.segmented)
            }

            Picker("Métrica", selection: $metric) {
                ForEach(ExerciseMetric.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)

            Text(metric.title).font(.footnote).foregroundStyle(.secondary)

            chart(points: points, unit: metric.unit, bars: false)

            if let first = points.first, let last = points.last {
                let best = points.map(\.value).max() ?? 0
                let change = last.value - first.value
                HStack(spacing: 10) {
                    tile("\(formatWeight(last.value))", "Último (\(metric.unit))")
                    tile("\(formatWeight(best))", "Mejor (\(metric.unit))")
                    tile((change >= 0 ? "+" : "") + formatWeight(change), "Cambio")
                }
            }
        }
        .card()
    }

    private func tile(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.title3.bold()).minimumScaleFactor(0.7).lineLimit(1)
            Text(label).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    @ViewBuilder
    private func chart(points: [DayPoint], unit: String, bars: Bool) -> some View {
        if points.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "chart.xyaxis.line").font(.largeTitle).foregroundStyle(.secondary)
                Text("Aún no hay datos").font(.subheadline).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 180)
        } else {
            Chart(points) { p in
                if bars {
                    BarMark(x: .value("Fecha", p.date, unit: .day), y: .value(unit, p.value))
                        .foregroundStyle(accent)
                        .cornerRadius(4)
                } else {
                    LineMark(x: .value("Fecha", p.date, unit: .day), y: .value(unit, p.value))
                        .interpolationMethod(.monotone)
                        .foregroundStyle(accent)
                    PointMark(x: .value("Fecha", p.date, unit: .day), y: .value(unit, p.value))
                        .foregroundStyle(accent)
                }
            }
            .chartYScale(domain: .automatic(includesZero: bars))
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                    AxisGridLine()
                    AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                }
            }
            .frame(height: 220)
        }
    }
}
