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

private enum TimeRange: String, CaseIterable, Identifiable {
    case month = "1M", quarter = "3M", half = "6M", year = "1A", all = "Todo"
    var id: String { rawValue }

    /// Inicio del periodo (nil = todo el historial).
    func start(_ cal: Calendar) -> Date? {
        let today = cal.startOfDay(for: .now)
        switch self {
        case .month: return cal.date(byAdding: .month, value: -1, to: today)
        case .quarter: return cal.date(byAdding: .month, value: -3, to: today)
        case .half: return cal.date(byAdding: .month, value: -6, to: today)
        case .year: return cal.date(byAdding: .year, value: -1, to: today)
        case .all: return nil
        }
    }

    /// Periodos largos etiquetan el eje con mes y año.
    var isLong: Bool { self == .year || self == .all }
}

// MARK: - Gráfica interactiva (toca o arrastra para ver cada sesión)

private struct InteractiveChart: View {
    let points: [DayPoint]
    let unit: String
    let bars: Bool
    var showBest = false
    let domain: ClosedRange<Date>?
    let longRange: Bool
    var onShowAll: (() -> Void)? = nil

    @Environment(\.appAccent) private var accent
    @State private var selectedDate: Date?

    private var selected: DayPoint? {
        guard let d = selectedDate else { return nil }
        return points.min { abs($0.date.timeIntervalSince(d)) < abs($1.date.timeIntervalSince(d)) }
    }

    private var best: DayPoint? { points.max { $0.value < $1.value } }

    private var resolvedDomain: ClosedRange<Date> {
        if let domain { return domain }
        let first = points.first?.date ?? .now
        let last = points.last?.date ?? .now
        let lo = Calendar.es.date(byAdding: .day, value: -1, to: first) ?? first
        let hi = Calendar.es.date(byAdding: .day, value: 1, to: last) ?? last
        return lo...hi
    }

    private var axisFormat: Date.FormatStyle {
        longRange
            ? Date.FormatStyle(date: .omitted, time: .omitted).month(.abbreviated).year(.twoDigits)
            : Date.FormatStyle(date: .omitted, time: .omitted).day().month(.abbreviated)
    }

    private func dim(_ p: DayPoint) -> Double {
        guard let s = selected else { return 1 }
        return s.id == p.id ? 1 : 0.35
    }

    private func bubble(_ p: DayPoint) -> some View {
        VStack(spacing: 2) {
            Text(formatWeight(p.value) + (unit == "índice" ? "" : " \(unit)"))
                .font(.caption.bold())
            Text(esDate(p.date, .dateTime.day().month(.abbreviated)))
                .font(.caption2).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    var body: some View {
        if points.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "chart.xyaxis.line").font(.largeTitle).foregroundStyle(.secondary)
                Text(onShowAll == nil ? "Aún no hay datos" : "Sin datos en este periodo")
                    .font(.subheadline).foregroundStyle(.secondary)
                if let onShowAll {
                    Button("Ver todo el historial", action: onShowAll).font(.subheadline)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 200)
        } else {
            Chart {
                if showBest, points.count > 1, let best {
                    RuleMark(y: .value("Mejor", best.value))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        .foregroundStyle(Color.secondary.opacity(0.6))
                }
                ForEach(points) { p in
                    if bars {
                        BarMark(x: .value("Fecha", p.date, unit: .day), y: .value(unit, p.value))
                            .foregroundStyle(accent.opacity(dim(p)))
                            .cornerRadius(4)
                    } else {
                        AreaMark(x: .value("Fecha", p.date, unit: .day), y: .value(unit, p.value))
                            .interpolationMethod(.monotone)
                            .foregroundStyle(LinearGradient(colors: [accent.opacity(0.28), accent.opacity(0)],
                                                            startPoint: .top, endPoint: .bottom))
                        LineMark(x: .value("Fecha", p.date, unit: .day), y: .value(unit, p.value))
                            .interpolationMethod(.monotone)
                            .foregroundStyle(accent)
                        PointMark(x: .value("Fecha", p.date, unit: .day), y: .value(unit, p.value))
                            .symbolSize(showBest && p.id == best?.id ? 90 : 36)
                            .foregroundStyle(accent)
                    }
                }
                if let s = selected {
                    RuleMark(x: .value("Fecha", s.date, unit: .day))
                        .foregroundStyle(Color.secondary.opacity(0.5))
                        .annotation(position: .top, spacing: 4,
                                    overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                            bubble(s)
                        }
                }
            }
            .chartXSelection(value: $selectedDate)
            .chartXScale(domain: resolvedDomain)
            .chartYScale(domain: .automatic(includesZero: bars))
            .chartPlotStyle { $0.padding(.top, 34) }
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                    AxisGridLine()
                    AxisValueLabel(format: axisFormat)
                }
            }
            .frame(height: 250)
            .sensoryFeedback(.selection, trigger: selected?.id)
            .onChange(of: points.map(\.date)) { _, _ in selectedDate = nil }
        }
    }
}

