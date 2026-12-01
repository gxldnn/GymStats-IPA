import SwiftUI

// MARK: - Perfil corporal

/// Peso corporal, altura y sexo. El peso se usa para sumarlo al lastre en ejercicios
/// como dominadas o fondos (ver RoutineEditorView y ExerciseView).
@MainActor
enum BodyProfile {
    @AppStorage("bodyWeight") private static var storedWeight: Double = 0
    @AppStorage("bodyHeight") private static var storedHeight: Double = 0
    @AppStorage("bodySex") private static var storedSex = BodySex.unspecified.rawValue

    /// nil si el usuario no lo ha rellenado todavía.
    static var weight: Double? {
        get { storedWeight > 0 ? storedWeight : nil }
        set { storedWeight = newValue ?? 0 }
    }

    static var height: Double? {
        get { storedHeight > 0 ? storedHeight : nil }
        set { storedHeight = newValue ?? 0 }
    }

    static var sex: BodySex {
        get { BodySex(rawValue: storedSex) ?? .unspecified }
        set { storedSex = newValue.rawValue }
    }
}

struct BodyProfileView: View {
    @AppStorage("bodyWeight") private var weight: Double = 0
    @AppStorage("bodyHeight") private var height: Double = 0
    @AppStorage("bodySex") private var sexRaw = BodySex.unspecified.rawValue

    @State private var weightText = ""
    @State private var heightText = ""
    @FocusState private var fieldFocused: Bool

    var body: some View {
        Form {
            Section {
                HStack {
                    Text("Peso corporal")
                    Spacer()
                    TextField("p. ej. 78", text: $weightText)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .focused($fieldFocused)
                        .frame(width: 90)
                    Text("kg").foregroundStyle(.secondary)
                }
                HStack {
                    Text("Altura")
                    Spacer()
                    TextField("p. ej. 178", text: $heightText)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .focused($fieldFocused)
                        .frame(width: 90)
                    Text("cm").foregroundStyle(.secondary)
                }
                Picker("Sexo", selection: $sexRaw) {
                    ForEach(BodySex.allCases) { Text($0.label).tag($0.rawValue) }
                }
            } footer: {
                Text("El peso corporal se usa en los ejercicios marcados como lastre (por ejemplo, dominadas o fondos): al registrar una serie, se suma al lastre para calcular el peso total, el volumen y los récords. Nada de esto se comparte ni sale de tu dispositivo.")
            }
        }
        .navigationTitle("Perfil")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            weightText = weight > 0 ? formatWeight(weight) : ""
            heightText = height > 0 ? formatWeight(height) : ""
        }
        .onChange(of: weightText) { _, v in weight = max(0, parse(v)) }
        .onChange(of: heightText) { _, v in height = max(0, parse(v)) }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("Listo") { fieldFocused = false } }
        }
    }

    private func parse(_ text: String) -> Double {
        Double(text.replacingOccurrences(of: ",", with: ".")) ?? 0
    }
}
