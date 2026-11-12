import Foundation
import SwiftData

@Model
final class Workout {
    var date: Date
    var routineRaw: String
    var finished: Bool
    @Relationship(deleteRule: .cascade, inverse: \SetEntry.workout)
    var sets: [SetEntry] = []

    init(date: Date = .now, routine: RoutineKind) {
        self.date = date
        self.routineRaw = routine.rawValue
        self.finished = false
    }

    var routine: RoutineKind { RoutineKind(rawValue: routineRaw) ?? .push }
}

@Model
final class SetEntry {
    var exercise: String
    var variant: String
    var weight: Double
    var reps: Int
    var timestamp: Date
    var workout: Workout?

    init(exercise: String, variant: String, weight: Double, reps: Int) {
        self.exercise = exercise
        self.variant = variant
        self.weight = weight
        self.reps = reps
        self.timestamp = .now
    }
}
