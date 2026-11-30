import OrganizerCore
import SwiftUI

/// Leiste unten im Fenster, solange eine Fokus-Sitzung läuft.
struct FocusBar: View {
    @Environment(AppModel.self) private var model
    @Environment(\.undoManager) private var undoManager

    var body: some View {
        let focus = model.focus
        if let session = focus.session {
            HStack(spacing: 12) {
                ProgressView(value: focus.progress)
                    .progressViewStyle(.circular)
                    .controlSize(.small)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Fokus")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(session.title)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Text(FocusService.clock(focus.remaining))
                    .font(.title3.monospacedDigit().weight(.semibold))
                    .contentTransition(.numericText(countsDown: true))
                    .accessibilityLabel(L("Noch \(FocusService.clock(focus.remaining))"))
                Button("+5 min") { focus.extend(byMinutes: 5) }
                    .help("Fokuszeit um 5 Minuten verlängern")
                Button("Erledigt", systemImage: "checkmark") { completeTask(session) }
                    .help("Aufgabe abhaken und Fokuszeit speichern")
                Button("Beenden", systemImage: "stop.fill") { focus.stop() }
                    .help("Jetzt beenden und die bisherige Zeit speichern")
            }
            .labelStyle(.titleAndIcon)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(.bar)
            .overlay(alignment: .top) { Divider() }
        }
    }

    private func completeTask(_ session: FocusService.Session) {
        let task = model.tasks.tasks.first { $0.relativePath == session.relativePath && $0.rawLine == session.rawLine }
            ?? model.tasks.tasks.first { $0.id == session.taskID }
        model.focus.stop()
        if let task, task.isOpen {
            model.tasks.setDone(task, true, undoManager: undoManager)
        }
    }
}

/// Untermenü „Fokus starten“ für eine Aufgabe (Kontextmenü, Tag planen).
struct FocusMenu: View {
    @Environment(AppModel.self) private var model
    let task: TaskItem

    var body: some View {
        if model.focus.isFocusing(on: task) {
            Button("Fokus beenden") { model.focus.stop() }
        } else if task.isOpen {
            Menu("Fokus starten") {
                let standard = model.settings.settings.focusMinutes
                Button(L("\(standard) Minuten")) { model.focus.start(task, minutes: standard) }
                Divider()
                ForEach(FocusService.choices.filter { $0 != standard }, id: \.self) { minutes in
                    Button(L("\(minutes) Minuten")) { model.focus.start(task, minutes: minutes) }
                }
            }
        }
    }
}

/// Kleiner Knopf zum Starten bzw. Anzeigen des Fokus direkt an einer Aufgabe.
struct FocusButton: View {
    @Environment(AppModel.self) private var model
    let task: TaskItem

    var body: some View {
        let focus = model.focus
        if focus.isFocusing(on: task) {
            Button {
                focus.stop()
            } label: {
                Label(FocusService.clock(focus.remaining), systemImage: "stop.circle.fill")
                    .monospacedDigit()
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.tint)
            .help("Fokus beenden und Zeit speichern")
        } else if task.isOpen {
            Button {
                focus.start(task, minutes: model.settings.settings.focusMinutes)
            } label: {
                Label("Fokus", systemImage: "timer")
                    .labelStyle(.iconOnly)
            }
            .buttonStyle(.borderless)
            .help(L("Fokus starten (\(model.settings.settings.focusMinutes) Minuten)"))
        }
    }
}

/// Fokus in der Menüleiste: Restzeit und Beenden.
struct MenuBarFocusSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let session = model.focus.session {
            HStack(spacing: 8) {
                Image(systemName: "timer")
                    .foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 0) {
                    Text(session.title).lineLimit(1)
                    Text(L("Noch \(FocusService.clock(model.focus.remaining))"))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Beenden") { model.focus.stop() }
            }
            Divider()
        }
    }
}
