import Foundation
import SwiftData
import SwiftUI
import UIKit

// MARK: - Carpeta de copias (Archivos / iCloud Drive)

/// Acceso a la carpeta que elige el usuario. iOS concede el permiso a través del selector del sistema,
/// así que funciona también con una cuenta gratuita de desarrollador, sin CloudKit.
enum BackupFolder {
    private nonisolated static let bookmarkKey = "backupFolderBookmark"
    nonisolated static let keep = 10

    nonisolated static var isConfigured: Bool { UserDefaults.standard.data(forKey: bookmarkKey) != nil }

    nonisolated static func save(_ url: URL) throws {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let data = try url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
        UserDefaults.standard.set(data, forKey: bookmarkKey)
    }

    nonisolated static func forget() { UserDefaults.standard.removeObject(forKey: bookmarkKey) }

    nonisolated static func resolve() throws -> URL {
        guard let data = UserDefaults.standard.data(forKey: bookmarkKey) else { throw BackupError.noFolder }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &stale) else {
            throw BackupError.noFolder
        }
        if stale { try? save(url) }
        return url
    }

    private nonisolated static func access<T>(_ body: (URL) throws -> T) throws -> T {
        let url = try resolve()
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        return try body(url)
    }

    /// Guarda la copia y borra las que sobran.
    nonisolated static func write(_ data: Data, name: String) throws {
        try access { folder in
            let target = folder.appendingPathComponent(name)
            var coordination: NSError?
            var failure: Error?
            NSFileCoordinator().coordinate(writingItemAt: target, options: .forReplacing, error: &coordination) { url in
                do { try data.write(to: url, options: .atomic) } catch { failure = error }
            }
            if let error = coordination ?? failure { throw error }

            // Limpiar es secundario: si falla, la copia nueva ya está a salvo.
            let keys: [URLResourceKey] = [.fileSizeKey]
            let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys)) ?? []
            let items = files.filter { BackupName.date($0.lastPathComponent) != nil }.map {
                (name: $0.lastPathComponent, size: (try? $0.resourceValues(forKeys: Set(keys)).fileSize) ?? 0)
            }
            for old in BackupName.surplus(items, keep: keep) {
                try? FileManager.default.removeItem(at: folder.appendingPathComponent(old))
            }
        }
    }

    /// Nombres de las copias de la carpeta, de la más reciente a la más antigua.
    nonisolated static func names() throws -> [String] {
        try access { folder in
            let all = try FileManager.default.contentsOfDirectory(atPath: folder.path).map { name in
                // iCloud puede dejar solo un marcador ".Nombre.json.icloud" si el archivo no está descargado.
                name.hasPrefix(".") && name.hasSuffix(".icloud") ? String(name.dropFirst().dropLast(".icloud".count)) : name
            }
            return Set(all).filter { BackupName.date($0) != nil }.sorted(by: >)
        }
    }

    nonisolated static func read(named name: String) throws -> Data {
        try access { try read($0.appendingPathComponent(name)) }
    }

    /// Lectura coordinada: si el archivo está solo en iCloud, espera a que se descargue.
    nonisolated static func read(_ file: URL) throws -> Data {
        let scoped = file.startAccessingSecurityScopedResource()
        defer { if scoped { file.stopAccessingSecurityScopedResource() } }
        var coordination: NSError?
        var result: Result<Data, Error> = .failure(BackupError.damaged)
        NSFileCoordinator().coordinate(readingItemAt: file, options: [], error: &coordination) { url in
            result = Result { try Data(contentsOf: url) }
        }
        if let coordination { throw coordination }
        return try result.get()
    }
}

// MARK: - Caducidad de la app instalada por sideload

enum AppSigning {
    /// Fecha en la que caduca la firma, leída del perfil incluido en la app.
    static let expiration: Date? = {
        guard let path = Bundle.main.path(forResource: "embedded", ofType: "mobileprovision"),
              let data = FileManager.default.contents(atPath: path) else { return nil }
        return expiration(inProfile: data)
    }()

