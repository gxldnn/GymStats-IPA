import SwiftUI
import SwiftData
import UniformTypeIdentifiers

// MARK: - Pantalla de copias

struct BackupView: View {
    @Environment(\.modelContext) private var context
    @ObservedObject private var manager = BackupManager.shared
    @Query private var workouts: [Workout]
    @Query private var sets: [SetEntry]

    private enum Source { case folder, file }
    private struct Shared: Identifiable {
        let url: URL
        let isBackup: Bool
        var id: URL { url }
    }

    @State private var source = Source.folder
    @State private var showPicker = false
    @State private var shared: Shared?
    @State private var pending: BackupFile?
    @State private var confirmRestore = false
    @State private var confirmUndo = false
    @State private var alertText: String?

    private var hasData: Bool { workouts.contains { !$0.sets.isEmpty } }

    var body: some View {
        form
            .navigationTitle("Copia de seguridad")
            .navigationBarTitleDisplayMode(.inline)
            .disabled(manager.isBusy)
            .overlay { if manager.isBusy { ProgressView().controlSize(.large) } }
            .fileImporter(isPresented: $showPicker, allowedContentTypes: source == .folder ? [.folder] : [.json]) { result in
                handle(result)
            }
            .sheet(item: $shared) { item in
                ShareSheet(url: item.url) { if item.isBackup { manager.markBackup() } }
                    .presentationDetents([.medium, .large])
            }
            .confirmationDialog("¿Restaurar esta copia?", isPresented: $confirmRestore, titleVisibility: .visible, presenting: pending) { file in
                if hasData {
                    Button("Combinar: añadir lo que falta") { restore(file, .merge) }
                    Button("Reemplazar todo", role: .destructive) { restore(file, .replace) }
                } else {
                    Button("Restaurar") { restore(file, .replace) }
                }
                Button("Cancelar", role: .cancel) {}
            } message: { file in
                Text(describe(file))
            }
            .confirmationDialog("¿Deshacer la última restauración?", isPresented: $confirmUndo, titleVisibility: .visible) {
                Button("Volver a como estaba", role: .destructive) { Task { await manager.undoRestore(context) } }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("La app volverá a los datos que tenía justo antes de restaurar. Lo registrado después se perderá.")
            }
            .alert("Copia de seguridad", isPresented: Binding(get: { alertText != nil }, set: { if !$0 { alertText = nil } })) {
                Button("Aceptar") {}
            } message: {
                Text(alertText ?? "")
            }
    }

    private var form: some View {
        Form {
            Section {
                LabeledContent("Última copia", value: manager.lastBackupText)
                if let d = AppSigning.upcomingExpiration {
                    LabeledContent("La app caduca", value: esDate(d, .dateTime.weekday().day().month().hour().minute()))
                }
                if let e = manager.autoError {
                    Label("La última copia automática falló. \(e)", systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote).foregroundStyle(.orange)
                }
            }

            Section {
                if let name = manager.folderName {
                    LabeledContent("Carpeta", value: name)
                    Button("Hacer copia ahora") { run { try await manager.backupToFolder(context); alertText = "Copia guardada en «\(name)»." } }
                    Button("Ver carpeta de copias") { manager.openFolder() }
                    Button("Cambiar carpeta") { open(.folder) }
                    Button("Desactivar copia automática", role: .destructive) { manager.forgetFolder() }
                } else {
                    Button("Elegir carpeta y activar") { open(.folder) }
                }
            } header: {
                Text("Copia automática")
            } footer: {
                Text("Al terminar cada entreno se guarda una copia en la carpeta que elijas (por ejemplo, una en iCloud Drive). Se conservan las \(BackupFolder.keep) últimas y la más completa. Si borras la app, los archivos siguen ahí: al reinstalar, elige la misma carpeta.")
            }

            Section {
                Button("Restaurar última copia") {
                    if manager.folderName == nil { open(.folder) } else { offerLatest() }
                }
                Button("Importar un archivo") { open(.file) }
                Button("Pegar copia de texto") { paste() }
                if manager.canUndoRestore {
                    Button("Deshacer última restauración") { confirmUndo = true }
                }
            } header: {
                Text("Restaurar")
            } footer: {
                Text("Antes de cambiar nada podrás ver qué contiene la copia y elegir entre combinar o reemplazar.")
            }

            Section {
                Button("Exportar copia (JSON)") { export(csv: false) }
                Button("Copiar como texto") { copyText() }
                Button("Exportar para Excel (CSV)") { export(csv: true) }
            } header: {
                Text("Copia manual")
            } footer: {
                Text("El texto sirve para pegarlo en una nota o un correo. El CSV es para consultar tus series; no se puede restaurar. La foto de perfil no se incluye.")
            }
        }
    }

