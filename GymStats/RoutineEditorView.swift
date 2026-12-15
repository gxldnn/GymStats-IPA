import SwiftUI
import SwiftData

// MARK: - Nivel 1: lista de rutinas

struct RoutinesListView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \RoutineTemplate.position) private var routines: [RoutineTemplate]
    @State private var showNew = false
    @State private var newName = ""
    @State private var toRemove: RoutineTemplate?
    @State private var confirmRemove = false

    private var active: [RoutineTemplate] { routines.filter { !$0.archived } }
    private var archived: [RoutineTemplate] { routines.filter(\.archived) }

    var body: some View {
        List {
            Section {
                ForEach(active, id: \.uuid) { r in
                    NavigationLink { RoutineEditorView(routine: r) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(r.name).font(.headline)
                            Text("\(WeekdayText.describe(r.currentDays)) · \(r.activeExercises.count) ejercicios")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .swipeActions {
                        Button("Quitar") {
                            toRemove = r
                            confirmRemove = true
                        }
                        .tint(.red)
                    }
                }
                .onMove { from, to in
                    var list = active
                    list.move(fromOffsets: from, toOffset: to)
                    for (i, r) in list.enumerated() where r.position != i {
                        r.position = i
                        r.updatedAt = .now
                    }
                    try? context.save()
                }
                Button { newName = ""; showNew = true } label: {
                    Label("Nueva rutina", systemImage: "plus.circle.fill")
                }
            } footer: {
                Text("Desliza para quitar. Mantén pulsada una fila y arrástrala para reordenar.")
            }

            if !archived.isEmpty {
                Section {
                    ForEach(archived, id: \.uuid) { r in
                        HStack {
                            Text(r.name).foregroundStyle(.secondary)
                            Spacer()
                            Button("Recuperar") { RoutineLibrary.restore(r, existing: routines, context) }
                                .buttonStyle(.bordered)
                        }
                    }
                } header: {
                    Text("Archivadas")
                } footer: {
                    Text("Sus entrenos siguen en el calendario y en Progreso.")
                }
            }
        }
        .navigationTitle("Rutinas")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Nueva rutina", isPresented: $showNew) {
            TextField("Nombre, p. ej. Pierna", text: $newName)
            Button("Crear") {
                guard !RoutineLibrary.clean(newName).isEmpty else { return }
                _ = RoutineLibrary.createRoutine(named: newName, existing: routines, context)
            }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Después tócala para elegir días y ejercicios.")
        }
        .confirmationDialog("¿Quitar «\(toRemove?.name ?? "")»?", isPresented: $confirmRemove, titleVisibility: .visible) {
            Button("Quitar rutina", role: .destructive) {
                if let r = toRemove { RoutineLibrary.remove(r, context) }
                toRemove = nil
            }
            Button("Cancelar", role: .cancel) { toRemove = nil }
        } message: {
            Text("Tus entrenos no se borran. Si la has usado alguna vez, quedará archivada y podrás recuperarla.")
        }
    }
}

// MARK: - Nivel 2: una rutina

struct RoutineEditorView: View {
    @Bindable var routine: RoutineTemplate
    @Environment(\.modelContext) private var context
    @Environment(\.appAccent) private var accent
    @State private var name = ""
    @State private var showAdd = false

    private var exercises: [ExerciseTemplate] { routine.activeExercises }
    private var archived: [ExerciseTemplate] {
        routine.exercises.filter(\.archived).sorted { $0.name < $1.name }
    }

