import OrganizerCore
import SwiftUI

/// Darstellung eines Termins: kompakt (Monat, ganztägig) oder als Block (Zeitleiste).
/// Ein Klick zeigt die Details in einem Popover.
struct EventChip: View {
    enum Style { case compact, block }

    @Environment(AppModel.self) private var model
    @Environment(\.undoManager) private var undoManager
    let event: CalendarEventInfo
    let style: Style
    @State private var showsDetails = false
    @State private var asksRecurringDelete = false

    var body: some View {
        let color = model.calendar.color(for: event.calendarID)

        Button {
            showsDetails = true
        } label: {
            switch style {
            case .compact: compact(color: color)
            case .block: block(color: color)
            }
        }
        .buttonStyle(.plain)
        .popover(isPresented: $showsDetails, arrowEdge: .trailing) {
            EventDetailView(event: event, createNote: {
                showsDetails = false
                model.createNote(for: event)
            }, delete: model.calendar.canModify(event) ? {
                showsDetails = false
                delete()
            } : nil, save: model.calendar.canModify(event) ? { fields, futureEvents in
                showsDetails = false
                model.updateEvent(event, to: fields, futureEvents: futureEvents, undoManager: undoManager)
            } : nil)
        }
        .contextMenu {
            Button("Notiz zum Termin anlegen …") { model.createNote(for: event) }
                .disabled(model.vault.state != .ready)
            Divider()
            Button("Löschen", role: .destructive, action: delete)
                .disabled(!model.calendar.canModify(event))
        }
        // Wie in Apple Kalender: Bei Serienterminen nachfragen.
        .confirmationDialog("Möchtest du nur diesen Termin oder alle zukünftigen Termine der Serie löschen?",
                            isPresented: $asksRecurringDelete) {
            Button("Nur diesen Termin löschen", role: .destructive) {
                model.deleteEvent(event, futureEvents: false, undoManager: undoManager)
            }
            Button("Alle zukünftigen löschen", role: .destructive) {
                model.deleteEvent(event, futureEvents: true, undoManager: undoManager)
            }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("„\(event.title)“ ist ein wiederholter Termin. Das lässt sich nicht rückgängig machen.")
        }
        .help(event.title)
        .accessibilityLabel(accessibilityText)
    }

    /// Einzeltermine werden sofort gelöscht (⌘Z stellt sie wieder her), Serien erst nach Rückfrage.
    private func delete() {
        if event.isRecurring {
            asksRecurringDelete = true
        } else {
            model.deleteEvent(event, undoManager: undoManager)
        }
    }

