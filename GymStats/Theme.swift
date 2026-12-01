import SwiftUI
import UIKit

enum AccentChoice: String, CaseIterable, Identifiable {
    case blue, orange, red, purple
    var id: String { rawValue }

    var label: String {
        switch self {
        case .blue: "Azul"
        case .orange: "Naranja"
        case .red: "Rojo"
        case .purple: "Morado"
        }
    }

    var color: Color {
        switch self {
        case .blue: Color(red: 0.25, green: 0.55, blue: 1.0)
        case .orange: Color(red: 1.0, green: 0.60, blue: 0.20)
        case .red: Color(red: 1.0, green: 0.30, blue: 0.35)
        case .purple: Color(red: 0.65, green: 0.42, blue: 1.0)
        }
    }
}

// Color de acento accesible desde cualquier vista
private struct AppAccentKey: EnvironmentKey {
    static let defaultValue: Color = .blue
}

extension EnvironmentValues {
    var appAccent: Color {
        get { self[AppAccentKey.self] }
        set { self[AppAccentKey.self] = newValue }
    }
}

enum BodySex: String, CaseIterable, Identifiable {
    case female, male, unspecified
    var id: String { rawValue }
    var label: String {
        switch self {
        case .female: "Mujer"
        case .male: "Hombre"
        case .unspecified: "Prefiero no decirlo"
        }
    }
}

enum AppAppearance: String, CaseIterable, Identifiable {
    case dark, light, system
    var id: String { rawValue }
    var label: String {
        switch self { case .dark: "Oscura"; case .light: "Clara"; case .system: "Sistema" }
    }
    var colorScheme: ColorScheme? {
        switch self {
        case .dark: .dark
        case .light: .light
        case .system: nil
        }
    }
}

enum Theme {
    static let card = Color(white: 0.12)

    static var background: some View {
        LinearGradient(
            colors: [Color(white: 0.11), Color(white: 0.02)],
            startPoint: .top, endPoint: .bottom
        )
        .ignoresSafeArea()
    }
}

extension View {
    func card() -> some View {
        self.padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

extension Calendar {
    /// Calendario gregoriano en español con la semana empezando en lunes.
    static let es: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.firstWeekday = 2
        c.locale = Locale(identifier: "es_ES")
        return c
    }()
}

func esDate(_ date: Date, _ style: Date.FormatStyle) -> String {
    date.formatted(style.locale(Locale(identifier: "es_ES")))
}

func formatWeight(_ w: Double) -> String {
    w.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(w)) : String(format: "%.1f", w)
}

func estimated1RM(_ weight: Double, _ reps: Int) -> Double {
    weight * (1 + Double(reps) / 30)
}

struct AvatarView: View {
    @AppStorage("profilePhoto") private var photoData: Data = Data()
    var size: CGFloat = 48

    var body: some View {
        Group {
            if !photoData.isEmpty, let ui = UIImage(data: photoData) {
                Image(uiImage: ui).resizable().scaledToFill()
            } else {
                Image(systemName: "person.crop.circle.fill")
                    .resizable().scaledToFit().foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }
}

extension UIImage {
    /// Recorte cuadrado centrado, redimensionado a `side` px.
    func squareThumbnail(side: CGFloat) -> UIImage {
        let minSide = min(size.width, size.height)
        let scale = side / minSide
        let newSize = CGSize(width: size.width * scale, height: size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format)
        return renderer.image { _ in
            draw(in: CGRect(x: (side - newSize.width) / 2, y: (side - newSize.height) / 2,
                            width: newSize.width, height: newSize.height))
        }
    }
}