    var body: some View {
        List {
            Section("Nombre") {
                TextField("Nombre de la rutina", text: $name)
                    .onSubmit(saveName)
            }

            Section {
                HStack(spacing: 6) {
                    ForEach(WeekdayText.order, id: \.self) { day in dayButton(day) }
                }
                .frame(maxWidth: .infinity)
            } header: {
                Text("Días")
            } footer: {
                Text("\(WeekdayText.describe(routine.currentDays)). El cambio cuenta desde hoy: las faltas de días anteriores no se recalculan.")
            }

            Section {
                ForEach(exercises, id: \.uuid) { e in
                    NavigationLink { ExerciseEditorView(exercise: e) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(e.name)
                            if !e.variants.isEmpty {
                                Text(e.variants.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .swipeActions {
                        Button("Quitar") { withAnimation { RoutineLibrary.remove(e, from: routine, context) } }
                            .tint(.red)
                    }
                }
                .onMove { from, to in
                    var list = exercises
                    list.move(fromOffsets: from, toOffset: to)
                    RoutineLibrary.reorder(list, in: routine, context)
                }
                Button { showAdd = true } label: {
                    Label("Añadir ejercicio", systemImage: "plus.circle.fill")
                }
            } header: {
                Text("Ejercicios")
            } footer: {
                Text("Toca uno para cambiar su nombre o sus variantes, desliza para quitarlo o mantenlo pulsado para moverlo. Al quitar un ejercicio conservas su historial.")
            }

            if !archived.isEmpty {
                Section("Quitados") {
                    ForEach(archived, id: \.uuid) { e in
                        HStack {
                            Text(e.name).foregroundStyle(.secondary)
                            Spacer()
                            Button("Recuperar") { withAnimation { RoutineLibrary.add(e.def, to: routine, context) } }
                                .buttonStyle(.bordered)
                        }
                    }
                }
            }
        }
        .navigationTitle(routine.name)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showAdd) { AddExerciseView(routine: routine) }
        .onAppear { name = routine.name }
        .onDisappear(perform: saveName)
    }

    private func dayButton(_ day: Int) -> some View {
        let on = routine.currentDays.contains(day)
        return Button {
            var days = routine.currentDays
            if on { days.remove(day) } else { days.insert(day) }
            RoutineLibrary.setDays(days, for: routine)
            try? context.save()
        } label: {
            Text(WeekdayText.initials[day] ?? "")
                .font(.subheadline.bold())
                .frame(maxWidth: .infinity, minHeight: 40)
                .background(on ? accent : Color.secondary.opacity(0.18), in: Circle())
                .foregroundStyle(on ? Color.white : Color.primary)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(WeekdayText.names[day] ?? "")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func saveName() {
        let new = RoutineLibrary.clean(name)
        guard !new.isEmpty, new != routine.name else { return }
        routine.name = new
        routine.updatedAt = .now
        try? context.save()
    }
}

// MARK: - Añadir ejercicio

/// Sugiere los ejercicios que ya existen para no partir el historial por una errata.
private struct AddExerciseView: View {
    let routine: RoutineTemplate
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \RoutineTemplate.position) private var routines: [RoutineTemplate]
    @Query private var sets: [SetEntry]
    @State private var text = ""
    @State private var known: [ExerciseDef] = []
    @FocusState private var focused: Bool

    init(routine: RoutineTemplate) { self.routine = routine }

    private var query: String { RoutineLibrary.folded(text) }
    private var match: ExerciseDef? { known.first { RoutineLibrary.folded($0.name) == query } }
    private var alreadyHere: Bool { routine.activeExercises.contains { RoutineLibrary.folded($0.name) == query } }
    private var suggestions: [ExerciseDef] {
        let here = Set(routine.activeExercises.map { RoutineLibrary.folded($0.name) })
        return known.filter {
            let n = RoutineLibrary.folded($0.name)
            return !here.contains(n) && (query.isEmpty || n.contains(query))
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TextField("Nombre del ejercicio", text: $text)
                        .focused($focused)
                        .onSubmit(addTyped)
                    if !query.isEmpty {
                        if alreadyHere {
                            Text("Ya está en esta rutina.").font(.footnote).foregroundStyle(.secondary)
                        } else if match == nil {
                            Button { addTyped() } label: {
                                Label("Crear «\(RoutineLibrary.clean(text))»", systemImage: "plus.circle.fill")
                            }
                        }
                    }
                }
                if !suggestions.isEmpty {
                    Section {
                        ForEach(suggestions) { def in
                            Button { add(def) } label: {
                                HStack {
                                    Text(def.name).foregroundStyle(Color.primary)
                                    Spacer()
                                    Image(systemName: "plus.circle")
                                }
                            }
                        }
                    } header: {
                        Text("Ejercicios que ya tienes")
                    } footer: {
                        Text("Si eliges uno de estos, continúa con el mismo historial.")
                    }
                }
            }
            .navigationTitle("Añadir ejercicio")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
            }
            .onAppear {
                known = RoutineLibrary.catalog(routines, sets: sets, includeUnused: true)
                focused = true
            }
        }
    }