    @ViewBuilder
    private func compact(color: Color) -> some View {
        if event.isAllDay {
            Text(event.title)
                .font(.caption)
                .lineLimit(1)
                .padding(.horizontal, 6)
                .padding(.vertical, 1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(color.opacity(0.22), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
        } else {
            HStack(spacing: 4) {
                Circle().fill(color).frame(width: 6, height: 6)
                Text(event.title)
                    .lineLimit(1)
                Spacer(minLength: 2)
                Text(event.start, format: .dateTime.hour().minute())
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .font(.caption)
            .padding(.horizontal, 4)
            .contentShape(Rectangle())
        }
    }

    private func block(color: Color) -> some View {
        HStack(spacing: 0) {
            Rectangle().fill(color).frame(width: 3)
            VStack(alignment: .leading, spacing: 1) {
                Text(event.title)
                    .font(.caption.weight(.semibold))
                    .lineLimit(2)
                Text(event.start, format: .dateTime.hour().minute())
                    .font(.caption2)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                if let location = event.location {
                    Text(location)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 2)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(color.opacity(0.18))
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
    }

    private var accessibilityText: String {
        if event.isAllDay { return L("\(event.title), ganztägig") }
        return L("\(event.title), \(event.start.formatted(date: .omitted, time: .shortened)) bis \(event.end.formatted(date: .omitted, time: .shortened))")
    }
}

/// Details eines Termins im Popover.
struct EventDetailView: View {
    @Environment(AppModel.self) private var model
    let event: CalendarEventInfo
    let createNote: () -> Void
    /// `nil` bei schreibgeschützten Kalendern.
    var delete: (() -> Void)?
    /// Änderungen speichern (`futureEvents` bei Serien); `nil` bei schreibgeschützten Kalendern.
    var save: ((CalendarService.EventFields, Bool) -> Void)?

    @State private var draft: CalendarService.EventFields?
    @State private var asksRecurringSave = false

    var body: some View {
        if let draft = Binding($draft) {
            EventEditForm(fields: draft, isRecurring: event.isRecurring, cancel: { self.draft = nil }) {
                if event.isRecurring {
                    asksRecurringSave = true
                } else {
                    save?(draft.wrappedValue, false)
                }
            }
            .confirmationDialog("Möchtest du nur diesen Termin oder alle zukünftigen Termine der Serie ändern?",
                                isPresented: $asksRecurringSave) {
                Button("Nur diesen Termin") { save?(draft.wrappedValue, false) }
                Button("Alle zukünftigen") { save?(draft.wrappedValue, true) }
                Button("Abbrechen", role: .cancel) {}
            }
        } else {
            details
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(event.title)
                    .font(.title3.weight(.semibold))
                    .textSelection(.enabled)
                Text(timeText)
                    .foregroundStyle(.secondary)
            }

            if let calendar = model.calendar.calendar(withID: event.calendarID) {
                Label {
                    Text(calendar.title)
                } icon: {
                    Image(systemName: "circle.fill").foregroundStyle(calendar.color)
                }
            }
            if let location = event.location {
                Label(location, systemImage: "mappin.and.ellipse")
                    .textSelection(.enabled)
            }
            if let notes = event.notes {
                Text(notes)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(8)
                    .textSelection(.enabled)
            }

            Divider()

            HStack {
                Button("Notiz zum Termin anlegen …", systemImage: "note.text.badge.plus", action: createNote)
                    .disabled(model.vault.state != .ready)
                    .help("Legt eine Notiz an, die im Frontmatter auf diesen Termin verweist")
                Spacer()
                if save != nil {
                    Button {
                        draft = model.calendar.fields(of: event)
                    } label: {
                        Label("Bearbeiten", systemImage: "pencil")
                            .labelStyle(.iconOnly)
                    }
                    .buttonStyle(.borderless)
                    .keyboardShortcut("e", modifiers: [.command])
                    .help("Termin bearbeiten (⌘E)")
                    .accessibilityLabel("Termin bearbeiten")
                } else {
                    Image(systemName: "lock")
                        .foregroundStyle(.secondary)
                        .help("Dieser Kalender ist schreibgeschützt.")
                        .accessibilityLabel("Schreibgeschützt")
                }
                if let delete {
                    Button(role: .destructive, action: delete) {
                        Label("Löschen", systemImage: "trash")
                            .labelStyle(.iconOnly)
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.red)
                    .keyboardShortcut(.delete, modifiers: [])
                    .help("Termin löschen (⌫)")
                    .accessibilityLabel("Termin löschen")
                }
            }
        }
        .padding(16)
        .frame(width: 300, alignment: .leading)
    }

    private var timeText: String {
        if event.isAllDay {
            let last = Calendar.current.date(byAdding: .second, value: -1, to: event.end) ?? event.end
            if Calendar.current.isDate(event.start, inSameDayAs: last) {
                return event.start.formatted(date: .complete, time: .omitted) + L(", ganztägig")
            }
            return (event.start..<last).formatted(.interval.day().month(.wide).year())
        }
        return (event.start..<event.end).formatted(.interval.weekday(.wide).day().month(.wide).hour().minute())
    }
}

/// Formular zum Bearbeiten eines Termins (im Popover der Details).
struct EventEditForm: View {
    @Environment(AppModel.self) private var model
    @Binding var fields: CalendarService.EventFields
    let isRecurring: Bool
    let cancel: () -> Void
    let save: () -> Void

    private var isValid: Bool { fields.isAllDay ? fields.end >= fields.start : fields.end > fields.start }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Titel", text: $fields.title)
                .font(.title3.weight(.semibold))
                .textFieldStyle(.plain)
            Toggle("Ganztägig", isOn: Binding(
                get: { fields.isAllDay },
                set: { allDay in
                    let calendar = Calendar.current
                    fields.isAllDay = allDay
                    if allDay {
                        fields.start = calendar.startOfDay(for: fields.start)
                        fields.end = max(calendar.startOfDay(for: fields.end), fields.start)
                    } else {
                        // Ganztägig → 9–10 Uhr am ersten Tag.
                        fields.start = calendar.date(byAdding: .hour, value: 9, to: calendar.startOfDay(for: fields.start)) ?? fields.start
                        fields.end = fields.start.addingTimeInterval(3600)
                    }
                }
            ))
            let components: DatePickerComponents = fields.isAllDay ? .date : [.date, .hourAndMinute]
            DatePicker("Beginn", selection: Binding(
                get: { fields.start },
                set: { start in
                    // Dauer behalten, wie in Apple Kalender.
                    let duration = fields.end.timeIntervalSince(fields.start)
                    fields.start = start
                    fields.end = start.addingTimeInterval(max(duration, 0))
                }
            ), displayedComponents: components)
            DatePicker("Ende", selection: $fields.end, in: fields.start..., displayedComponents: components)
            Picker("Kalender", selection: $fields.calendarID) {
                ForEach(model.calendar.writableCalendars) { calendar in
                    Label {
                        Text(calendar.title)
                    } icon: {
                        Image(systemName: "circle.fill").foregroundStyle(calendar.color)
                    }
                    .tag(calendar.id)
                }
            }
            TextField("Ort", text: $fields.location)
            TextField("Notizen", text: $fields.notes, axis: .vertical)
                .lineLimit(2...6)
            if isRecurring {
                Label("Wiederholter Termin – beim Sichern fragt Organizer, ob nur dieser oder alle zukünftigen geändert werden.",
                      systemImage: "repeat")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            HStack {
                Spacer()
                Button("Abbrechen", action: cancel)
                    .keyboardShortcut(.cancelAction)
                Button("Sichern", action: save)
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .disabled(!isValid)
            }
        }
        .padding(16)
        .frame(width: 320, alignment: .leading)
    }
}
