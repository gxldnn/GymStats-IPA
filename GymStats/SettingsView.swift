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

    @State private var showDurationControls = false
    @State private var showLeadControls = false
    @State private var durationManualText = "3"
    @State private var leadManualText = "0"
    @State private var pickerItem: PhotosPickerItem?

    private var durationSlider: Binding<Double> {
        Binding(
            get: { Double(min(30, max(1, restDuration / 60))) },
            set: { value in
                let minutes = min(30, max(1, Int(value.rounded())))
                restDuration = minutes * 60
                durationManualText = "\(minutes)"
                if noticeLead >= restDuration {
                    noticeLead = restDuration - 1
                    leadManualText = "\(noticeLead)"
                }
            }
        )
    }

    private var leadSlider: Binding<Double> {
        Binding(
            get: { Double(min(120, max(0, noticeLead))) },
            set: { value in
                let seconds = min(restDuration - 1, max(0, Int(value.rounded())))
                noticeLead = seconds
                leadManualText = "\(seconds)"
            }
        )
    }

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

                Section("Entrenamiento y datos") {
                    NavigationLink { BodyProfileView() } label: {
                        Label("Perfil (peso, altura, sexo)", systemImage: "figure.arms.open")
                    }
                    NavigationLink { RoutinesListView() } label: {
                        Label("Rutinas", systemImage: "list.bullet.rectangle")
                    }
                    NavigationLink { BackupView() } label: {
                        Label("Copia de seguridad", systemImage: "externaldrive")
                    }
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
                        DisclosureGroup(isExpanded: $showDurationControls) {
                            VStack(alignment: .leading, spacing: 12) {
                                Slider(value: durationSlider, in: 1...30, step: 1)
                                HStack {
                                    Text("1 min")
                                    Spacer()
                                    Text("30 min")
                                }
                                .font(.caption).foregroundStyle(.secondary)
                                Divider()
                                Text("Editar manualmente")
                                    .font(.subheadline.weight(.medium))
                                HStack {
                                    Text("Minutos")
                                    Spacer()
                                    TextField("Minutos", text: $durationManualText)
                                        .keyboardType(.numberPad)
                                        .multilineTextAlignment(.trailing)
                                        .frame(width: 90)
                                }
                            }
                            .padding(.vertical, 6)
                        } label: {
                            HStack {
                                Text("Tiempo de descanso")
                                Spacer()
                                Text("\(restDuration / 60) min")
                                    .foregroundStyle(.secondary)
                            }
                        }

                        DisclosureGroup(isExpanded: $showLeadControls) {
                            VStack(alignment: .leading, spacing: 12) {
                                Slider(value: leadSlider, in: 0...Double(min(120, max(1, restDuration - 1))), step: 1)
                                HStack {
                                    Text("0 s")
                                    Spacer()
                                    Text("\(min(120, max(1, restDuration - 1))) s")
                                }
                                .font(.caption).foregroundStyle(.secondary)
                                Divider()
                                Text("Editar manualmente")
                                    .font(.subheadline.weight(.medium))
                                HStack {
                                    Text("Segundos")
                                    Spacer()
                                    TextField("Segundos", text: $leadManualText)
                                        .keyboardType(.numberPad)
                                        .multilineTextAlignment(.trailing)
                                        .frame(width: 90)
                                }
                            }
                            .padding(.vertical, 6)
                        } label: {
                            HStack {
                                Text("Avisar con antelación")
                                Spacer()
                                Text("\(noticeLead) s")
                                    .foregroundStyle(.secondary)
                            }
                        }

                        Text("Al guardar una serie se programa una única notificación del sistema. También se muestra como banner si GymStats está abierta; no aparece ningún temporizador ni aviso dentro de la app.")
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
                durationManualText = "\(max(1, restDuration / 60))"
                leadManualText = "\(noticeLead)"
            }
            .onChange(of: durationManualText) { _, value in
                guard let minutes = Int(value), minutes > 0 else { return }
                restDuration = min(120, minutes) * 60
                if noticeLead >= restDuration {
                    noticeLead = restDuration - 1
                    leadManualText = "\(noticeLead)"
                }
            }
            .onChange(of: leadManualText) { _, value in
                guard let seconds = Int(value), seconds >= 0 else { return }
                noticeLead = min(seconds, max(0, restDuration - 1))
                if noticeLead != seconds { leadManualText = "\(noticeLead)" }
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
}
