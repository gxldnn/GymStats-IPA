import Foundation

struct ExerciseDef: Identifiable, Hashable {
    let name: String
    var variants: [String] = []
    var id: String { name }
}

enum RoutineKind: String, CaseIterable {
    case push, pull

    var title: String {
        switch self {
        case .push: "Pecho y tríceps"
        case .pull: "Espalda y bíceps"
        }
    }

    var days: String {
        switch self {
        case .push: "Lunes y jueves"
        case .pull: "Martes y viernes"
        }
    }

    var exercises: [ExerciseDef] {
        switch self {
        case .push:
            [
                ExerciseDef(name: "Press inclinado", variants: ["Smith", "Peso libre"]),
                ExerciseDef(name: "Extensión de tríceps en polea"),
                ExerciseDef(name: "Elevación lateral", variants: ["Polea", "Mancuernas"]),
                ExerciseDef(name: "Fondos"),
                ExerciseDef(name: "Press plano guiado"),
                ExerciseDef(name: "Extensiones katana de tríceps"),
            ]
        case .pull:
            [
                ExerciseDef(name: "Jalón al pecho", variants: ["Jalón", "Dominadas"]),
                ExerciseDef(name: "Curl martillo"),
                ExerciseDef(name: "Remo en T", variants: ["Polea", "Máquina"]),
                ExerciseDef(name: "Curl en polea"),
                ExerciseDef(name: "Pullover"),
                ExerciseDef(name: "Curl banco Scott"),
            ]
        }
    }

    /// Lunes/jueves = push, martes/viernes = pull, resto descanso.
    static func forDate(_ date: Date) -> RoutineKind? {
        switch Calendar.current.component(.weekday, from: date) {
        case 2, 5: .push
        case 3, 6: .pull
        default: nil
        }
    }
}