    private func addTyped() {
        let name = RoutineLibrary.clean(text)
        guard !name.isEmpty, !alreadyHere else { return }
        add(match ?? ExerciseDef(name: name))
    }

    private func add(_ def: ExerciseDef) {
        RoutineLibrary.add(def, to: routine, context)
        dismiss()
    }
}

// MARK: - Nivel 3: un ejercicio

struct ExerciseEditorView: View {
    @Bindable var exercise: ExerciseTemplate
    @Environment(\.modelContext) private var context
    @Query private var routines: [RoutineTemplate]
    @Query private var sets: [SetEntry]

    @State private var name = ""
    @State private var newVariant = ""
    @State private var renaming: String?
    @State private var showRename = false
    @State private var variantName = ""
    @State private var confirmMerge = false
    @State private var errorText: String?

    init(exercise: ExerciseTemplate) { self.exercise = exercise }

    private var cleanName: String { RoutineLibrary.clean(name) }
    private var changed: Bool { !cleanName.isEmpty && cleanName != exercise.name }
    private var mySets: [SetEntry] { sets.filter { $0.exercise == exercise.name } }

    /// Otro ejercicio que ya se llama así: renombrar uniría los dos historiales.
    private var clash: String? {
        guard changed else { return nil }
        return RoutineLibrary.catalog(routines, sets: sets, includeUnused: true)
            .map(\.name)
            .first { $0 != exercise.name && RoutineLibrary.same($0, cleanName) }
    }

    var body: some View {
        let count = mySets.count
        let clash = clash

        form(count: count, clash: clash)
            .navigationTitle(exercise.name)
            .navigationBarTitleDisplayMode(.inline)
            .onAppear { name = exercise.name }
            .onDisappear { if changed && self.clash == nil { rename() } }
            .alert("Renombrar variante", isPresented: $showRename) {
                TextField("Nombre", text: $variantName)
                Button("Guardar", action: renameVariant)
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("Se actualizarán también las series registradas con ella.")
            }
            .confirmationDialog("¿Unir los dos ejercicios?", isPresented: $confirmMerge, titleVisibility: .visible) {
                Button("Unir historiales", role: .destructive) { rename() }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("Las \(count) series de «\(exercise.name)» pasarán a «\(clash ?? "")». No se puede deshacer.")
            }
            .alert("No se ha podido guardar", isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
                Button("Aceptar") {}
            } message: {
                Text(errorText ?? "")
            }
    }

