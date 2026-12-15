import Foundation

struct ExerciseDef: Identifiable, Hashable, Codable {
    var name: String
    var variants: [String] = []
    /// Variante que se selecciona siempre al abrir el ejercicio (si no, la primera).
    var defaultVariant: String? = nil
    /// Variantes en modo lastre: el peso que se desliza es el lastre añadido, no el peso total.
    /// Si el ejercicio no tiene variantes, se usa la cadena vacía para marcar el ejercicio entero.
    var weightedVariants: Set<String> = []
    /// Series objetivo para mostrar un contador (p. ej. "2/4"). 0 = sin objetivo, no se muestra.
    var targetSets: Int = 0
    var id: String { name }

    init(name: String, variants: [String] = [], defaultVariant: String? = nil,
        weightedVariants: Set<String> = [], targetSets: Int = 0) {
        self.name = name
        self.variants = variants
        self.defaultVariant = defaultVariant
        self.weightedVariants = weightedVariants
        self.targetSets = targetSets
    }

    /// Manual para que una copia de seguridad creada antes de añadir un campo se siga leyendo:
    /// la decodificación sintetizada por el compilador exige la clave si el tipo no es opcional.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        variants = try c.decodeIfPresent([String].self, forKey: .variants) ?? []
        defaultVariant = try c.decodeIfPresent(String.self, forKey: .defaultVariant)
        weightedVariants = try c.decodeIfPresent(Set<String>.self, forKey: .weightedVariants) ?? []
        targetSets = try c.decodeIfPresent(Int.self, forKey: .targetSets) ?? 0
    }

    /// Si esta variante (o el ejercicio sin variantes) se registra en modo lastre.
    func isWeighted(_ variant: String) -> Bool { weightedVariants.contains(variant) }

    static func encode(_ list: [ExerciseDef]) -> String {
        guard let data = try? JSONEncoder().encode(list) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    static func decode(_ raw: String) -> [ExerciseDef]? {
        raw.isEmpty ? nil : try? JSONDecoder().decode([ExerciseDef].self, from: Data(raw.utf8))
    }
}

/// Rutinas con las que arranca la app la primera vez, y referencia para los entrenos antiguos.
/// A partir de ahí se editan en Configuración → Rutinas (ver RoutineTemplate); este código no se toca.
enum RoutineKind: String, CaseIterable {
    case push, pull

    var title: String {
        switch self {
        case .push: "Pecho y tríceps"
        case .pull: "Espalda y bíceps"
        }
    }

    /// Numeración de Calendar: 1 = domingo, 2 = lunes…
    var weekdays: [Int] {
        switch self {
        case .push: [2, 5]
        case .pull: [3, 6]
        }
    }

    var exercises: [ExerciseDef] {
        switch self {
        case .push:
            [
                ExerciseDef(name: "Press inclinado", variants: ["Smith", "Peso libre"], defaultVariant: "Peso libre"),
                ExerciseDef(name: "Extensión de tríceps en polea"),
                ExerciseDef(name: "Elevación lateral"),
                ExerciseDef(name: "Fondos", weightedVariants: [""]),
                ExerciseDef(name: "Press plano guiado"),
                ExerciseDef(name: "Extensiones katana de tríceps"),
            ]
        case .pull:
            [
                ExerciseDef(name: "Jalón al pecho", variants: ["Jalón", "Dominadas"], defaultVariant: "Dominadas",
                           weightedVariants: ["Dominadas"]),
                ExerciseDef(name: "Curl martillo"),
                ExerciseDef(name: "Remo en T"),
                ExerciseDef(name: "Curl en polea"),
                ExerciseDef(name: "Pullover"),
                ExerciseDef(name: "Curl banco Scott"),
            ]
        }
    }
}
