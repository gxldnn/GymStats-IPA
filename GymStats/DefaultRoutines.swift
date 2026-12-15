import Foundation

/// Rutinas con las que se puebla la app al instalarla por primera vez (ver RoutineLibrary.seed).
/// A partir de ahí se editan en Configuración → Rutinas; este código no se vuelve a tocar en el
/// arranque, solo se usa una vez. No confundir con RoutineKind, que existe aparte para poder seguir
/// leyendo entrenos muy antiguos (ver RoutineLibrary.fillIdentifiers): cambiar esto no afecta a eso.
enum DefaultRoutines {
    struct Seed {
        var name: String
        /// Numeración de Calendar: 1 = domingo, 2 = lunes…
        var weekday: Int
        var exercises: [ExerciseDef]
    }

    static let all: [Seed] = [
        Seed(name: "Empuje", weekday: 2, exercises: [
            ExerciseDef(name: "Fondos inclinados hacia delante", weightedVariants: [""], targetSets: 3),
            ExerciseDef(name: "Press inclinado", targetSets: 3),
            ExerciseDef(name: "Elevaciones de hombro unilateral", targetSets: 3),
            ExerciseDef(name: "Press banca plano guiado", targetSets: 2),
            ExerciseDef(name: "Extensión katana", targetSets: 2),
            ExerciseDef(name: "Extensión de tríceps en polea", targetSets: 3),
        ]),
        Seed(name: "Tirón", weekday: 3, exercises: [
            ExerciseDef(name: "Dominadas", weightedVariants: [""], targetSets: 3),
            ExerciseDef(name: "Curl martillo", targetSets: 3),
            ExerciseDef(name: "Remo barra T", targetSets: 3),
            ExerciseDef(name: "Curl de bíceps en polea", targetSets: 3),
            ExerciseDef(name: "Pullover", targetSets: 2),
            ExerciseDef(name: "Curl predicador", targetSets: 2),
        ]),
        Seed(name: "Torso", weekday: 5, exercises: [
            ExerciseDef(name: "Press inclinado", targetSets: 3),
            ExerciseDef(name: "Dominadas", weightedVariants: [""], targetSets: 3),
            ExerciseDef(name: "Press plano", targetSets: 3),
            ExerciseDef(name: "Remo T", targetSets: 3),
            ExerciseDef(name: "Aperturas en peckdeck", targetSets: 2),
            ExerciseDef(name: "Remo alto", targetSets: 2),
            ExerciseDef(name: "Deadhang"),
        ]),
        Seed(name: "Brazo, hombro y antebrazo", weekday: 6, exercises: [
            ExerciseDef(name: "Curl en polea", targetSets: 4),
            ExerciseDef(name: "Extensión katana", targetSets: 4),
            ExerciseDef(name: "Curl martillo", targetSets: 4),
            ExerciseDef(name: "Extensión de tríceps en polea", targetSets: 4),
            ExerciseDef(name: "Elevaciones laterales", targetSets: 5),
            ExerciseDef(name: "Pájaros", targetSets: 3),
            ExerciseDef(name: "Extensión de muñeca", targetSets: 4),
            ExerciseDef(name: "Curl de muñeca", targetSets: 4),
        ]),
    ]
}
