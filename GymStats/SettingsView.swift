import SwiftUI
import PhotosUI

struct SettingsView: View {
    @AppStorage("accentChoice") private var accentRaw = AccentChoice.blue.rawValue
    @AppStorage("profilePhoto") private var photoData: Data = Data()
    @AppStorage("userName") private var userName = ""
    @AppStorage("appAppearance") private var appearanceRaw = AppAppearance.dark.rawValue
    @AppStorage("restTimerEnabled") private var restEnabled = true
    @AppStorage("restDuration") private var restDuration = 180
    @AppStorage("restNoticeLead") private var noticeLead = 0
    @AppStorage("stagnationEnabled") private var stagnationEnabled = true
    @AppStorage("stagnationDays") private var stagnationDays = 28
    @State private var durationText = "180"
    @State private var leadText = "0"
    @State private var pickerItem: PhotosPickerItem?

    var body: some View {
        NavigationStack {
            Form {
                Section("Perfil") {
                    HStack(spacing: 16) {
                        AvatarView(size: 72)
                        VStack(alignment: .leading, spacing: 8) {
                            PhotosPicker(selection: $pickerItem, matching: .images) {
                                Text(photoData.isEmpty ? "Elegir foto" : "Cambiar foto")
                            }
                            if !photoData.isEmpty {
                                Button("Quitar foto", role: .destructive) { photoData = Data() }
                            }
                        }
                    }
                    TextField("Tu nombre", text: $userName)
                }

                Section("Apariencia") {
                    Picker("Tema", selection: $appearanceRaw) {
                        ForEach(AppAppearance.allCases) { option in
                            Text(option.label).tag(option.rawValue)
                        }
                    }
                    ForEach(AccentChoice.allCases) { choice in
                        Button {
                            accentRaw = choice.rawValue
                        } label: {
                            HStack {
                                Circle().fill(choice.color).frame(width: 24, height: 24)
                                Text(choice.label).foregroundStyle(.primary)
                                Spacer()
                                if accentRaw == choice.rawValue { Image(systemName: "checkmark") }
                            }
                        }
                    }
                }

                Section("Cronómetro de descanso") {
                    Toggle("Activar cronómetro automático", isOn: $restEnabled)
                    if restEnabled {
                        numericField("Tiempo de descanso (minutos)", text: $durationText, example: "3")
                        numericField("Avisar con antelación (segundos)", text: $leadText, example: "15")
                        Text("Se inicia únicamente al guardar una serie. Recibirás un solo aviso en el momento elegido; no habrá un segundo aviso al llegar a cero.")
                            .font(.footnote).foregroundStyle(.secondary)
                        Button("Permitir notificaciones") {
                            RestTimer.shared.requestNotificationPermission()
                        }
                    }
                }

                Section("Detección de estancamiento") {
                    Toggle("Activar detección", isOn: $stagnationEnabled)
                    if stagnationEnabled {
                        Stepper("Periodo sin mejora: \(stagnationDays) días",
                                value: $stagnationDays, in: 14...90, step: 7)
                        Text("El calendario señalará ejercicios con al menos tres sesiones registradas y sin superar su mejor peso durante este periodo.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }

                Section("Más opciones") {
                    Label("Próximamente podrás configurar más elementos de la app.", systemImage: "slider.horizontal.3")
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Configuración")
            .onAppear {
                durationText = "\(max(1, restDuration / 60))"
                leadText = "\(noticeLead)"
            }
            .onChange(of: durationText) { _, value in
                if let n = Int(value), n > 0 {
                    restDuration = min(n, 120) * 60
                    noticeLead = min(noticeLead, restDuration - 1)
                    leadText = "\(noticeLead)"
                }
            }
            .onChange(of: leadText) { _, value in
                if let n = Int(value), n >= 0 { noticeLead = min(n, max(0, restDuration - 1)) }
            }
            .onChange(of: restEnabled) { _, enabled in
                if !enabled { RestTimer.shared.cancel() }
            }
            .onChange(of: pickerItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let image = UIImage(data: data),
                       let jpeg = image.squareThumbnail(side: 512).jpegData(compressionQuality: 0.85) {
                        photoData = jpeg
                    }
                    pickerItem = nil
                }
            }
        }
    }

    private func numericField(_ title: String, text: Binding<String>, example: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField(example, text: text)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 90)
        }
    }
}