// MARK: - Pantalla

struct ProgressTabView: View {
    @Query(sort: \SetEntry.timestamp) private var sets: [SetEntry]
    @Query(sort: \RoutineTemplate.position) private var routines: [RoutineTemplate]
    @Environment(\.appAccent) private var accent

    // Se recuerdan entre sesiones
    @AppStorage("progressRange") private var range: TimeRange = .all
    @AppStorage("progressGlobalMetric") private var globalMetric: GlobalMetric = .strength
    @AppStorage("progressExercise") private var exerciseName = "Press inclinado"
    @AppStorage("progressMetric") private var metric: ExerciseMetric = .weight

    @State private var variantFilter = "Todas"
    @State private var recordsExpanded = false

    private let cal = Calendar.es

    /// Etiqueta para las series registradas antes de que el ejercicio tuviera variantes.
    private static let noVariant = "Sin variante"

    /// Ejercicios de tus rutinas, más los quitados que tienen historial.
    private var allExercises: [ExerciseDef] { RoutineLibrary.catalog(routines, sets: sets) }
    private var currentDef: ExerciseDef? { allExercises.first { $0.name == exerciseName } }

    /// Opciones del selector de variante de un ejercicio.
    private func variantOptions(_ def: ExerciseDef) -> [String] {
        guard !def.variants.isEmpty else { return [] }
        let loose = sets.contains { $0.exercise == def.name && $0.variant.isEmpty }
        return def.variants + (loose ? [Self.noVariant] : [])
    }

    /// Si el ejercicio o la variante elegidos ya no existen (se renombraron o quitaron), elige uno válido.
    private func fixSelection() {
        let all = allExercises
        if !all.contains(where: { $0.name == exerciseName }), let first = all.first { exerciseName = first.name }
        let options = all.first { $0.name == exerciseName }.map(variantOptions) ?? []
        if variantFilter != "Todas" && !options.contains(variantFilter) { variantFilter = "Todas" }
    }

    // MARK: Periodo

    private var rangeStart: Date? { range.start(cal) }

    private var setsInRange: [SetEntry] {
        guard let s = rangeStart else { return sets }
        return sets.filter { $0.timestamp >= s }
    }

