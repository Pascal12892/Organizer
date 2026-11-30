import OrganizerCore
import SwiftUI

/// Eine Aufgabe – angelehnt an Erinnerungen: runde Checkbox, Titel, darunter Datum und Herkunft.
struct TaskRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.undoManager) private var undoManager
    let task: TaskItem
    var showsArea = true

    @State private var isCompleting = false
    @State private var showsDuePicker = false
    @State private var showsLinkPicker = false
    @State private var isEditingTitle = false
    @State private var draftTitle = ""
    @FocusState private var titleFocused: Bool

    private var isOverdue: Bool { TaskGrouping.isOverdue(task) }
    private var showsDone: Bool { !task.isOpen || isCompleting }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Button(action: toggle) {
                Image(systemName: showsDone ? "checkmark.circle.fill" : task.status == .inProgress ? "circle.lefthalf.filled" : "circle")
                    .font(.title3)
                    .foregroundStyle(showsDone ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.plain)
            .help(task.isOpen ? L("Als erledigt markieren") : L("Wieder öffnen"))
            .accessibilityLabel(task.isOpen ? L("Erledigen") : L("Wieder öffnen"))

            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    if task.priority > .none {
                        Text(String(repeating: "!", count: min(task.priority.rawValue, 3)))
                            .fontWeight(.bold)
                            .foregroundStyle(.orange)
                            .accessibilityLabel("Priorität \(task.priority.localizedTitle)")
                    }
                    if isEditingTitle {
                        TextField("Titel", text: $draftTitle)
                            .textFieldStyle(.plain)
                            .focused($titleFocused)
                            .onSubmit(commitTitle)
                            .onExitCommand { isEditingTitle = false }
                    } else {
                        Text(task.title.isEmpty ? L("Ohne Titel") : task.displayTitle)
                            .strikethrough(task.status == .cancelled)
                            .foregroundStyle(showsDone ? .secondary : .primary)
                            .onTapGesture(count: 2, perform: startEditing)
                    }
                }

                details
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
        .draggable(DragPayload.task(task.id)) {
            Label(task.displayTitle, systemImage: "checklist").padding(6)
        }
        .contextMenu {
            TaskMenuItems(task: task, chooseDate: { showsDuePicker = true }, chooseNote: { showsLinkPicker = true })
        }
        .sheet(isPresented: $showsLinkPicker) {
            NoteLinkPicker(task: task)
        }
        .popover(isPresented: $showsDuePicker, arrowEdge: .trailing) {
            DuePicker(initial: task.due) { model.tasks.setDue(task, $0, undoManager: undoManager) }
        }
        .swipeActions(edge: .leading) {
            Button(task.isOpen ? "Erledigt" : "Öffnen", systemImage: task.isOpen ? "checkmark" : "arrow.uturn.backward") {
                model.tasks.setDone(task, task.isOpen, undoManager: undoManager)
            }
            .tint(.green)
        }
        .swipeActions(edge: .trailing) {
            Button("Löschen", systemImage: "trash", role: .destructive) {
                model.tasks.delete(task, undoManager: undoManager)
            }
        }
        .onChange(of: titleFocused) { _, focused in
            if !focused, isEditingTitle { commitTitle() }
        }
    }

    private var details: some View {
        HStack(spacing: 10) {
            if let date = task.relevantDate {
                Button {
                    showsDuePicker = true
                } label: {
                    Label {
                        Text(Self.relativeDay(date))
                    } icon: {
                        Image(systemName: task.due == nil ? "clock" : "calendar")
                    }
                }
                .buttonStyle(.plain)
                .foregroundStyle(isOverdue ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                .help(task.due == nil ? L("Geplant – klicken zum Ändern") : L("Fällig – klicken zum Ändern"))
            }
            if task.recurrence != nil {
                Image(systemName: "repeat")
                    .help("Wiederholt sich: \(task.recurrence ?? "")")
                    .accessibilityLabel("Wiederholt sich")
            }
            Button {
                model.openNote(atPath: task.relativePath)
            } label: {
                Label(source, systemImage: "doc.text")
                    .lineLimit(1)
            }
            .buttonStyle(.link)
            .foregroundStyle(.secondary)
            .help("Notiz „\(task.noteTitle)“ öffnen")

            ForEach(task.links, id: \.self) { target in
                LinkedNoteButton(target: target)
            }

            if !task.tags.isEmpty {
                Text(task.tags.map { "#" + $0 }.joined(separator: " "))
                    .lineLimit(1)
            }
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .labelStyle(.titleAndIcon)
    }

    private var source: String {
        if showsArea, let area = task.area {
            return [area, task.topic, task.relativePath == TaskService.centralFile ? nil : task.noteTitle]
                .compactMap { $0 }.joined(separator: " › ")
        }
        return task.noteTitle
    }

    /// Kurz abhaken mit Animation, dann in die Datei schreiben – wie in Erinnerungen.
    private func toggle() {
        guard task.isOpen else {
            model.tasks.setDone(task, false, undoManager: undoManager)
            return
        }
        withAnimation(.snappy) { isCompleting = true }
        Task {
            try? await Task.sleep(for: .milliseconds(350))
            model.tasks.setDone(task, true, undoManager: undoManager)
        }
    }

    private func startEditing() {
        draftTitle = task.title
        isEditingTitle = true
        titleFocused = true
    }

    private func commitTitle() {
        isEditingTitle = false
        model.tasks.rename(task, to: draftTitle, undoManager: undoManager)
    }

    static func relativeDay(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return L("Heute") }
        if calendar.isDateInTomorrow(date) { return L("Morgen") }
        if calendar.isDateInYesterday(date) { return L("Gestern") }
        let sameYear = calendar.isDate(date, equalTo: .now, toGranularity: .year)
        return date.formatted(sameYear ? .dateTime.weekday(.abbreviated).day().month(.abbreviated)
                                       : .dateTime.day().month(.abbreviated).year())
    }
}

