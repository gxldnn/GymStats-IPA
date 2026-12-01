import SwiftUI
import SwiftData

@main
struct GymStatsApp: App {
    @AppStorage("accentChoice") private var accentRaw = AccentChoice.blue.rawValue

    init() {
        // Fecha desde la que se cuentan las faltas en el calendario
        UserDefaults.standard.register(defaults: [
            "restTimerEnabled": true,
            "restDuration": 180,
            "restNoticeLead": 0,
            "stagnationEnabled": true,
            "stagnationDays": 28,
            "appAppearance": "dark"
        ])
        if UserDefaults.standard.double(forKey: "startDate") == 0 {
            UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "startDate")
        }
    }

    private var accent: Color { (AccentChoice(rawValue: accentRaw) ?? .blue).color }

    var body: some Scene {
        WindowGroup {
            RootView()
                .tint(accent)
                .environment(\.appAccent, accent)
                .environmentObject(RestTimer.shared)
                .environment(\.locale, Locale(identifier: "es_ES"))
        }
        .modelContainer(for: [Workout.self, SetEntry.self, ManualRecord.self,
                              RoutineTemplate.self, ExerciseTemplate.self])
    }
}

struct RootView: View {
    @Environment(\.modelContext) private var context
    @AppStorage("appAppearance") private var appearanceRaw = AppAppearance.dark.rawValue
    @ObservedObject private var backup = BackupManager.shared
    /// Las pantallas esperan a que los datos de versiones anteriores estén al día.
    @State private var ready = false

    var body: some View {
        ZStack {
            if ready && !backup.isRestoring {
                tabs
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity).background(Theme.background)
            }
        }
        .preferredColorScheme((AppAppearance(rawValue: appearanceRaw) ?? .dark).colorScheme)
        .onAppear {
            guard !ready else { return }
            migrateManualRecords(context)
            RoutineLibrary.prepare(context)
            ready = true
        }
        .alert("Copia de seguridad", isPresented: Binding(get: { backup.restoreMessage != nil },
                                                          set: { if !$0 { backup.restoreMessage = nil } })) {
            Button("Aceptar") {}
        } message: {
            Text(backup.restoreMessage ?? "")
        }
    }

    private var tabs: some View {
        TabView {
            HomeView()
                .tabItem { Label("Sesión", systemImage: "dumbbell.fill") }
            CalendarTabView()
                .tabItem { Label("Calendario", systemImage: "calendar") }
            ProgressTabView()
                .tabItem { Label("Progreso", systemImage: "chart.line.uptrend.xyaxis") }
            SettingsView()
                .tabItem { Label("Configuración", systemImage: "gearshape") }
        }
    }
}