    static func expiration(inProfile data: Data) -> Date? {
        guard let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex),
              let plist = try? PropertyListSerialization.propertyList(
                from: data.subdata(in: start.lowerBound..<end.upperBound), options: [], format: nil)
        else { return nil }
        return (plist as? [String: Any])?["ExpirationDate"] as? Date
    }

    /// Solo si es futura. Una fecha pasada con la app funcionando significa que la herramienta
    /// renovó el permiso sin cambiar este archivo, así que el dato ya no sirve.
    static var upcomingExpiration: Date? {
        guard let d = expiration, d > .now else { return nil }
        return d
    }
}

// MARK: - Gestor

@MainActor
final class BackupManager: ObservableObject {
    static let shared = BackupManager()

    enum Mode { case merge, replace }

    /// Mientras es true, RootView retira todas las pantallas: ninguna puede quedarse
    /// mostrando un entreno o una rutina que la restauración acaba de borrar.
    @Published private(set) var isRestoring = false
    @Published private(set) var isBusy = false
    @Published private(set) var folderName: String?
    @Published private(set) var lastBackup: Date?
    /// Último fallo de la copia automática, hasta que una salga bien.
    @Published private(set) var autoError: String?
    /// Resultado de la restauración, que muestra RootView.
    @Published var restoreMessage: String?

    private let defaults = UserDefaults.standard

    private init() {
        let t = defaults.double(forKey: "lastBackupDate")
        lastBackup = t > 0 ? Date(timeIntervalSince1970: t) : nil
        autoError = defaults.string(forKey: "backupAutoError")
        folderName = BackupFolder.isConfigured ? (defaults.string(forKey: "backupFolderName") ?? "Carpeta elegida") : nil
    }

    func markBackup() {
        lastBackup = .now
        defaults.set(Date.now.timeIntervalSince1970, forKey: "lastBackupDate")
    }

    private func setAutoError(_ text: String?) {
        autoError = text
        defaults.set(text, forKey: "backupAutoError")
    }

    var lastBackupText: String {
        guard let lastBackup else { return "nunca" }
        if Date.now.timeIntervalSince(lastBackup) < 60 { return "ahora mismo" }
        let f = RelativeDateTimeFormatter()
        f.locale = Locale(identifier: "es_ES")
        return f.localizedString(for: lastBackup, relativeTo: .now)
    }

    // MARK: Carpeta

    func chooseFolder(_ url: URL) throws {
        try BackupFolder.save(url)
        folderName = url.lastPathComponent
        defaults.set(url.lastPathComponent, forKey: "backupFolderName")
        setAutoError(nil)
    }

    func forgetFolder() {
        BackupFolder.forget()
        folderName = nil
        setAutoError(nil)
    }