/// Kontextmenü einer Aufgabe – auch im Kalender verwendet.
struct TaskMenuItems: View {
    @Environment(AppModel.self) private var model
    @Environment(\.undoManager) private var undoManager
    let task: TaskItem
    /// Öffnet den Kalender zur Datumswahl (vom Aufrufer, weil ein Kontextmenü kein Popover zeigen kann).
    var chooseDate: (() -> Void)? = nil
    /// Öffnet die Auswahl einer Notiz zum Verlinken (aus demselben Grund vom Aufrufer).
    var chooseNote: (() -> Void)? = nil

    var body: some View {
        Button(task.isOpen ? L("Als erledigt markieren") : L("Wieder öffnen")) {
            model.tasks.setDone(task, task.isOpen, undoManager: undoManager)
        }
        FocusMenu(task: task)

        Menu("Fällig") {
            let calendar = Calendar.current
            let today = calendar.startOfDay(for: .now)
            Button("Heute") { setDue(today) }
            Button("Morgen") { setDue(calendar.date(byAdding: .day, value: 1, to: today)) }
            Button("Nächste Woche") {
                setDue(calendar.nextDate(after: today, matching: DateComponents(weekday: calendar.firstWeekday), matchingPolicy: .nextTime))
            }
            if let chooseDate {
                Button("Datum wählen …", action: chooseDate)
            }
            if task.due != nil {
                Divider()
                Button("Fälligkeit entfernen") { setDue(nil) }
            }
        }

        Picker("Status", selection: Binding(
            get: { task.status },
            set: { model.tasks.setStatus(task, $0, undoManager: undoManager) }
        )) {
            ForEach([TaskStatus.open, .inProgress, .done, .cancelled], id: \.self) { status in
                Text(status.localizedTitle).tag(status)
            }
        }

        Picker("Priorität", selection: Binding(
            get: { task.priority },
            set: { model.tasks.setPriority(task, $0, undoManager: undoManager) }
        )) {
            ForEach(TaskPriority.allCases.reversed(), id: \.self) { priority in
                Text(priority.localizedTitle).tag(priority)
            }
        }

        Picker("Wiederholen", selection: Binding(
            get: { task.recurrence ?? "" },
            set: { model.tasks.setRecurrence(task, $0.isEmpty ? nil : $0, undoManager: undoManager) }
        )) {
            Text("Nie").tag("")
            Divider()
            ForEach(RecurrenceChoice.all, id: \.rule) { choice in
                Text(choice.title).tag(choice.rule)
            }
            // Eigene Regeln aus Obsidian bleiben wählbar, damit der Picker sie anzeigt.
            if let rule = task.recurrence, !RecurrenceChoice.all.contains(where: { $0.rule == rule }) {
                Divider()
                Text(verbatim: rule).tag(rule)
            }
        }

        Divider()
        Menu("Verlinkte Notizen") {
            ForEach(task.links, id: \.self) { target in
                Button(L("„\(TaskLine.linkName(target))“ öffnen")) { model.openLinkedNote(target) }
            }
            if !task.links.isEmpty { Divider() }
            if let chooseNote {
                Button("Notiz verlinken …", action: chooseNote)
            }
            Button("Neue Notiz zur Aufgabe …") { model.createNote(for: task) }
            if !task.links.isEmpty {
                Divider()
                ForEach(task.links, id: \.self) { target in
                    Button(L("Verlinkung zu „\(TaskLine.linkName(target))“ entfernen")) {
                        model.tasks.removeLink(task, target: target, undoManager: undoManager)
                    }
                }
            }
        }

        Button("In Notiz zeigen") { model.openNote(atPath: task.relativePath) }
        if let note = model.vault.notes.first(where: { $0.relativePath == task.relativePath }) {
            Button("In Obsidian öffnen") { model.openInObsidian(note) }
        }
        Divider()
        Button("Löschen", role: .destructive) {
            model.tasks.delete(task, undoManager: undoManager)
        }
    }

    private func setDue(_ date: Date?) {
        model.tasks.setDue(task, date, undoManager: undoManager)
    }
}

/// Vorgaben für das Menü „Wiederholen“. Die Regel bleibt englisch, damit das Tasks-Plugin sie versteht.
struct RecurrenceChoice {
    let rule: String
    let title: String

    static let all: [RecurrenceChoice] = [
        .init(rule: "every day", title: L("Täglich")),
        .init(rule: "every weekday", title: L("An Werktagen")),
        .init(rule: "every week", title: L("Wöchentlich")),
        .init(rule: "every 2 weeks", title: L("Alle zwei Wochen")),
        .init(rule: "every month", title: L("Monatlich")),
        .init(rule: "every year", title: L("Jährlich")),
    ]
}

/// Verlinkte Notiz unter einer Aufgabe. Klick öffnet sie; fehlt sie im Vault, wird sie durchgestrichen.
private struct LinkedNoteButton: View {
    @Environment(AppModel.self) private var model
    let target: String

    var body: some View {
        let exists = WikiLinks.resolve(target, in: model.vault.notes) != nil
        let name = TaskLine.linkName(target)
        Button {
            model.openLinkedNote(target)
        } label: {
            Label(name, systemImage: "link")
                .lineLimit(1)
                .strikethrough(!exists)
        }
        .buttonStyle(.link)
        .foregroundStyle(.secondary)
        .help(exists ? L("Verlinkte Notiz „\(name)“ öffnen") : L("Die Notiz „\(name)“ gibt es nicht im Vault"))
        .accessibilityLabel(L("Verlinkte Notiz \(name)"))
    }
}
