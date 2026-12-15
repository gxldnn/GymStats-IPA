import Foundation
import SwiftData

@Model
final class Workout {
    var date: Date
    /// Rutina de versiones anteriores ("push" / "pull"). Se mantiene para no perder datos al actualizar.
    var routineRaw: String
    var finished: Bool
    @Relationship(deleteRule: .cascade, inverse: \SetEntry.workout)
    var sets: [SetEntry] = []

    /// Identificador para las copias de seguridad. Vacío por defecto a propósito: si el valor por
    /// defecto fuera UUID(), al actualizar todos los registros antiguos recibirían el mismo.
    /// Los antiguos se rellenan uno a uno en RoutineLibrary.prepare.
    var uuid: String = ""
    var routineID: String = ""
    /// Nombre de la rutina y lista de ejercicios tal como eran al empezar el entreno.
    var routineName: String = ""
    var planRaw: String = ""

    init(date: Date = .now, routineID: String, routineName: String, plan: [ExerciseDef]) {
        self.date = date
        self.routineRaw = routineID
        self.finished = false
        self.uuid = UUID().uuidString
        self.routineID = routineID
        self.routineName = routineName
        self.planRaw = ExerciseDef.encode(plan)
    }

    var title: String {
        routineName.isEmpty ? (RoutineKind(rawValue: routineRaw)?.title ?? "Entreno") : routineName
    }

    var plan: [ExerciseDef] {
        get { ExerciseDef.decode(planRaw) ?? RoutineKind(rawValue: routineRaw)?.exercises ?? [] }
        set { planRaw = ExerciseDef.encode(newValue) }
    }

    /// Los ejercicios del plan más cualquiera que tenga series aunque ya no esté en él.
    var displayExercises: [ExerciseDef] {
        var out = plan
        let names = Set(out.map(\.name))
        let extra = Dictionary(grouping: sets.filter { !names.contains($0.exercise) }, by: { $0.exercise })
        for name in extra.keys.sorted() {
            let variants = Set((extra[name] ?? []).map(\.variant)).filter { !$0.isEmpty }.sorted()
            out.append(ExerciseDef(name: name, variants: variants))
        }
        return out
    }
}

@Model
final class SetEntry {
    var exercise: String
    var variant: String
    var weight: Double
    var reps: Int
    var timestamp: Date
    var workout: Workout?
    var uuid: String = ""

    init(exercise: String, variant: String, weight: Double, reps: Int) {
        self.exercise = exercise
        self.variant = variant
        self.weight = weight
        self.reps = reps
        self.timestamp = .now
        self.uuid = UUID().uuidString
    }
}

// MARK: - Rutinas editables

@Model
final class RoutineTemplate {
    var uuid: String = ""
    var name: String = ""
    var position: Int = 0
    var archived: Bool = false
    /// Días programados con su historial de cambios (ver WeekSchedule).
    var scheduleRaw: String = ""
    /// Última edición: al combinar copias gana la versión más reciente.
    var updatedAt: Date = Date.distantPast
    @Relationship(deleteRule: .cascade, inverse: \ExerciseTemplate.routine)
    var exercises: [ExerciseTemplate] = []

    init(name: String, position: Int) {
        self.uuid = UUID().uuidString
        self.name = name
        self.position = position
        self.updatedAt = .now
    }

    var activeExercises: [ExerciseTemplate] {
        exercises.filter { !$0.archived }.sorted { $0.position < $1.position }
    }

    /// Lista de ejercicios que se copia en cada entreno al empezarlo.
    var plan: [ExerciseDef] { activeExercises.map(\.def) }

    var currentDays: Set<Int> { WeekSchedule(raw: scheduleRaw).current }
}

@Model
final class ExerciseTemplate {
    var uuid: String = ""
    var name: String = ""
    /// Variantes separadas por saltos de línea.
    var variantsRaw: String = ""
    var defaultVariant: String = ""
    /// Variantes en modo lastre, separadas por saltos de línea.
    var weightedVariantsRaw: String = ""
    /// Si no hay variantes, marca el ejercicio entero como lastre.
    var weightedWhole: Bool = false
    /// Series objetivo para mostrar un contador (p. ej. "2/4"). 0 = sin objetivo.
    var targetSets: Int = 0
    var position: Int = 0
    var archived: Bool = false
    var routine: RoutineTemplate?