    private var xDomain: ClosedRange<Date>? {
        guard let s = rangeStart else { return nil }
        let end = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: .now)) ?? .now
        return s...end
    }

    private func inRange(_ pts: [DayPoint]) -> [DayPoint] {
        guard let s = rangeStart else { return pts }
        return pts.filter { $0.date >= s }
    }

    private func select(_ name: String, variant: String = "Todas") {
        withAnimation(.snappy) {
            exerciseName = name
            variantFilter = variant
        }
    }

    // MARK: Cálculo de datos

    /// Índice de fuerza: 1RM estimado de cada ejercicio respecto a su primera sesión (100 = inicio).
    /// La base se calcula con todo el historial; el periodo solo recorta lo que se muestra.
    private var strengthPoints: [DayPoint] {
        var best: [String: [Date: Double]] = [:]
        let withVariants = Set(allExercises.filter { !$0.variants.isEmpty }.map(\.name))
        for s in sets where s.weight > 0 {
            let key = withVariants.contains(s.exercise) ? "\(s.exercise)|\(s.variant)" : s.exercise
            let day = cal.startOfDay(for: s.timestamp)
            let e1rm = s.weight * (1 + Double(s.reps) / 30)
            best[key, default: [:]][day] = max(best[key]?[day] ?? 0, e1rm)
        }
        var byDay: [Date: [Double]] = [:]
        for (_, days) in best {
            guard let first = days.keys.min(), let base = days[first], base > 0 else { continue }
            for (day, value) in days { byDay[day, default: []].append(value / base * 100) }
        }
        let all = byDay
            .map { DayPoint(date: $0.key, value: $0.value.reduce(0, +) / Double($0.value.count)) }
            .sorted { $0.date < $1.date }
        return inRange(all)
    }

    private var volumePoints: [DayPoint] {
        let grouped = Dictionary(grouping: setsInRange, by: { cal.startOfDay(for: $0.timestamp) })
        return grouped
            .map { DayPoint(date: $0.key, value: $0.value.reduce(0) { $0 + $1.weight * Double($1.reps) }) }
            .sorted { $0.date < $1.date }
    }

    private var exercisePoints: [DayPoint] {
        let filtered = setsInRange.filter {
            $0.exercise == exerciseName
                && (variantFilter == "Todas" || $0.variant == (variantFilter == Self.noVariant ? "" : variantFilter))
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
            let variants = def.variants.isEmpty ? [""] : variantOptions(def)
            for v in variants {
                let ss = sets.filter { $0.exercise == def.name && (def.variants.isEmpty || $0.variant == (v == Self.noVariant ? "" : v)) }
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

    // MARK: Vista

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 16) {
                        globalSection
                        exerciseSection.id("exercise")
                        recordsSection { row in
                            select(row.name, variant: row.variant.isEmpty ? "Todas" : row.variant)
                            withAnimation(.snappy) { proxy.scrollTo("exercise", anchor: .top) }
                        }
                    }
                    .padding()
                }
                .background(Theme.background)
                .safeAreaInset(edge: .top, spacing: 0) { rangeBar }
                .navigationTitle("Progreso")
                .onAppear(perform: fixSelection)
            }
        }
    }

    /// Selector de periodo fijo arriba: siempre a mano al hacer scroll.
    private var rangeBar: some View {
        Picker("Periodo", selection: $range) {
            ForEach(TimeRange.allCases) { Text($0.rawValue).tag($0) }
        }
        .pickerStyle(.segmented)
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.bar)
    }

    private var globalSection: some View {
        let inRangeSets = setsInRange
        let sessions = Set(inRangeSets.map { cal.startOfDay(for: $0.timestamp) }).count
        let totalVolume = inRangeSets.reduce(0) { $0 + $1.weight * Double($1.reps) }
        let showAll: (() -> Void)? = range == .all ? nil : { range = .all }

        return VStack(alignment: .leading, spacing: 14) {
            Text("Progreso global").font(.title3.bold())

            HStack(spacing: 10) {
                tile("\(sessions)", "Sesiones")
                tile("\(inRangeSets.count)", "Series")
                tile(String(format: "%.1f t", totalVolume / 1000), "Volumen total")
            }

            Picker("Métrica", selection: $globalMetric) {
                ForEach(GlobalMetric.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)

            if globalMetric == .strength {
                Text("Fuerza media respecto a tu primera sesión (100 = inicio)")
                    .font(.footnote).foregroundStyle(.secondary)
                InteractiveChart(points: strengthPoints, unit: "índice", bars: false,
                                 domain: xDomain, longRange: range.isLong, onShowAll: showAll)
            } else {
                Text("Volumen total por sesión (kg × reps)")
                    .font(.footnote).foregroundStyle(.secondary)
                InteractiveChart(points: volumePoints, unit: "kg", bars: true,
                                 domain: xDomain, longRange: range.isLong, onShowAll: showAll)
            }

            Text("Toca o mantén y arrastra sobre la gráfica para ver cada sesión.")
                .font(.caption2).foregroundStyle(.secondary)
        }
        .card()
    }

    private var exerciseSection: some View {
        let points = exercisePoints
        let showAll: (() -> Void)? = range == .all ? nil : { range = .all }

        return VStack(alignment: .leading, spacing: 14) {
            Text("Por ejercicio").font(.title3.bold())

            exerciseChips

            if let def = currentDef, !def.variants.isEmpty {
                Picker("Variante", selection: $variantFilter) {
                    Text("Todas").tag("Todas")
                    ForEach(variantOptions(def), id: \.self) { Text($0).tag($0) }
                }
                .pickerStyle(.segmented)
            }

            Picker("Métrica", selection: $metric) {
                ForEach(ExerciseMetric.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)

            Text(metric.title).font(.footnote).foregroundStyle(.secondary)

            InteractiveChart(points: points, unit: metric.unit, bars: false, showBest: true,
                             domain: xDomain, longRange: range.isLong, onShowAll: showAll)

            if let first = points.first, let last = points.last {
                let best = points.map(\.value).max() ?? 0
                let change = last.value - first.value
                let multiple = points.count > 1
                let pct = (multiple && first.value > 0)
                    ? " · " + (change >= 0 ? "+" : "") + "\(Int((change / first.value * 100).rounded()))%"
                    : ""
                HStack(spacing: 10) {
                    tile("\(formatWeight(last.value))", "Último (\(metric.unit))")
                    tile("\(formatWeight(best))", "Mejor (\(metric.unit))")
                    tile(multiple ? (change >= 0 ? "+" : "") + formatWeight(change) : "—", "Cambio" + pct)
                }
            }
        }
        .card()
    }

    /// Ejercicios como chips deslizables: un toque en lugar de abrir un menú.
    private var exerciseChips: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(allExercises) { ex in
                        let on = ex.name == exerciseName
                        Button { select(ex.name) } label: {
                            Text(ex.name)
                                .font(.subheadline.weight(.medium))
                                .padding(.horizontal, 12).padding(.vertical, 7)
                                .background(on ? accent : Color.white.opacity(0.08), in: Capsule())
                                .foregroundStyle(on ? Color.white : Color.primary)
                        }
                        .buttonStyle(.plain)
                        .id(ex.name)
                    }
                }
            }
            .onAppear { proxy.scrollTo(exerciseName, anchor: .center) }
            .onChange(of: exerciseName) { _, n in
                withAnimation { proxy.scrollTo(n, anchor: .center) }
            }
        }
    }

    private func recordsSection(onSelect: @escaping (PRRow) -> Void) -> some View {
        let rows = prRows

        return VStack(alignment: .leading, spacing: 12) {
            DisclosureGroup(isExpanded: $recordsExpanded) {
                VStack(alignment: .leading, spacing: 12) {
                    if rows.isEmpty {
                        Text("Cuando registres series aparecerán aquí tus mejores marcas.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    } else {
                        Text("Toca un récord para ver su gráfica.")
                            .font(.footnote).foregroundStyle(.secondary)
                        ForEach(Array(rows.enumerated()), id: \.element.id) { i, r in
                            Button { onSelect(r) } label: {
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
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            if i < rows.count - 1 { Divider() }
                        }
                    }
                }
                .padding(.top, 8)
            } label: {
                Text("🏆 Récords personales (\(rows.count))").font(.title3.bold())
            }
        }
        .card()
    }

    private func tile(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.title3.bold()).minimumScaleFactor(0.7).lineLimit(1)
            Text(label).font(.caption2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
