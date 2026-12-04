import OrganizerCore
import SwiftUI

/// Einstellungen für die islamischen Gebetszeiten.
struct PrayerSettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var latitudeText = ""
    @State private var longitudeText = ""

    private var prayer: PrayerSettings { model.settings.settings.prayer }

    var body: some View {
        Form {
            Section {
                Toggle("Gebetszeiten anzeigen", isOn: binding(\.isEnabled))
            } footer: {
                Text("Organizer berechnet die Zeiten selbst aus Ort und Datum, ohne Internet. Den Ort bestimmt auf Wunsch der Ortungsdienst des Mac – er bleibt auf diesem Mac.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Section("Ort") {
                Picker("Ort bestimmen", selection: binding(\.usesCurrentLocation)) {
                    Text("Automatisch über den Ortungsdienst").tag(true)
                    Text("Stadt oder Koordinaten").tag(false)
                }
                .pickerStyle(.radioGroup)

                if prayer.usesCurrentLocation {
                    automaticLocation
                }

                Picker(prayer.usesCurrentLocation ? L("Ersatzweise Stadt wählen") : L("Stadt"), selection: Binding(
                    get: { PrayerCity.all.first { $0.name == prayer.locationName && $0.latitude == prayer.latitude }?.id ?? "" },
                    set: { id in
                        guard let city = PrayerCity.all.first(where: { $0.id == id }) else { return }
                        model.settings.update {
                            $0.prayer.usesCurrentLocation = false
                            $0.prayer.locationName = city.name
                            $0.prayer.latitude = city.latitude
                            $0.prayer.longitude = city.longitude
                        }
                        syncCoordinateFields()
                    }
                )) {
                    Text("Eigener Ort").tag("")
                    Divider()
                    ForEach(PrayerCity.all) { city in
                        Text(verbatim: city.name).tag(city.id)
                    }
                }

                if !prayer.usesCurrentLocation {
                    TextField("Name", text: binding(\.locationName), prompt: Text("z. B. Moschee in Köln-Ehrenfeld"))
                    HStack {
                        TextField("Breitengrad", text: $latitudeText, prompt: Text(verbatim: "50.9375"))
                            .onSubmit(commitCoordinates)
                        TextField("Längengrad", text: $longitudeText, prompt: Text(verbatim: "6.9603"))
                            .onSubmit(commitCoordinates)
                        Button("Übernehmen", action: commitCoordinates)
                    }
                }
                if prayer.isEnabled, !prayer.hasLocation {
                    Label(prayer.usesCurrentLocation
                          ? L("Noch kein Standort bekannt. Erlaube den Ortungsdienst oder wähle ersatzweise eine Stadt.")
                          : L("Wähle eine Stadt oder trag Breiten- und Längengrad ein (z. B. aus Apple Karten)."),
                          systemImage: "mappin.slash")
                        .foregroundStyle(.orange)
                        .font(.callout)
                }
            }

            Section {
                Picker("Methode", selection: binding(\.method)) {
                    ForEach(PrayerMethod.allCases) { method in
                        Text(method.localizedTitle).tag(method)
                    }
                }
                Picker("Asr", selection: binding(\.asr)) {
                    ForEach(AsrMethod.allCases, id: \.self) { asr in
                        Text(asr.localizedTitle).tag(asr)
                    }
                }
                Picker("Sommer (hohe Breiten)", selection: binding(\.highLatitudeRule)) {
                    ForEach(HighLatitudeRule.allCases, id: \.self) { rule in
                        Text(rule.localizedTitle).tag(rule)
                    }
                }
            } header: {
                Text("Berechnung")
            } footer: {
                Text("Nimm die Methode deiner Moschee. In Deutschland verbreitet: Diyanet oder Muslim World League. Im Sommer wird es hier nachts nicht dunkel genug für Fajr und Isha – dann gilt die gewählte Regel.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Section {
                ForEach(Prayer.allCases) { item in
                    Stepper(value: offsetBinding(item), in: -30...30) {
                        LabeledContent(item.localizedTitle) {
                            Text(offsetText(prayer.offsets[item] ?? 0))
                                .monospacedDigit()
                                .foregroundStyle((prayer.offsets[item] ?? 0) == 0 ? .secondary : .primary)
                        }
                    }
                }
            } header: {
                Text("Korrekturen")
            } footer: {
                Text("Minuten plus oder minus, falls der Kalender deiner Moschee leicht abweicht.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Section("Anzeige") {
                Toggle("Gebete abhaken", isOn: binding(\.tracksPrayers))
                    .help("Im Dashboard, in der Menüleiste und in der Mitteilung. Gespeichert nur auf diesem Mac, nicht im Vault.")
                Toggle("In der Zeitleiste von Kalender und „Tag planen“", isOn: binding(\.showsInDayPlan))
                Toggle("Mitteilung zu jeder Gebetszeit", isOn: Binding(
                    get: { prayer.notifies },
                    set: { value in
                        model.settings.update { $0.prayer.notifies = value }
                        if value {
                            Task {
                                _ = await model.notifications.requestAuthorization()
                                model.notifications.scheduleUpdate()
                            }
                        }
                    }
                ))
            }

            if let day = model.prayerDay(for: .now) {
                Section(L("Heute in \(prayer.locationName.isEmpty ? L("deinem Ort") : prayer.locationName)")) {
                    ForEach(Prayer.allCases) { item in
                        LabeledContent(item.localizedTitle) {
                            Text(day.time(item).map { $0.formatted(date: .omitted, time: .shortened) } ?? "–")
                                .monospacedDigit()
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onAppear(perform: syncCoordinateFields)
    }

    /// Stand des automatischen Orts: zuletzt bekannter Ort, Abfrage läuft oder Fehler.
    @ViewBuilder
    private var automaticLocation: some View {
        let location = model.location
        LabeledContent("Zuletzt bekannt") {
            VStack(alignment: .trailing, spacing: 2) {
                if prayer.hasLocation {
                    Text(prayer.locationName.isEmpty ? L("Aktueller Standort") : prayer.locationName)
                    Text(verbatim: String(format: "%.3f, %.3f", prayer.latitude, prayer.longitude))
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                    if let updated = prayer.locationUpdatedAt {
                        Text(L("bestimmt \(updated.formatted(.relative(presentation: .named)))"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Text("noch keiner").foregroundStyle(.secondary)
                }
            }
        }
        HStack {
            switch location.state {
            case .locating:
                ProgressView().controlSize(.small)
                Text("Standort wird bestimmt …").foregroundStyle(.secondary)
            case .failed(let message):
                Label(message, systemImage: "location.slash")
                    .foregroundStyle(.orange)
                    .font(.callout)
            case .idle:
                EmptyView()
            }
            Spacer()
            if location.isDenied {
                Button("Systemeinstellungen öffnen") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices") {
                        NSWorkspace.shared.open(url)
                    }
                }
            }
            Button("Jetzt bestimmen", systemImage: "location") { location.refreshIfNeeded(force: true) }
                .disabled(location.state == .locating)
        }
    }

    private func binding<Value>(_ keyPath: WritableKeyPath<PrayerSettings, Value>) -> Binding<Value> {
        Binding {
            model.settings.settings.prayer[keyPath: keyPath]
        } set: { value in
            model.settings.update { $0.prayer[keyPath: keyPath] = value }
        }
    }

    private func offsetBinding(_ prayer: Prayer) -> Binding<Int> {
        Binding {
            model.settings.settings.prayer.offsets[prayer] ?? 0
        } set: { value in
            model.settings.update { $0.prayer.offsets[prayer] = value == 0 ? nil : value }
        }
    }

    private func offsetText(_ minutes: Int) -> String {
        minutes == 0 ? L("keine") : (minutes > 0 ? "+" : "") + L("\(minutes) min")
    }

    private func syncCoordinateFields() {
        guard prayer.hasLocation else {
            latitudeText = ""
            longitudeText = ""
            return
        }
        latitudeText = String(format: "%.4f", prayer.latitude)
        longitudeText = String(format: "%.4f", prayer.longitude)
    }

    /// Koordinaten übernehmen; Komma und Punkt sind beide erlaubt.
    private func commitCoordinates() {
        func parse(_ text: String) -> Double? {
            Double(text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "."))
        }
        guard let lat = parse(latitudeText), let lng = parse(longitudeText),
              (-90...90).contains(lat), (-180...180).contains(lng) else {
            model.writeError = L("Breitengrad (−90 bis 90) und Längengrad (−180 bis 180) bitte als Zahlen eingeben, z. B. 50.9375 und 6.9603.")
            return
        }
        model.settings.update {
            $0.prayer.latitude = lat
            $0.prayer.longitude = lng
        }
        syncCoordinateFields()
    }
}
