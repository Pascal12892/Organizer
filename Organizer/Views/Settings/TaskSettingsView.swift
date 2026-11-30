import OrganizerCore
import SwiftUI

struct TaskSettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Form {
            Section {
                Picker("Neue Aufgaben speichern", selection: Binding(
                    get: { model.settings.settings.taskStorage },
                    set: { storage in model.settings.update { $0.taskStorage = storage } }
                )) {
                    ForEach(TaskStorage.allCases, id: \.self) { storage in
                        Text(storage.title).tag(storage)
                    }
                }
                .pickerStyle(.radioGroup)
            } header: {
                Text("Speicherort")
            } footer: {
                Text("Gilt für Aufgaben, die du in Organizer anlegst. Aufgaben, die schon in Notizen stehen, bleiben dort – Organizer sammelt alle Zeilen „- [ ] …“ aus dem ganzen Vault ein. Ohne Bereich landen neue Aufgaben immer in Tasks.md.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            RemindersSection()

            PlanningSection()

            Section("Format") {
                LabeledContent("Beispiel") {
                    Text("- [ ] Kapitel 2 schreiben ⏫ 📅 2026-11-20 #uni")
                        .font(.callout.monospaced())
                        .textSelection(.enabled)
                }
                Text("Kompatibel mit dem Obsidian-Plugin „Tasks“. Beim Abhaken ergänzt Organizer „✅ Datum“. Wiederholungen (🔁) werden angezeigt, aber nicht automatisch neu angelegt.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

/// Abgleich mit Apple Erinnerungen.
private struct RemindersSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let sync = model.reminders
        Section {
            Toggle("Mit Apple Erinnerungen abgleichen", isOn: Binding(
                get: { sync.isEnabled },
                set: { enabled in
                    if enabled { Task { await sync.enable() } } else { sync.disable() }
                }
            ))
            if sync.isEnabled {
                HStack {
                    status(sync.status)
                    Spacer()
                    Button("Jetzt abgleichen") { Task { await sync.syncNow() } }
                        .disabled(sync.status == .syncing || sync.status == .denied)
                }
                if sync.status == .denied {
                    Button("Systemeinstellungen öffnen") {
                        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Reminders")!)
                    }
                }
            }
        } header: {
            Text("Apple Erinnerungen")
        } footer: {
            Text("Offene Aufgaben mit Datum erscheinen in Listen „Organizer – Bereich“ – über iCloud auch auf dem iPhone. Abhaken, Titel oder Datum ändern in Erinnerungen wird in die Markdown-Zeile übernommen, neue Erinnerungen in diesen Listen landen in _Organizer/Tasks.md. Bei gleichzeitigen Änderungen gewinnt Markdown. Ausschalten lässt alles, wie es ist.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func status(_ status: RemindersSyncService.Status) -> some View {
        switch status {
        case .off:
            EmptyView()
        case .needsAccess:
            Label("Wartet auf Erlaubnis", systemImage: "hourglass").foregroundStyle(.secondary)
        case .denied:
            Label("Kein Zugriff auf Erinnerungen", systemImage: "exclamationmark.triangle.fill")
                .symbolRenderingMode(.multicolor)
        case .syncing:
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text("Gleiche ab …").foregroundStyle(.secondary)
            }
        case .synced(let date):
            if date == .distantPast {
                Text("Noch nicht abgeglichen").foregroundStyle(.secondary)
            } else {
                Label("\(model.reminders.linkCount) verknüpft · zuletzt \(date.formatted(date: .omitted, time: .shortened))",
                      systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.secondary)
            }
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .symbolRenderingMode(.multicolor)
                .lineLimit(3)
        }
    }
}

#Preview("Hell") {
    TaskSettingsView()
        .environment(PreviewData.model())
        .frame(width: 520, height: 400)
}

#Preview("Dunkel") {
    TaskSettingsView()
        .environment(PreviewData.model())
        .frame(width: 520, height: 400)
        .preferredColorScheme(.dark)
}

/// Arbeitszeit für „Tag planen“ und Länge einer Fokus-Sitzung.
private struct PlanningSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Section {
            LabeledContent("Arbeitszeit") {
                HStack(spacing: 6) {
                    DatePicker("Beginn", selection: time(\.workdayStartMinutes), displayedComponents: .hourAndMinute)
                    Text(verbatim: "–")
                    DatePicker("Ende", selection: time(\.workdayEndMinutes), displayedComponents: .hourAndMinute)
                }
                .labelsHidden()
            }
            Picker("Fokus-Sitzung", selection: Binding(
                get: { model.settings.settings.focusMinutes },
                set: { minutes in model.settings.update { $0.focusMinutes = minutes } }
            )) {
                ForEach(FocusService.choices, id: \.self) { minutes in
                    Text(L("\(minutes) Minuten")).tag(minutes)
                }
            }
        } header: {
            Text("Tag planen und Fokus")
        } footer: {
            Text("Die Arbeitszeit bestimmt, wie viel freie Zeit „Tag planen“ anzeigt. Fokuszeiten speichert Organizer in _Organizer/Fokus/.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    /// Minuten nach Mitternacht als Uhrzeit für den DatePicker.
    private func time(_ keyPath: WritableKeyPath<AppSettings, Int>) -> Binding<Date> {
        let calendar = Calendar.current
        let midnight = calendar.startOfDay(for: .now)
        return Binding {
            calendar.date(byAdding: .minute, value: model.settings.settings[keyPath: keyPath], to: midnight) ?? midnight
        } set: { date in
            let parts = calendar.dateComponents([.hour, .minute], from: date)
            model.settings.update { $0[keyPath: keyPath] = (parts.hour ?? 0) * 60 + (parts.minute ?? 0) }
        }
    }
}
