import Foundation

// MARK: - Contenido de la copia

struct BackupFile: Codable {
    /// Súbelo solo si un cambio impide leer copias antiguas. Los campos nuevos, mejor opcionales.
    static let currentVersion = 1

    var app = "GymStats"
    var version = BackupFile.currentVersion
    var createdAt: Date
    var workouts: [BackupWorkout]
    /// Series sin entreno asociado (no debería haber, pero no se pierden si las hay).
    var looseSets: [BackupSet]
    var records: [BackupRecord]
    var routines: [BackupRoutine]
    var settings: BackupSettings?

    var setCount: Int { workouts.reduce(0) { $0 + $1.sets.count } + looseSets.count }
}

struct BackupWorkout: Codable {
    var id: String
    var date: Date
    var finished: Bool
    var routineID: String
    var routineName: String
    var plan: [ExerciseDef]
    var sets: [BackupSet]
}

struct BackupSet: Codable {
    var id: String
    var exercise: String
    var variant: String
    var weight: Double
    var reps: Int
    var timestamp: Date
}

struct BackupRecord: Codable {
    var exercise: String
    var variant: String
    var weight: Double
    var reps: Int
    var date: Date
}

struct BackupRoutine: Codable {
    var id: String
    var name: String
    var position: Int
    var archived: Bool
    var schedule: String
    var updatedAt: Date
    var exercises: [BackupExercise]
}

struct BackupExercise: Codable {
    var id: String
    var def: ExerciseDef
    var position: Int
    var archived: Bool
}

/// Ajustes de la app. La foto de perfil queda fuera: pesa más que todo el historial.
struct BackupSettings: Codable {
    var startDate: Double?
    var userName: String?
    var accentChoice: String?
    var appAppearance: String?
    var restTimerEnabled: Bool?
    var restDuration: Int?
    var restNoticeLead: Int?
    var stagnationEnabled: Bool?
    var stagnationDays: Int?
}

// MARK: - Errores

enum BackupError: LocalizedError, Equatable {
    case notABackup, newerVersion, damaged, truncated, emptyClipboard, noFolder, folderEmpty, nothingToSave

    var errorDescription: String? {
        switch self {
        case .notABackup: "Eso no es una copia de GymStats."
        case .newerVersion: "Esta copia se creó con una versión más nueva de GymStats. Actualiza la app para poder leerla."
        case .damaged: "La copia está dañada: el contenido no coincide con el original. No se ha importado nada."
        case .truncated: "El texto de la copia está cortado. Cópialo entero, desde GYMSTATS1 hasta FIN. No se ha importado nada."
        case .emptyClipboard: "No hay texto copiado en el portapapeles."
        case .noFolder: "No se puede acceder a la carpeta de copias. Vuelve a elegirla."
        case .folderEmpty: "No hay ninguna copia de GymStats en esa carpeta."
        case .nothingToSave: "Todavía no hay entrenos que copiar."
        }
    }
}

// MARK: - Codificación

enum BackupCodec {
    private struct Header: Codable {
        var app: String
        var version: Int
    }

    static func encode(_ file: BackupFile) throws -> Data {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .secondsSince1970
        e.outputFormatting = [.sortedKeys]
        return try e.encode(file)
    }

    static func decode(_ data: Data) throws -> BackupFile {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .secondsSince1970
        guard let header = try? d.decode(Header.self, from: data), header.app == "GymStats" else {
            throw BackupError.notABackup
        }
        guard header.version <= BackupFile.currentVersion else { throw BackupError.newerVersion }
        do { return try d.decode(BackupFile.self, from: data) } catch { throw BackupError.damaged }
    }

    // MARK: Texto para copiar y pegar

    private static let prefix = "GYMSTATS1:"
    private static let suffix = ":FIN"

    /// JSON comprimido en Base64: "GYMSTATS1:<suma de comprobación>:<datos>:FIN".
    static func encodeText(_ file: BackupFile) throws -> String {
        let packed = try (encode(file) as NSData).compressed(using: .zlib) as Data
        return prefix + checksum(packed) + ":" + packed.base64EncodedString() + suffix
    }