    private func form(count: Int, clash: String?) -> some View {
        List {
            Section {
                TextField("Nombre del ejercicio", text: $name)
                    .onSubmit { submitName() }
                if changed {
                    Button(clash == nil ? "Guardar nombre" : "Unir con «\(clash ?? "")»") { submitName() }
                }
            } header: {
                Text("Nombre")
            } footer: {
                if let clash {
                    Text("Ya tienes «\(clash)». Puedes unir los dos historiales, pero después no se podrán separar.")
                } else if count > 0 {
                    Text("Al cambiarlo se actualizan también sus \(count) series, sus récords y las demás rutinas que lo usen.")
                }
            }

            Section {
                ForEach(exercise.variants, id: \.self) { v in
                    Button { setDefault(v) } label: {
                        HStack {
                            Text(v).foregroundStyle(Color.primary)
                            Spacer()
                            if v == (exercise.def.defaultVariant ?? exercise.variants.first) {
                                Text("Predeterminada").font(.caption).foregroundStyle(.secondary)
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                    .swipeActions {
                        Button("Quitar") { withAnimation { removeVariant(v) } }.tint(.red)
                        Button("Renombrar") {
                            renaming = v
                            variantName = v
                            showRename = true
                        }
                        .tint(.gray)
                    }
                }
                HStack {
                    TextField("Añadir variante, p. ej. Mancuernas", text: $newVariant)
                        .onSubmit(addVariant)
                    Button("Añadir", action: addVariant)
                        .buttonStyle(.bordered)
                        .disabled(RoutineLibrary.clean(newVariant).isEmpty)
                }
            } header: {
                Text("Variantes")
            } footer: {
                Text(variantFooter(count))
            }

            Section {
                if exercise.targetSets > 0 {
                    Stepper("\(exercise.targetSets) \(exercise.targetSets == 1 ? "serie" : "series")",
                           value: targetSetsBinding, in: 1...10)
                    Button("Quitar objetivo", role: .destructive) { RoutineLibrary.setTargetSets(0, of: exercise, context) }
                } else {
                    Button("Fijar un número de series") { RoutineLibrary.setTargetSets(3, of: exercise, context) }
                }
            } header: {
                Text("Objetivo")
            } footer: {
                Text(exercise.targetSets > 0
                    ? "Mientras entrenas, verás cuántas series llevas de las \(exercise.targetSets) previstas."
                    : "Opcional: si fijas un número, verás tu progreso (por ejemplo 2/4) mientras entrenas.")
            }

            Section {
                if exercise.variants.isEmpty {
                    Toggle("Registrar como lastre", isOn: weightedBinding(""))
                } else {
                    ForEach(exercise.variants, id: \.self) { v in
                        Toggle(v, isOn: weightedBinding(v))
                    }
                }
            } header: {
                Text("Tipo de peso")
            } footer: {
                Text("Con lastre, el número que deslizas es el peso añadido (un disco, un cinturón). La app lo suma a tu peso corporal, que defines en Configuración → Perfil, para calcular el peso total de la serie.")
            }
        }
    }

    private var targetSetsBinding: Binding<Int> {
        Binding(
            get: { exercise.targetSets },
            set: { RoutineLibrary.setTargetSets($0, of: exercise, context) }
        )
    }

    private func weightedBinding(_ variant: String) -> Binding<Bool> {
        Binding(
            get: { exercise.weightedVariants.contains(variant) },
            set: { RoutineLibrary.setWeighted($0, variant: variant, of: exercise, context) }
        )
    }

    private func variantFooter(_ count: Int) -> String {
        if exercise.variants.isEmpty {
            return count > 0
                ? "Opcional. Si añades variantes, las \(count) series que ya tienes se verán en Progreso como «Sin variante»."
                : "Opcional: sirven para separar el progreso, por ejemplo entre máquina y peso libre."
        }
        return "Toca una para que sea la que se abre por defecto. Desliza para renombrarla o quitarla; sus series se conservan."
    }

    // MARK: Cambios

    private func submitName() {
        guard changed else { return }
        if clash == nil { rename() } else { confirmMerge = true }
    }

    private func rename() {
        let target = clash ?? cleanName
        do {
            try RoutineLibrary.renameExercise(exercise.name, to: target, context)
            name = target
        } catch {
            errorText = error.localizedDescription
        }
    }

    private func saveVariants(_ list: [String], default new: String) {
        exercise.variants = list
        exercise.defaultVariant = list.contains(new) ? new : (list.first ?? "")
        exercise.routine?.updatedAt = .now
        do { try context.save() } catch { errorText = error.localizedDescription }
    }

    private func setDefault(_ v: String) { saveVariants(exercise.variants, default: v) }

    private func addVariant() {
        let v = RoutineLibrary.clean(newVariant)
        guard !v.isEmpty else { return }
        newVariant = ""
        guard !exercise.variants.contains(where: { RoutineLibrary.same($0, v) }) else { return }
        // Si ya hubo series con esa variante escrita de otra forma, se reutiliza su nombre.
        let used = mySets.map(\.variant).first { RoutineLibrary.same($0, v) }
        saveVariants(exercise.variants + [used ?? v], default: exercise.defaultVariant)
    }

    private func removeVariant(_ v: String) {
        if exercise.weightedVariants.contains(v) {
            RoutineLibrary.setWeighted(false, variant: v, of: exercise, context)
        }
        saveVariants(exercise.variants.filter { $0 != v }, default: exercise.defaultVariant)
    }

    private func renameVariant() {
        guard let old = renaming else { return }
        let new = RoutineLibrary.clean(variantName)
        renaming = nil
        guard !new.isEmpty, new != old else { return }
        if exercise.variants.contains(where: { $0 != old && RoutineLibrary.same($0, new) }) {
            errorText = "Ya hay una variante con ese nombre."
            return
        }
        do { try RoutineLibrary.renameVariant(of: exercise.name, old, to: new, context) } catch {
            errorText = error.localizedDescription
        }
    }
}
