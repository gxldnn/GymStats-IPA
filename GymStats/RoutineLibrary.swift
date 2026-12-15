import Foundation
import SwiftData

// MARK: - Días de la semana con historial

/// Días programados de una rutina, recordando desde cuándo vale cada cambio.
/// Así, mover una rutina de lunes a miércoles no convierte en "faltas" los miércoles pasados.
/// Formato guardado: "0:2,5|20261215:3" (desde siempre lunes y jueves; desde el 15-12-2026, martes).
/// Los días usan la numeración de Calendar: 1 = domingo … 7 = sábado.
struct WeekSchedule: Equatable {
    struct Entry: Equatable {
        var from: Int
        var days: Set<Int>
    }

    private(set) var entries: [Entry]

    init(raw: String) {
        entries = raw.split(separator: "|").compactMap { part in
            let halves = part.split(separator: ":", omittingEmptySubsequences: false)
            guard halves.count == 2, let from = Int(halves[0]) else { return nil }
            let days = halves[1].split(separator: ",").compactMap { Int($0) }.filter { (1...7).contains($0) }
            return Entry(from: from, days: Set(days))
        }
        .sorted { $0.from < $1.from }
    }

    var raw: String {
        entries
            .map { "\($0.from):" + $0.days.sorted().map(String.init).joined(separator: ",") }
            .joined(separator: "|")
    }

    /// Días vigentes ahora (los del último cambio).
    var current: Set<Int> { entries.last?.days ?? [] }

    /// Días que estaban vigentes en una fecha.
    func days(on key: Int) -> Set<Int> { entries.last { $0.from <= key }?.days ?? [] }

    /// Cambia los días a partir de una fecha; lo anterior se conserva.
    mutating func set(_ days: Set<Int>, from key: Int) {
        entries.removeAll { $0.from >= key }
        if current != days { entries.append(Entry(from: key, days: days)) }
    }

    /// Fecha como entero AAAAMMDD.
    static func key(_ date: Date) -> Int {
        let c = Calendar.es.dateComponents([.year, .month, .day], from: date)
        return (c.year ?? 0) * 10_000 + (c.month ?? 0) * 100 + (c.day ?? 0)
    }

    // El calendario consulta esto muchas veces por pantalla: se evita releer el texto cada vez.
    @MainActor private static var cache: [String: WeekSchedule] = [:]

    @MainActor static func cached(_ raw: String) -> WeekSchedule {
        if let hit = cache[raw] { return hit }
        let parsed = WeekSchedule(raw: raw)
        cache[raw] = parsed
        return parsed
    }
}

enum WeekdayText {
    /// Orden de la semana en pantalla, con la numeración de Calendar.
    static let order = [2, 3, 4, 5, 6, 7, 1]
    static let initials = [2: "L", 3: "M", 4: "X", 5: "J", 6: "V", 7: "S", 1: "D"]
    static let names = [2: "lunes", 3: "martes", 4: "miércoles", 5: "jueves", 6: "viernes", 7: "sábado", 1: "domingo"]

    /// "Lunes y jueves", "Lunes, martes y viernes" o "Sin días fijos".
    static func describe(_ days: Set<Int>) -> String {
        let list = order.filter { days.contains($0) }.compactMap { names[$0] }
        guard let last = list.last else { return "Sin días fijos" }
        let text = list.count == 1 ? last : list.dropLast().joined(separator: ", ") + " y " + last
        return text.prefix(1).uppercased() + text.dropFirst()
    }
}

// MARK: - Consultas y cambios sobre rutinas

@MainActor
enum RoutineLibrary {

    // MARK: Nombres

