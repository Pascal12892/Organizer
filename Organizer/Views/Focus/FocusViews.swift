import OrganizerCore
import SwiftUI

/// Leiste unten im Fenster, solange ein Pomodoro-Zyklus läuft (außer in der Fokus-Ansicht selbst).
struct FocusBar: View {
    @Environment(AppModel.self) private var model
    @Environment(\.undoManager) private var undoManager

    var body: some View {
        let focus = model.focus
        if focus.isActive, model.sidebarSelection != .focus {
            HStack(spacing: 12) {
                Image(systemName: focus.session?.phase.isBreak == true || focus.waiting?.isBreak == true ? "cup.and.saucer" : "timer")
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text(phaseLine(focus))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(focus.cycleTask?.title ?? L("Fokus ohne Aufgabe"))
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                FocusControls(compact: true)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(.bar)
            .overlay(alignment: .top) { Divider() }
            .contentShape(Rectangle())
            .onTapGesture(count: 2) { model.sidebarSelection = .focus }
            .help("Doppelklick öffnet die Fokus-Ansicht")
        }
    }

    private func phaseLine(_ focus: FocusService) -> String {
        if let session = focus.session {
            let round = L("Runde \(min(focus.completedRounds + (session.phase == .focus ? 1 : 0), focus.plan.roundsUntilLongBreak)) von \(focus.plan.roundsUntilLongBreak)")
            return FocusService.phaseTitle(session.phase) + " · " + round + (focus.isPaused ? " · " + L("angehalten") : "")
        }
        if let next = focus.waiting { return L("Als Nächstes: \(FocusService.phaseTitle(next))") }
        return ""
    }
}

/// Restzeit und Knöpfe: Starten der wartenden Phase, Anhalten, Überspringen, +5 min, Erledigt, Beenden.
struct FocusControls: View {
    @Environment(AppModel.self) private var model
    @Environment(\.undoManager) private var undoManager
    var compact = false

    var body: some View {
        let focus = model.focus
        HStack(spacing: 8) {
            if let session = focus.session {
                if compact {
                    Text(FocusService.clock(focus.remaining))
                        .font(.title3.monospacedDigit().weight(.semibold))
                        .contentTransition(.numericText(countsDown: true))
                        .accessibilityLabel(L("Noch \(FocusService.clock(focus.remaining))"))
                }
                if focus.isPaused {
                    Button("Weiter", systemImage: "play.fill") { focus.resume() }
                } else {
                    Button("Anhalten", systemImage: "pause.fill") { focus.pause() }
                }
                Button("+5 min") { focus.extend(byMinutes: 5) }
                    .help("Um 5 Minuten verlängern")
                Button(session.phase.isBreak ? L("Pause beenden") : L("Überspringen"), systemImage: "forward.end.fill") {
                    focus.skip()
                }
                .help(session.phase.isBreak ? L("Pause beenden und weiterarbeiten") : L("Fokus-Runde jetzt beenden und zur Pause"))
                if session.phase == .focus, focus.cycleTask != nil {
                    Button("Erledigt", systemImage: "checkmark") { completeTask() }
                        .help("Aufgabe abhaken, Fokuszeit speichern und beenden")
                }
            } else if let next = focus.waiting {
                Button(next.isBreak ? L("Pause starten") : L("Nächste Runde starten"),
                       systemImage: next.isBreak ? "cup.and.saucer.fill" : "play.fill") {
                    focus.startWaiting()
                }
                .buttonStyle(.borderedProminent)
                if next.isBreak {
                    Button("Pause auslassen") { focus.skip() }
                }
            }
            Button("Beenden", systemImage: "stop.fill") { focus.stop() }
                .help("Zyklus beenden und die bisherige Fokuszeit speichern")
        }
        .labelStyle(.titleAndIcon)
    }

    private func completeTask() {
        let focus = model.focus
        let task = focus.cycleTask.flatMap { ref in
            model.tasks.tasks.first { $0.relativePath == ref.relativePath && $0.rawLine == ref.rawLine }
                ?? model.tasks.tasks.first { $0.id == ref.id }
        }
        focus.stop()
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
        if !model.isVisible(.focus) {
            EmptyView()
        } else if model.focus.isFocusing(on: task) {
            Button("Fokus beenden") { model.focus.stop() }
        } else if task.isOpen {
            Menu("Fokus starten") {
                let standard = model.focus.plan.minutes(for: .focus)
                Button(L("Pomodoro (\(standard) Minuten)")) { model.focus.start(task) }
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
        if !model.isVisible(.focus) {
            EmptyView()
        } else if focus.isFocusing(on: task) {
            Button {
                model.sidebarSelection = .focus
            } label: {
                Label(focus.session.map { _ in FocusService.clock(focus.remaining) } ?? L("Fokus"),
                      systemImage: focus.isPaused ? "pause.circle.fill" : "timer.circle.fill")
                    .monospacedDigit()
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.tint)
            .help("Fokus-Ansicht öffnen")
        } else if task.isOpen {
            Button {
                focus.start(task)
            } label: {
                Label("Fokus", systemImage: "timer")
                    .labelStyle(.iconOnly)
            }
            .buttonStyle(.borderless)
            .help(L("Pomodoro starten (\(focus.plan.minutes(for: .focus)) Minuten)"))
        }
    }
}

/// Fokus in der Menüleiste: Phase, Restzeit und die wichtigsten Knöpfe.
struct MenuBarFocusSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let focus = model.focus
        if focus.isActive {
            HStack(spacing: 8) {
                Image(systemName: focus.session?.phase.isBreak == true ? "cup.and.saucer" : "timer")
                    .foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 0) {
                    Text(focus.cycleTask?.title ?? L("Fokus")).lineLimit(1)
                    if let session = focus.session {
                        Text("\(FocusService.phaseTitle(session.phase)) · \(FocusService.clock(focus.remaining))")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    } else if let next = focus.waiting {
                        Text(L("Als Nächstes: \(FocusService.phaseTitle(next))"))
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if focus.session != nil {
                    Button(focus.isPaused ? L("Weiter") : L("Anhalten"),
                           systemImage: focus.isPaused ? "play.fill" : "pause.fill") {
                        focus.isPaused ? focus.resume() : focus.pause()
                    }
                    .labelStyle(.iconOnly)
                } else if focus.waiting != nil {
                    Button("Starten", systemImage: "play.fill") { focus.startWaiting() }
                        .labelStyle(.iconOnly)
                }
                Button("Beenden", systemImage: "stop.fill") { focus.stop() }
                    .labelStyle(.iconOnly)
            }
            .buttonStyle(.borderless)
            Divider()
        }
    }
}