    /// Acepta la cadena aunque lleve saltos de línea, espacios o texto alrededor (p. ej. una nota con título).
    /// También acepta el JSON tal cual.
    static func decodeText(_ text: String) throws -> BackupFile {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw BackupError.emptyClipboard }
        if trimmed.hasPrefix("{") { return try decode(Data(trimmed.utf8)) }

        guard let start = trimmed.range(of: prefix) else { throw BackupError.notABackup }
        let rest = trimmed[start.upperBound...].filter { !$0.isWhitespace }
        guard let end = rest.range(of: suffix) else { throw BackupError.truncated }
        let parts = rest[..<end.lowerBound].split(separator: ":")
        guard parts.count == 2,
              let packed = Data(base64Encoded: String(parts[1])),
              checksum(packed) == String(parts[0]),
              let json = try? (packed as NSData).decompressed(using: .zlib) as Data
        else { throw BackupError.damaged }
        return try decode(json)
    }

    /// CRC-32 en hexadecimal.
    static func checksum(_ data: Data) -> String {
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in data {
            crc ^= UInt32(byte)
            for _ in 0..<8 { crc = (crc >> 1) ^ (crc & 1 == 1 ? 0xEDB8_8320 : 0) }
        }
        let hex = String(~crc, radix: 16, uppercase: true)
        return String(repeating: "0", count: 8 - hex.count) + hex
    }

    // MARK: CSV

    /// Una fila por serie, con ";" y coma decimal para que Excel en español lo abra bien.
    static func csv(_ file: BackupFile) -> Data {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm"
        func cell(_ s: String) -> String { "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        func number(_ d: Double) -> String { String(format: "%.2f", d).replacingOccurrences(of: ".", with: ",") }

        let rows = file.workouts.flatMap { w in w.sets.map { (w.routineName, $0) } } + file.looseSets.map { ("", $0) }
        var lines = ["Fecha;Rutina;Ejercicio;Variante;Peso (kg);Reps;Volumen (kg)"]
        for (routine, s) in rows.sorted(by: { $0.1.timestamp < $1.1.timestamp }) {
            lines.append([f.string(from: s.timestamp), cell(routine), cell(s.exercise), cell(s.variant),
                          number(s.weight), String(s.reps), number(s.weight * Double(s.reps))].joined(separator: ";"))
        }
        return Data(("\u{FEFF}" + lines.joined(separator: "\r\n") + "\r\n").utf8)
    }
}

// MARK: - Nombres de archivo

enum BackupName {
    private nonisolated static func formatter() -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd-HHmm"
        return f
    }

    /// GymStats-2026-12-15-1830.json: el orden alfabético coincide con el cronológico.
    nonisolated static func make(_ date: Date, ext: String = "json") -> String {
        "GymStats-\(formatter().string(from: date)).\(ext)"
    }

    /// Fecha de una copia según su nombre; nil si el archivo no es una copia nuestra.
    nonisolated static func date(_ name: String) -> Date? {
        guard name.hasPrefix("GymStats-"), name.hasSuffix(".json") else { return nil }
        let middle = String(name.dropFirst("GymStats-".count).dropLast(".json".count))
        guard middle.count == 15 else { return nil }
        return formatter().date(from: middle)
    }

    /// Copias que sobran al conservar las `keep` más recientes. La de mayor tamaño se conserva siempre:
    /// si un día la app arranca vacía, las copias nuevas (casi vacías) no pueden expulsar a la buena.
    nonisolated static func surplus(_ items: [(name: String, size: Int)], keep: Int) -> [String] {
        let sorted = items.sorted { $0.name > $1.name }
        let biggest = sorted.max { $0.size < $1.size }?.name
        return sorted.dropFirst(keep).map(\.name).filter { $0 != biggest }
    }
}
