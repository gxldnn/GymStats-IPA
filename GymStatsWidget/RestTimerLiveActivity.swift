import ActivityKit
import WidgetKit
import SwiftUI

/// Vista de la Live Activity del descanso: pantalla bloqueada y Dynamic Island.
/// Este archivo va en el target de la extensión de widget (GymStatsWidget),
/// no en el target principal de la app.
struct RestTimerLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RestTimerAttributes.self) { context in
            lockScreen(context)
                .activityBackgroundTint(Color.black)
                .activitySystemActionForegroundColor(Color.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: "timer")
                        .foregroundStyle(accent(context))
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(timerInterval: Date()...context.state.endDate, countsDown: true)
                        .monospacedDigit()
                        .font(.title3.bold())
                        .foregroundStyle(.white)
                        .frame(width: 64)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    progressBar(context)
                        .padding(.top, 4)
                }
            } compactLeading: {
                Image(systemName: "timer").foregroundStyle(accent(context))
            } compactTrailing: {
                Text(timerInterval: Date()...context.state.endDate, countsDown: true)
                    .monospacedDigit()
                    .font(.caption2.bold())
                    .frame(width: 40)
            } minimal: {
                Image(systemName: "timer").foregroundStyle(accent(context))
            }
        }
    }

    private func accent(_ context: ActivityViewContext<RestTimerAttributes>) -> Color {
        Color(red: 0.25, green: 0.55, blue: 1.0)
    }

    private func lockScreen(_ context: ActivityViewContext<RestTimerAttributes>) -> some View {
        VStack(spacing: 14) {
            HStack {
                Label("Descanso", systemImage: "timer")
                    .font(.headline)
                    .foregroundStyle(.white)
                Spacer()
                Text(timerInterval: Date()...context.state.endDate, countsDown: true)
                    .monospacedDigit()
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
            }
            progressBar(context)
        }
        .padding(18)
    }

    /// Barra que avanza sola en tiempo real: ProgressView(timerInterval:) la anima iOS
    /// directamente hasta la fecha de fin, sin que la app tenga que actualizarla cada segundo.
    private func progressBar(_ context: ActivityViewContext<RestTimerAttributes>) -> some View {
        let start = context.state.endDate.addingTimeInterval(-Double(context.attributes.duration))
        return ProgressView(timerInterval: start...context.state.endDate, countsDown: true, label: { EmptyView() }, currentValueLabel: { EmptyView() })
            .progressViewStyle(.linear)
            .tint(accent(context))
            .frame(height: 10)
    }
}