    /// Abre la carpeta en la app Archivos.
    func openFolder() {
        guard let url = try? BackupFolder.resolve(),
              var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return }
        parts.scheme = "shareddocuments"
        if let target = parts.url { UIApplication.shared.open(target) }
    }

    /// Copia en la carpeta elegida. Se llama sola al terminar cada entreno.
    func autoBackup(_ context: ModelContext) {
        guard BackupFolder.isConfigured else { return }
        Task { try? await backupToFolder(context) }
    }

    func backupToFolder(_ context: ModelContext) async throws {
        do {
            let file = try makeFile(context)
            guard !file.workouts.isEmpty else { throw BackupError.nothingToSave }
            let data = try BackupCodec.encode(file)
            let name = BackupName.make(file.createdAt)
            // Por si se bloquea el móvil justo al terminar: pide a iOS tiempo para acabar de guardar.
            let task = UIApplication.shared.beginBackgroundTask(withName: "Copia de GymStats")
            defer { UIApplication.shared.endBackgroundTask(task) }
            try await Task.detached { try BackupFolder.write(data, name: name) }.value
            markBackup()
            setAutoError(nil)
        } catch {
            if (error as? BackupError) != .nothingToSave { setAutoError(error.localizedDescription) }
            throw error
        }
    }

    /// La copia válida más reciente. Si la última está dañada, prueba con la anterior.
    func latestInFolder() async throws -> BackupFile {
        isBusy = true
        defer { isBusy = false }
        let names = try await Task.detached { try BackupFolder.names() }.value
        var firstError: Error?
        for name in names {
            do {
                let data = try await Task.detached { try BackupFolder.read(named: name) }.value
                return try BackupCodec.decode(data)
            } catch {
                if firstError == nil { firstError = error }
            }
        }
        throw firstError ?? BackupError.folderEmpty
    }

    func readFile(_ url: URL) async throws -> BackupFile {
        isBusy = true
        defer { isBusy = false }
        let data = try await Task.detached { try BackupFolder.read(url) }.value
        return try BackupCodec.decode(data)
    }

    // MARK: Crear la copia

    func makeFile(_ context: ModelContext) throws -> BackupFile {
        func pack(_ s: SetEntry) -> BackupSet {
            BackupSet(id: s.uuid, exercise: s.exercise, variant: s.variant,
                      weight: s.weight, reps: s.reps, timestamp: s.timestamp)
        }
        let workouts = try context.fetch(FetchDescriptor<Workout>())
        let sets = try context.fetch(FetchDescriptor<SetEntry>())
        let records = try context.fetch(FetchDescriptor<ManualRecord>())
        let routines = try context.fetch(FetchDescriptor<RoutineTemplate>())

        return BackupFile(
            createdAt: .now,
            workouts: workouts.filter { !$0.sets.isEmpty }.sorted { $0.date < $1.date }.map { w in
                BackupWorkout(id: w.uuid, date: w.date, finished: w.finished, routineID: w.routineID,
                              routineName: w.title, plan: w.plan,
                              sets: w.sets.sorted { $0.timestamp < $1.timestamp }.map(pack))
            },
            looseSets: sets.filter { $0.workout == nil }.map(pack),
            records: records.map {
                BackupRecord(exercise: $0.exercise, variant: $0.variant, weight: $0.weight, reps: $0.reps, date: $0.date)
            },
            routines: routines.sorted { $0.position < $1.position }.map { r in
                BackupRoutine(id: r.uuid, name: r.name, position: r.position, archived: r.archived,
                              schedule: r.scheduleRaw, updatedAt: r.updatedAt,
                              exercises: r.exercises.sorted { $0.position < $1.position }.map {
                                  BackupExercise(id: $0.uuid, def: $0.def, position: $0.position, archived: $0.archived)
                              })
            },
            settings: BackupSettings(
                startDate: defaults.double(forKey: "startDate"),
                userName: defaults.string(forKey: "userName"),
                accentChoice: defaults.string(forKey: "accentChoice"),
                appAppearance: defaults.string(forKey: "appAppearance"),
                restTimerEnabled: defaults.bool(forKey: "restTimerEnabled"),
                restDuration: defaults.integer(forKey: "restDuration"),
                restNoticeLead: defaults.integer(forKey: "restNoticeLead"),
                stagnationEnabled: defaults.bool(forKey: "stagnationEnabled"),
                stagnationDays: defaults.integer(forKey: "stagnationDays")
            )
        )
    }

    /// Archivo temporal listo para la hoja de compartir.
    func exportFile(_ context: ModelContext, csv: Bool) throws -> URL {
        let file = try makeFile(context)
        guard !file.workouts.isEmpty else { throw BackupError.nothingToSave }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(BackupName.make(file.createdAt, ext: csv ? "csv" : "json"))
        try (csv ? BackupCodec.csv(file) : BackupCodec.encode(file)).write(to: url, options: .atomic)
        return url
    }

    // MARK: Restaurar

    private var safetyURL: URL {
        URL.applicationSupportDirectory.appendingPathComponent("antes-de-restaurar.json")
    }

    var canUndoRestore: Bool { FileManager.default.fileExists(atPath: safetyURL.path) }

    /// Restaura y deja el resultado en `restoreMessage`.
    func restore(_ file: BackupFile, mode: Mode, _ context: ModelContext) async {
        isRestoring = true
        try? await Task.sleep(for: .milliseconds(400))   // deja que se cierren las pantallas
        do {
            try context.save()
            let before = try makeFile(context)
            if !before.workouts.isEmpty {
                try FileManager.default.createDirectory(at: URL.applicationSupportDirectory, withIntermediateDirectories: true)
                try BackupCodec.encode(before).write(to: safetyURL, options: .atomic)
            }
            let added = try apply(file, mode: mode, context)
            restoreMessage = mode == .replace
                ? "Copia restaurada: \(file.workouts.count) entrenos y \(file.setCount) series."
                : (added == 0 ? "No faltaba ninguna serie: ya lo tenías todo." : "Se han añadido \(added) series que faltaban.")
        } catch {
            context.rollback()
            restoreMessage = "No se ha podido restaurar y no se ha cambiado nada. \(error.localizedDescription)"
        }
        isRestoring = false
    }

    func undoRestore(_ context: ModelContext) async {
        guard let data = try? Data(contentsOf: safetyURL), let file = try? BackupCodec.decode(data) else {
            restoreMessage = "No se ha podido leer la copia previa."
            return
        }
        await restore(file, mode: .replace, context)
    }

    /// Aplica una copia. Devuelve las series añadidas.
    /// - merge: añade lo que falta y respeta lo que ya hay; en rutinas y récords gana lo más reciente.
    /// - replace: deja la app exactamente como estaba en la copia.
    /// Se guarda todo de una vez al final: o entra completa, o no cambia nada.
    @discardableResult
    func apply(_ file: BackupFile, mode: Mode, _ context: ModelContext) throws -> Int {
        let replacing = mode == .replace

        // Series y entrenos, emparejados por identificador
        let localWorkouts = try context.fetch(FetchDescriptor<Workout>())
        let localSets = try context.fetch(FetchDescriptor<SetEntry>())
        var workoutByID = Dictionary(localWorkouts.map { ($0.uuid, $0) }, uniquingKeysWith: { a, _ in a })
        var setByID = Dictionary(localSets.map { ($0.uuid, $0) }, uniquingKeysWith: { a, _ in a })
        var added = 0

        func put(_ b: BackupSet, in workout: Workout?) {
            if let s = setByID[b.id] {
                guard replacing else { return }
                s.exercise = b.exercise
                s.variant = b.variant
                s.weight = b.weight
                s.reps = b.reps
                s.timestamp = b.timestamp
                if s.workout?.uuid != workout?.uuid { s.workout = workout }
            } else {
                let s = SetEntry(exercise: b.exercise, variant: b.variant, weight: b.weight, reps: b.reps)
                s.uuid = b.id
                s.timestamp = b.timestamp
                context.insert(s)
                s.workout = workout
                setByID[b.id] = s
                added += 1
            }
        }

        for b in file.workouts {
            let w: Workout
            if let local = workoutByID[b.id] {
                w = local
                if replacing {
                    w.date = b.date
                    w.finished = b.finished
                    w.routineID = b.routineID
                    w.routineName = b.routineName
                    w.plan = b.plan
                }
            } else {
                w = Workout(date: b.date, routineID: b.routineID, routineName: b.routineName, plan: b.plan)
                w.uuid = b.id
                w.finished = b.finished
                context.insert(w)
                workoutByID[b.id] = w
            }
            for s in b.sets { put(s, in: w) }
        }
        for s in file.looseSets { put(s, in: nil) }

        if replacing {
            let keepSets = Set(file.workouts.flatMap { $0.sets.map(\.id) } + file.looseSets.map(\.id))
            let keepWorkouts = Set(file.workouts.map(\.id))
            for s in localSets where !keepSets.contains(s.uuid) { context.delete(s) }
            for w in localWorkouts where !keepWorkouts.contains(w.uuid) { context.delete(w) }
        }

        try applyRecords(file.records, replacing: replacing, context)
        // Una copia sin rutinas no debe dejar la app sin ninguna.
        if !file.routines.isEmpty { try applyRoutines(file.routines, replacing: replacing, context) }

        try context.save()
        if let s = file.settings { applySettings(s, replacing: replacing) }
        return added
    }

    private func applyRecords(_ records: [BackupRecord], replacing: Bool, _ context: ModelContext) throws {
        var local: [String: ManualRecord] = [:]
        for r in try context.fetch(FetchDescriptor<ManualRecord>()) {
            if replacing { context.delete(r) } else { local["\(r.exercise)|\(r.variant)"] = r }
        }
        for b in records {
            if let r = local["\(b.exercise)|\(b.variant)"] {
                guard b.date > r.date else { continue }
                r.weight = b.weight
                r.reps = b.reps
                r.date = b.date
            } else {
                context.insert(ManualRecord(exercise: b.exercise, variant: b.variant,
                                            weight: b.weight, reps: b.reps, date: b.date))
            }
        }
    }

    private func applyRoutines(_ routines: [BackupRoutine], replacing: Bool, _ context: ModelContext) throws {
        let local = try context.fetch(FetchDescriptor<RoutineTemplate>())
        let byID = Dictionary(local.map { ($0.uuid, $0) }, uniquingKeysWith: { a, _ in a })

        for b in routines {
            let r: RoutineTemplate
            if let found = byID[b.id] {
                guard replacing || b.updatedAt > found.updatedAt else { continue }
                r = found
            } else {
                r = RoutineTemplate(name: b.name, position: b.position)
                r.uuid = b.id
                context.insert(r)
            }
            r.name = b.name
            r.position = b.position
            r.archived = b.archived
            r.scheduleRaw = b.schedule
            r.updatedAt = b.updatedAt

            let old = r.exercises
            let oldByID = Dictionary(old.map { ($0.uuid, $0) }, uniquingKeysWith: { a, _ in a })
            for x in b.exercises {
                if let e = oldByID[x.id] {
                    e.name = x.def.name
                    e.variants = x.def.variants
                    e.defaultVariant = x.def.defaultVariant ?? ""
                    e.weightedVariants = x.def.weightedVariants
                    e.targetSets = x.def.targetSets
                    e.position = x.position
                    e.archived = x.archived
                } else {
                    let e = ExerciseTemplate(def: x.def, position: x.position)
                    e.uuid = x.id
                    e.archived = x.archived
                    context.insert(e)
                    e.routine = r
                }
            }
            // En "combinar" no se borra nada que no venga en la copia: solo se añade o actualiza.
            if replacing {
                let keep = Set(b.exercises.map(\.id))
                for e in old where !keep.contains(e.uuid) { context.delete(e) }
            }
        }

        if replacing {
            let keep = Set(routines.map(\.id))
            for r in local where !keep.contains(r.uuid) { context.delete(r) }
        }
    }

    private func applySettings(_ s: BackupSettings, replacing: Bool) {
        // La fecha de inicio decide desde cuándo cuentan las faltas: interesa la más antigua.
        if let start = s.startDate, start > 0 {
            let current = defaults.double(forKey: "startDate")
            defaults.set(replacing || current == 0 ? start : min(start, current), forKey: "startDate")
        }
        guard replacing else { return }
        func set(_ value: Any?, _ key: String) { if let value { defaults.set(value, forKey: key) } }
        set(s.userName, "userName")
        set(s.accentChoice, "accentChoice")
        set(s.appAppearance, "appAppearance")
        set(s.restTimerEnabled, "restTimerEnabled")
        set(s.restDuration, "restDuration")
        set(s.restNoticeLead, "restNoticeLead")
        set(s.stagnationEnabled, "stagnationEnabled")
        set(s.stagnationDays, "stagnationDays")
    }
}