    /// Limpia espacios sobrantes y caracteres reservados ("|" separa ejercicio y variante en la app).
    static func clean(_ name: String) -> String {
        name.replacingOccurrences(of: "|", with: " ")
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    /// Dos nombres son "el mismo" aunque cambien mayúsculas, tildes o espacios.
    static func same(_ a: String, _ b: String) -> Bool { folded(a) == folded(b) }

    static func folded(_ name: String) -> String {
        clean(name).folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "es_ES"))
    }

    // MARK: Consultas

    /// Rutinas que tocaban en una fecha. Incluye las archivadas: antes de archivarse sí contaban.
    static func scheduled(_ routines: [RoutineTemplate], on date: Date) -> [RoutineTemplate] {
        let key = WeekSchedule.key(date)
        let weekday = Calendar.es.component(.weekday, from: date)
        return routines.filter { WeekSchedule.cached($0.scheduleRaw).days(on: key).contains(weekday) }
    }

    /// Todos los ejercicios sin repetir: primero los de rutinas activas, luego los archivados
    /// y por último los que solo existen en el historial.
    /// - includeUnused: añade también los archivados que nunca se han registrado.
    static func catalog(_ routines: [RoutineTemplate], sets: [SetEntry], includeUnused: Bool = false) -> [ExerciseDef] {
        var historyVariants: [String: Set<String>] = [:]
        for s in sets {
            historyVariants[s.exercise, default: []].insert(s.variant)
        }

        var out: [ExerciseDef] = []
        var index: [String: Int] = [:]
        func add(_ def: ExerciseDef) {
            if let i = index[def.name] {
                for v in def.variants where !out[i].variants.contains(v) { out[i].variants.append(v) }
                if out[i].defaultVariant == nil { out[i].defaultVariant = def.defaultVariant }
                out[i].weightedVariants.formUnion(def.weightedVariants)
            } else {
                index[def.name] = out.count
                out.append(def)
            }
        }

        let ordered = routines.sorted { $0.position < $1.position }
        for r in ordered where !r.archived { r.activeExercises.forEach { add($0.def) } }
        for r in ordered {
            for e in r.exercises.sorted(by: { $0.position < $1.position }) where r.archived || e.archived {
                if index[e.name] != nil { continue }
                if includeUnused || historyVariants[e.name] != nil { add(e.def) }
            }
        }
        for name in historyVariants.keys.sorted() where index[name] == nil {
            add(ExerciseDef(name: name, variants: (historyVariants[name] ?? []).filter { !$0.isEmpty }.sorted()))
        }

        // Variantes que se quitaron de la rutina pero tienen series: siguen siendo consultables.
        // Si el ejercicio ya no usa variantes, se trata como uno solo (como hasta ahora).
        for i in out.indices where !out[i].variants.isEmpty {
            let extra = (historyVariants[out[i].name] ?? []).filter { !$0.isEmpty && !out[i].variants.contains($0) }
            out[i].variants.append(contentsOf: extra.sorted())
        }
        return out
    }

    static func setCount(_ exercise: String, _ context: ModelContext) -> Int {
        let d = FetchDescriptor<SetEntry>(predicate: #Predicate<SetEntry> { $0.exercise == exercise })
        return (try? context.fetchCount(d)) ?? 0
    }

    // MARK: Cambios

    static func createRoutine(named name: String, existing: [RoutineTemplate], _ context: ModelContext) -> RoutineTemplate {
        let r = RoutineTemplate(name: clean(name), position: (existing.map(\.position).max() ?? -1) + 1)
        context.insert(r)
        try? context.save()
        return r
    }

    static func setDays(_ days: Set<Int>, for routine: RoutineTemplate) {
        var schedule = WeekSchedule(raw: routine.scheduleRaw)
        schedule.set(days, from: WeekSchedule.key(.now))
        routine.scheduleRaw = schedule.raw
        routine.updatedAt = .now
    }

    /// Quita una rutina: si tiene entrenos se archiva (recuperable); si no se ha usado nunca, se borra.
    static func remove(_ routine: RoutineTemplate, _ context: ModelContext) {
        let id = routine.uuid
        let d = FetchDescriptor<Workout>(predicate: #Predicate<Workout> { $0.routineID == id })
        // Si la consulta fallara, se archiva: es lo que no pierde nada.
        if ((try? context.fetchCount(d)) ?? 1) == 0 {
            context.delete(routine)
        } else {
            setDays([], for: routine)
            routine.archived = true
        }
        try? context.save()
    }

    static func restore(_ routine: RoutineTemplate, existing: [RoutineTemplate], _ context: ModelContext) {
        routine.archived = false
        routine.position = (existing.filter { !$0.archived && $0.uuid != routine.uuid }.map(\.position).max() ?? -1) + 1
        routine.updatedAt = .now
        try? context.save()
    }

    /// Añade un ejercicio a la rutina. Si estaba archivado en ella, lo recupera.
    static func add(_ def: ExerciseDef, to routine: RoutineTemplate, _ context: ModelContext) {
        let next = (routine.activeExercises.map(\.position).max() ?? -1) + 1
        if let old = routine.exercises.first(where: { same($0.name, def.name) }) {
            if old.archived {
                old.archived = false
                old.position = next
            }
        } else {
            let e = ExerciseTemplate(def: def, position: next)
            context.insert(e)
            e.routine = routine
        }
        routine.updatedAt = .now
        try? context.save()
    }

    /// Quita un ejercicio: con series se archiva (su progreso sigue en Progreso); sin series se borra.
    static func remove(_ exercise: ExerciseTemplate, from routine: RoutineTemplate, _ context: ModelContext) {
        if setCount(exercise.name, context) == 0 {
            routine.exercises.removeAll { $0.uuid == exercise.uuid }
            context.delete(exercise)
        } else {
            exercise.archived = true
        }
        routine.updatedAt = .now
        try? context.save()
    }

    /// Activa o desactiva el modo lastre para una variante (o para el ejercicio entero, con "").
    static func setWeighted(_ on: Bool, variant: String, of exercise: ExerciseTemplate, _ context: ModelContext) {
        var w = exercise.weightedVariants
        if on { w.insert(variant) } else { w.remove(variant) }
        exercise.weightedVariants = w
        exercise.routine?.updatedAt = .now
        try? context.save()
    }

    /// Cambia las series objetivo de un ejercicio (0 = sin objetivo, no se muestra contador).
    static func setTargetSets(_ n: Int, of exercise: ExerciseTemplate, _ context: ModelContext) {
        exercise.targetSets = max(0, n)
        exercise.routine?.updatedAt = .now
        try? context.save()
    }

    static func reorder(_ items: [ExerciseTemplate], in routine: RoutineTemplate, _ context: ModelContext) {
        for (i, e) in items.enumerated() { e.position = i }
        routine.updatedAt = .now
        try? context.save()
    }

    /// Cambia el nombre de un ejercicio en todas partes a la vez: series, récords, rutinas
    /// y entrenos guardados. Si el nombre nuevo ya existe, ambos historiales se unen.
    static func renameExercise(_ old: String, to newName: String, _ context: ModelContext) throws {
        let new = clean(newName)
        guard !new.isEmpty, new != old else { return }
        do {
            for s in try context.fetch(FetchDescriptor<SetEntry>()) where s.exercise == old { s.exercise = new }

            for r in try context.fetch(FetchDescriptor<RoutineTemplate>()) {
                guard let mine = r.exercises.first(where: { $0.name == old }) else { continue }
                if let other = r.exercises.first(where: { $0.name == new }) {
                    // La rutina ya tenía los dos: queda uno solo, visible si cualquiera lo estaba y con
                    // las variantes de ambos. Se conserva el renombrado, que es el que está en pantalla.
                    if mine.archived && !other.archived {
                        mine.archived = false
                        mine.position = other.position
                    }
                    mine.variants += other.variants.filter { !mine.variants.contains($0) }
                    r.exercises.removeAll { $0.uuid == other.uuid }
                    context.delete(other)
                }
                mine.name = new
                r.updatedAt = .now
            }

            try relabelRecords(context) { $0 == old ? new : $0 } variant: { _, v in v }
            try relabelPlans(context) { def in
                guard def.name == old else { return def }
                var d = def
                d.name = new
                return d
            }
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        if UserDefaults.standard.string(forKey: "progressExercise") == old {
            UserDefaults.standard.set(new, forKey: "progressExercise")
        }
    }

    /// Cambia el nombre de una variante en series, récords, rutinas y entrenos guardados.
    static func renameVariant(of exercise: String, _ old: String, to newName: String, _ context: ModelContext) throws {
        let new = clean(newName)
        guard !new.isEmpty, new != old else { return }

        func relabel(_ def: ExerciseDef) -> ExerciseDef {
            guard def.name == exercise, def.variants.contains(old) else { return def }
            var d = def
            d.variants = []
            for v in def.variants.map({ $0 == old ? new : $0 }) where !d.variants.contains(v) { d.variants.append(v) }
            if d.defaultVariant == old { d.defaultVariant = new }
            if d.weightedVariants.contains(old) { d.weightedVariants.remove(old); d.weightedVariants.insert(new) }
            return d
        }

        do {
            for s in try context.fetch(FetchDescriptor<SetEntry>()) where s.exercise == exercise && s.variant == old {
                s.variant = new
            }
            for e in try context.fetch(FetchDescriptor<ExerciseTemplate>()) where e.name == exercise {
                let d = relabel(e.def)
                guard d != e.def else { continue }
                e.variants = d.variants
                e.defaultVariant = d.defaultVariant ?? ""
                e.weightedVariants = d.weightedVariants
                e.routine?.updatedAt = .now
            }
            try relabelRecords(context) { $0 } variant: { ex, v in ex == exercise && v == old ? new : v }
            try relabelPlans(context, relabel)
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Si al renombrar coinciden dos récords, se conserva el más reciente.
    private static func relabelRecords(_ context: ModelContext,
                                       exercise: (String) -> String,
                                       variant: (String, String) -> String) throws {
        var kept: [String: ManualRecord] = [:]
        for r in try context.fetch(FetchDescriptor<ManualRecord>()).sorted(by: { $0.date > $1.date }) {
            let v = variant(r.exercise, r.variant)
            let e = exercise(r.exercise)
            let key = "\(e)|\(v)"
            if kept[key] != nil {
                context.delete(r)
                continue
            }
            kept[key] = r
            if r.exercise != e { r.exercise = e }
            if r.variant != v { r.variant = v }
        }
    }

    private static func relabelPlans(_ context: ModelContext, _ change: (ExerciseDef) -> ExerciseDef) throws {
        for w in try context.fetch(FetchDescriptor<Workout>()) {
            let before = w.plan
            var after: [ExerciseDef] = []
            for d in before.map(change) where !after.contains(where: { $0.name == d.name }) { after.append(d) }
            if after != before { w.plan = after }
        }
    }

    // MARK: Puesta a punto al abrir la app

    /// Completa los datos de versiones anteriores y crea las rutinas iniciales la primera vez.
    /// Es seguro ejecutarla en cada arranque: solo toca lo que falta.
    static func prepare(_ context: ModelContext) {
        do {
            try fillIdentifiers(context)

            let seededKey = "routinesSeeded"
            let count = try context.fetchCount(FetchDescriptor<RoutineTemplate>())
            let mustSeed = count == 0 && !UserDefaults.standard.bool(forKey: seededKey)
            if mustSeed { seed(context) }

            try context.save()
            UserDefaults.standard.set(true, forKey: seededKey)
        } catch {
            context.rollback()   // se reintenta en el próximo arranque
        }
    }

    /// Los identificadores antiguos salen de la fecha de cada registro, no del azar: si la misma
    /// base de datos se actualiza dos veces (p. ej. tras restaurar el iPhone), coinciden.
    private static func fillIdentifiers(_ context: ModelContext) throws {
        let oldWorkouts = try context.fetch(FetchDescriptor<Workout>(predicate: #Predicate<Workout> { $0.uuid == "" }))
        if !oldWorkouts.isEmpty {
            var used = Set(try context.fetch(FetchDescriptor<Workout>()).map(\.uuid))
            for w in oldWorkouts.sorted(by: { $0.date < $1.date }) {
                w.uuid = unique("w-\(w.routineRaw)-\(milliseconds(w.date))", &used)
                if w.planRaw.isEmpty {
                    let kind = RoutineKind(rawValue: w.routineRaw) ?? .push
                    w.routineID = kind.rawValue
                    w.routineName = kind.title
                    w.plan = kind.exercises
                }
            }
        }

        let oldSets = try context.fetch(FetchDescriptor<SetEntry>(predicate: #Predicate<SetEntry> { $0.uuid == "" }))
        if !oldSets.isEmpty {
            var used = Set(try context.fetch(FetchDescriptor<SetEntry>()).map(\.uuid))
            for s in oldSets.sorted(by: { ($0.timestamp, $0.exercise) < ($1.timestamp, $1.exercise) }) {
                s.uuid = unique("s-\(s.exercise)-\(milliseconds(s.timestamp))", &used)
            }
        }
    }

    private static func milliseconds(_ d: Date) -> Int64 { Int64((d.timeIntervalSince1970 * 1000).rounded()) }

    private static func unique(_ base: String, _ used: inout Set<String>) -> String {
        var candidate = base
        var n = 2
        while used.contains(candidate) {
            candidate = "\(base)-\(n)"
            n += 1
        }
        used.insert(candidate)
        return candidate
    }

    /// Crea las rutinas con las que arranca una instalación nueva (ver DefaultRoutines). Llevan
    /// identificador fijo y fecha de cambio antigua para que, al combinar una copia en una app
    /// recién instalada, gane tu versión editada y no se dupliquen.
    private static func seed(_ context: ModelContext) {
        for (i, s) in DefaultRoutines.all.enumerated() {
            let id = "seed-\(i)"
            let r = RoutineTemplate(name: s.name, position: i)
            r.uuid = id
            r.scheduleRaw = "0:\(s.weekday)"
            r.updatedAt = Date(timeIntervalSince1970: 0)
            context.insert(r)
            for (j, def) in s.exercises.enumerated() {
                let e = ExerciseTemplate(def: def, position: j)
                e.uuid = "\(id)-\(def.name)"
                context.insert(e)
                e.routine = r
            }
        }
    }
}
