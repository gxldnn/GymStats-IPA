import ActivityKit
import Foundation

/// Datos de la Live Activity del descanso. Este archivo se comparte entre la app y la
/// extensión de widget: por eso vive en la carpeta Shared/, que ambos targets incluyen.
struct RestTimerAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        /// Momento en el que termina el descanso: con esto la Live Activity calcula la cuenta
        /// atrás ella sola, sin que la app tenga que enviar una actualización cada segundo.
        var endDate: Date
    }

    /// Duración total del descanso, para dibujar la barra de progreso respecto al total.
    var duration: Int
}
