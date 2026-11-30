import OrganizerCore
import SwiftUI

/// „Tag planen“: links, was heute (oder morgen) ansteht, rechts der Tag im Kalender.
/// Aufgaben in die Zeitleiste ziehen legt Zeitblöcke an, „Für heute“ setzt die Fälligkeit.
struct DayPlanView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.undoManager) private var undoManager
    @State private var plansTomorrow = false

    private let calendar = Calendar.current

    private var day: Date {
        let today = calendar.startOfDay(for: .now)
        return plansTomorrow ? calendar.date(byAdding: .day, value: 1, to: today) ?? today : today
    }

    private var events: [CalendarEventInfo] {
        guard model.calendar.access == .fullAccess else { return [] }
        let interval = DateInterval(start: day, end: calendar.date(byAdding: .day, value: 1, to: day) ?? day)
        return model.calendar.events(in: interval, hiddenCalendarIDs: model.settings.settings.hiddenCalendarIDs)
    }

    var body: some View {
        let events = events
        let plan = DayPlan.make(model.tasks.tasks, for: day)
        HStack(spacing: 0) {
            taskColumn(plan, events: events)
                .frame(minWidth: 340, idealWidth: 420, maxWidth: 520)
            Divider()
            timeline(events)
                .frame(minWidth: 320, maxWidth: .infinity)
        }
        .navigationTitle("Tag planen")
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Tag", selection: $plansTomorrow) {
                    Text("Heute").tag(false)
                    Text("Morgen").tag(true)
                }
                .pickerStyle(.segmented)
                .fixedSize()
            }
            ToolbarItem {
                Picker("Zeitblock", selection: Binding(
                    get: { model.settings.settings.timeBlockMinutes },
                    set: { minutes in model.settings.update { $0.timeBlockMinutes = minutes } }
                )) {
                    ForEach([15, 30, 45, 60, 90, 120], id: \.self) { minutes in
                        Text(WeeklyReview.durationText(minutes)).tag(minutes)
                    }
                }
                .help("Länge eines Zeitblocks, wenn du eine Aufgabe in die Zeitleiste ziehst")
            }
        }
    }

    // MARK: - Aufgaben

    private func taskColumn(_ plan: DayPlan, events: [CalendarEventInfo]) -> some View {
        List {
            Section {
                CapacityView(day: day, events: events, open: plan.due.filter { DayPlan.timeBlocks(for: $0, in: events).isEmpty }.count)
                    .listRowSeparator(.hidden)
            }

            if model.vault.state != .ready {
                Text("Kein Vault geöffnet").foregroundStyle(.secondary)
            } else if plan.carryOver.isEmpty, plan.due.isEmpty, plan.suggestions.isEmpty {
                ContentUnavailableView("Nichts geplant", systemImage: "sun.max",
                                       description: Text("Für diesen Tag ist nichts fällig. Neue Aufgaben legst du mit ⌃⌥ Leertaste an."))
            }

            if !plan.carryOver.isEmpty {
                Section {
                    ForEach(plan.carryOver) { task in
                        PlanRow(task: task, events: events, action: moveAction(for: task))
                    }
                } header: {
                    HStack {
                        Text("Liegen geblieben")
                            .foregroundStyle(.red)
                        Spacer()
                        Button(plansTomorrow ? L("Alle auf morgen") : L("Alle auf heute")) {
                            moveAll(plan.carryOver)
                        }
                        .buttonStyle(.link)
                        .font(.callout)
                    }
                }
            }

            Section(plansTomorrow ? L("Morgen fällig") : L("Heute fällig")) {
                if plan.due.isEmpty {
                    Text("Noch nichts – übernimm Aufgaben aus den Vorschlägen.")
                        .foregroundStyle(.secondary)
                }
                ForEach(plan.due) { task in
                    PlanRow(task: task, events: events, action: nil)
                }
            }

            if !plan.suggestions.isEmpty {
                Section {
                    ForEach(plan.suggestions) { task in
                        PlanRow(task: task, events: events, action: moveAction(for: task))
                    }
                } header: {
                    Text("Vorschläge")
                } footer: {
                    Text("In Arbeit, hohe Priorität oder in den nächsten Tagen fällig.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .listStyle(.inset)
    }

    private func moveAction(for task: TaskItem) -> PlanRow.Action {
        PlanRow.Action(title: plansTomorrow ? L("Morgen") : L("Heute"),
                       help: plansTomorrow ? L("Fälligkeit auf morgen setzen") : L("Fälligkeit auf heute setzen")) {
            model.tasks.setDue(task, day, undoManager: undoManager)
        }
    }

    /// Alle auf einmal verschieben – ein Rückgängig für alle.
    private func moveAll(_ tasks: [TaskItem]) {
        undoManager?.beginUndoGrouping()
        for task in tasks { model.tasks.setDue(task, day, undoManager: undoManager) }
        undoManager?.endUndoGrouping()
        undoManager?.setActionName(L("Aufgaben verschieben"))
    }

    // MARK: - Kalender

    @ViewBuilder
    private func timeline(_ events: [CalendarEventInfo]) -> some View {
        switch model.calendar.access {
        case .fullAccess:
            CalendarTimeline(days: [day], events: events)
                .id(day)
        case .notDetermined:
            ContentUnavailableView {
                Label("Kalender", systemImage: "calendar")
            } description: {
                Text("Erlaube den Zugriff auf den Kalender, um Termine zu sehen und Aufgaben als Zeitblöcke einzuplanen.")
            } actions: {
                Button("Zugriff erlauben") { Task { await model.calendar.requestAccess() } }
            }
        default:
            ContentUnavailableView("Kein Zugriff auf den Kalender", systemImage: "calendar.badge.exclamationmark",
                                   description: Text("Systemeinstellungen › Datenschutz & Sicherheit › Kalender"))
        }
    }
}

/// Wie voll der Tag innerhalb der Arbeitszeit schon ist.
private struct CapacityView: View {
    @Environment(AppModel.self) private var model
    let day: Date
    let events: [CalendarEventInfo]
    /// Fällige Aufgaben ohne Zeitblock.
    let open: Int

    var body: some View {
        let settings = model.settings.settings
        let available = max(settings.workdayEndMinutes - settings.workdayStartMinutes, 0)
        let booked = DayPlan.bookedMinutes(events, on: day, startMinutes: settings.workdayStartMinutes,
                                           endMinutes: settings.workdayEndMinutes)
        let free = max(available - booked, 0)
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(day, format: .dateTime.weekday(.wide).day().month(.wide))
                    .font(.title2.weight(.semibold))
                Spacer()
                Text(L("Frei: \(WeeklyReview.durationText(free))"))
                    .font(.headline)
                    .foregroundStyle(free == 0 && available > 0 ? AnyShapeStyle(.orange) : AnyShapeStyle(.primary))
            }
            ProgressView(value: Double(min(booked, available)), total: Double(max(available, 1)))
                .tint(free == 0 ? .orange : .accentColor)
                .accessibilityLabel(L("Verplant"))
            HStack {
                Text(L("Verplant \(WeeklyReview.durationText(booked)) von \(WeeklyReview.durationText(available))"))
                Spacer()
                if open > 0 {
                    Text(open == 1 ? L("1 Aufgabe ohne Zeitblock") : L("\(open) Aufgaben ohne Zeitblock"))
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            Text("Ziehe Aufgaben in die Zeitleiste, um Zeit dafür zu blocken.")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 6)
    }
}

/// Aufgabe mit Zeitblöcken, Fokus-Knopf und optionaler Schnellaktion („Heute“).
private struct PlanRow: View {
    struct Action {
        let title: String
        let help: String
        let perform: () -> Void
    }

    @Environment(AppModel.self) private var model
    let task: TaskItem
    let events: [CalendarEventInfo]
    let action: Action?

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            TaskRow(task: task)
            let blocks = DayPlan.timeBlocks(for: task, in: events)
            if let first = blocks.first {
                Label(first.start.formatted(date: .omitted, time: .shortened), systemImage: "calendar.badge.clock")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .help(L("Zeitblock im Kalender"))
            }
            FocusButton(task: task)
            if let action {
                Button(action.title, action: action.perform)
                    .controlSize(.small)
                    .help(action.help)
            }
        }
    }
}
