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
        .modelContainer(for: [Workout.self, SetEntry.self])
    }
}

struct RootView: View {
    @AppStorage("appAppearance") private var appearanceRaw = AppAppearance.dark.rawValue
    var body: some View {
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
        .safeAreaInset(edge: .top, spacing: 0) { RestTimerBanner() }
        .preferredColorScheme((AppAppearance(rawValue: appearanceRaw) ?? .dark).colorScheme)
    }
}