    init(def: ExerciseDef, position: Int) {
        self.uuid = UUID().uuidString
        self.name = def.name
        self.variantsRaw = def.variants.joined(separator: "\n")
        self.defaultVariant = def.defaultVariant ?? ""
        self.weightedVariantsRaw = def.weightedVariants.subtracting([""]).joined(separator: "\n")
        self.weightedWhole = def.weightedVariants.contains("")
        self.targetSets = def.targetSets
        self.position = position
    }

    var variants: [String] {
        get { variantsRaw.split(separator: "\n").map(String.init) }
        set { variantsRaw = newValue.joined(separator: "\n") }
    }

    var weightedVariants: Set<String> {
        get { Set(weightedVariantsRaw.split(separator: "\n").map(String.init)).union(weightedWhole ? [""] : []) }
        set {
            weightedWhole = newValue.contains("")
            weightedVariantsRaw = newValue.subtracting([""]).joined(separator: "\n")
        }
    }

    var def: ExerciseDef {
        let list = variants
        return ExerciseDef(name: name, variants: list,
                           defaultVariant: list.contains(defaultVariant) ? defaultVariant : nil,
                           weightedVariants: weightedVariants, targetSets: targetSets)
    }
}

/// Récord marcado a mano por el usuario (uno por ejercicio y variante).
/// Sin restricción `unique` para que el modelo siga siendo compatible con iCloud más adelante;
/// la unicidad se garantiza en el código al guardar.
@Model
final class ManualRecord {
    var exercise: String = ""
    var variant: String = ""
    var weight: Double = 0
    var reps: Int = 0
    var date: Date = Date.now

    init(exercise: String, variant: String, weight: Double, reps: Int, date: Date = .now) {
        self.exercise = exercise
        self.variant = variant
        self.weight = weight
        self.reps = reps
        self.date = date
    }
}

// MARK: - Migración única desde UserDefaults

private struct LegacyManualPR: Codable {
    let weight: Double
    let reps: Int
    let date: Date
}

/// Pasa los récords manuales antiguos (JSON en UserDefaults, claves "ejercicio|variante")
/// a SwiftData. Si un ejercicio ya no tiene variantes (Remo en T, Elevación lateral),
/// las variantes antiguas se unifican y se conserva el récord más reciente.
/// Solo borra los datos antiguos si el guardado ha salido bien.
func migrateManualRecords(_ context: ModelContext) {
    let defaults = UserDefaults.standard
    guard let data = defaults.data(forKey: "manualPRData"), !data.isEmpty else { return }
    guard let legacy = try? JSONDecoder().decode([String: LegacyManualPR].self, from: data) else {
        defaults.removeObject(forKey: "manualPRData")
        return
    }

    let allDefs = RoutineKind.allCases.flatMap { $0.exercises }
    var merged: [String: (exercise: String, variant: String, pr: LegacyManualPR)] = [:]
    for (key, pr) in legacy {
        let parts = key.components(separatedBy: "|")
        let name = parts.first ?? ""
        var variant = parts.count > 1 ? parts[1] : ""
        if let def = allDefs.first(where: { $0.name == name }), def.variants.isEmpty { variant = "" }
        let newKey = "\(name)|\(variant)"
        if let current = merged[newKey], current.pr.date >= pr.date { continue }
        merged[newKey] = (name, variant, pr)
    }

    let existing = (try? context.fetch(FetchDescriptor<ManualRecord>())) ?? []
    for (_, item) in merged {
        if let current = existing.first(where: { $0.exercise == item.exercise && $0.variant == item.variant }) {
            // Ya migrado antes: gana el marcado más reciente.
            if item.pr.date > current.date {
                current.weight = item.pr.weight
                current.reps = item.pr.reps
                current.date = item.pr.date
            }
            continue
        }
        context.insert(ManualRecord(exercise: item.exercise, variant: item.variant,
                                    weight: item.pr.weight, reps: item.pr.reps, date: item.pr.date))
    }
    do {
        try context.save()
        defaults.removeObject(forKey: "manualPRData")
    } catch {
        // Se conserva el JSON antiguo y se reintenta en el próximo arranque.
    }
}