    private func describe(_ file: BackupFile) -> String {
        let date = esDate(file.createdAt, .dateTime.day().month(.wide).year().hour().minute())
        var text = "Copia del \(date): \(file.workouts.count) entrenos, \(file.setCount) series y \(file.routines.filter { !$0.archived }.count) rutinas."
        if hasData {
            text += "\nAhora tienes \(workouts.filter { !$0.sets.isEmpty }.count) entrenos y \(sets.count) series. Reemplazar borra lo que no esté en la copia."
        }
        return text
    }

    // MARK: Acciones

    private func run(_ action: @escaping () async throws -> Void) {
        Task {
            do { try await action() } catch { alertText = error.localizedDescription }
        }
    }

    private func open(_ kind: Source) {
        source = kind
        showPicker = true
    }

    private func ask(_ file: BackupFile) {
        pending = file
        confirmRestore = true
    }

    private func restore(_ file: BackupFile, _ mode: BackupManager.Mode) {
        Task { await manager.restore(file, mode: mode, context) }
    }

    private func offerLatest() {
        run { ask(try await manager.latestInFolder()) }
    }

    private func handle(_ result: Result<URL, Error>) {
        switch result {
        case .failure(let error):
            alertText = error.localizedDescription
        case .success(let url) where source == .file:
            run {
                let file = try await manager.readFile(url)
                await pickerClosed()
                ask(file)
            }
        case .success(let url):
            run {
                await pickerClosed()
                try manager.chooseFolder(url)
                // Si la carpeta ya guarda más de lo que hay aquí (app recién reinstalada),
                // se ofrece restaurar antes de escribir una copia nueva.
                if let old = try? await manager.latestInFolder(), old.setCount > sets.count {
                    ask(old)
                } else if hasData {
                    try await manager.backupToFolder(context)
                    alertText = "Copia automática activada. Ya hay una primera copia en «\(url.lastPathComponent)»."
                } else {
                    alertText = "Copia automática activada. La primera se hará al terminar tu próximo entreno."
                }
            }
        }
    }

    /// Espera a que termine de cerrarse el selector: iOS no muestra un diálogo encima de otro.
    private func pickerClosed() async { try? await Task.sleep(for: .milliseconds(700)) }

    private func export(csv: Bool) {
        do { shared = Shared(url: try manager.exportFile(context, csv: csv), isBackup: !csv) } catch {
            alertText = error.localizedDescription
        }
    }

    private func copyText() {
        do {
            let file = try manager.makeFile(context)
            guard !file.workouts.isEmpty else { throw BackupError.nothingToSave }
            UIPasteboard.general.string = try BackupCodec.encodeText(file)
            manager.markBackup()
            alertText = "Copiado. Pégalo entero en una nota o un correo con la fecha de hoy en el título."
        } catch {
            alertText = error.localizedDescription
        }
    }

    private func paste() {
        do { ask(try BackupCodec.decodeText(UIPasteboard.general.string ?? "")) } catch {
            alertText = error.localizedDescription
        }
    }
}

/// Hoja de compartir de iOS: Guardar en Archivos, AirDrop, correo…
private struct ShareSheet: UIViewControllerRepresentable {
    let url: URL
    let onDone: () -> Void

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let vc = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        vc.completionWithItemsHandler = { _, completed, _, _ in if completed { onDone() } }
        return vc
    }

    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

// MARK: - Aviso discreto en Inicio

/// Solo aparece si hay algo que hacer: la app caduca pronto, la copia automática falló
/// o llevas más de una semana sin copia.
struct BackupNotice: View {
    /// Del más reciente al más antiguo.
    let workouts: [Workout]
    @ObservedObject private var manager = BackupManager.shared
    @State private var open = false

    private var message: String? {
        guard let last = workouts.first(where: { !$0.sets.isEmpty })?.date else { return nil }
        if manager.autoError != nil { return "La última copia automática falló. Tócalo para revisarla." }

        // Con una copia posterior al último entreno no hay nada que avisar.
        if let b = manager.lastBackup, b > last { return nil }
        if let d = AppSigning.upcomingExpiration, d.timeIntervalSinceNow < 2 * 86_400 {
            let when = esDate(d, .dateTime.weekday(.wide).hour().minute())
            return "La app caduca el \(when) y hay entrenos sin copiar. Haz una copia antes de refrescarla."
        }
        guard let b = manager.lastBackup else { return "Tus entrenos no tienen copia de seguridad. Tócalo para activarla." }
        return b.timeIntervalSinceNow < -7 * 86_400 ? "Última copia: \(manager.lastBackupText)." : nil
    }

    var body: some View {
        if let message {
            Button { open = true } label: {
                HStack(spacing: 10) {
                    Image(systemName: "externaldrive.badge.exclamationmark").foregroundStyle(.orange)
                    Text(message).font(.footnote).multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                }
                .card()
            }
            .buttonStyle(.plain)
            .sheet(isPresented: $open) {
                NavigationStack {
                    BackupView()
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) { Button("Listo") { open = false } }
                        }
                }
            }
        }
    }
}
