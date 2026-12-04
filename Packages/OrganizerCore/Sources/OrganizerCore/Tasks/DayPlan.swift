import Foundation

/// Grundlage für „Tag planen“: welche Aufgaben für einen Tag infrage kommen und wie voll der Tag schon ist.
///
/// Die Planung ändert keine neuen Felder in den Aufgaben: „Für heute“ setzt wie im Menü „Fällig › Heute“
/// die Fälligkeit, Zeitblöcke landen wie im Kalender als Termine im Apple Kalender.
public struct DayPlan: Sendable, Hashable {
    /// Offene Aufgaben, deren Datum vor heute liegt.
    public var carryOver: [TaskItem]
    /// Offene Aufgaben, die am geplanten Tag fällig oder geplant sind.
    public var due: [TaskItem]
    /// Weitere Kandidaten: in Arbeit, hohe Priorität oder in den nächsten Tagen fällig.
    public var suggestions: [TaskItem]

    /// So viele Vorschläge werden höchstens gezeigt.
    public static let suggestionLimit = 12
    /// Aufgaben, die in so vielen Tagen nach dem geplanten Tag fällig sind, erscheinen als Vorschlag.
    public static let lookaheadDays = 3

    public init(carryOver: [TaskItem], due: [TaskItem], suggestions: [TaskItem]) {
        self.carryOver = carryOver
        self.due = due
        self.suggestions = suggestions
    }

    /// - Parameters:
    ///   - day: der Tag, der geplant wird (heute oder später).
    ///   - now: für „überfällig“ zählt immer der heutige Tag.
    public static func make(_ tasks: [TaskItem], for day: Date, area: String? = nil, now: Date = .now,
                            calendar: Calendar = .current) -> DayPlan {
        let scoped = area.map { area in tasks.filter { $0.area == area } } ?? tasks
        let open = scoped.filter(\.isOpen)
        let today = calendar.startOfDay(for: now)
        let planned = calendar.startOfDay(for: day)

        let carryOver = open.filter { ($0.relevantDate.map { $0 < today }) ?? false }
        let due = open.filter { task in
            guard let date = task.relevantDate, date >= today else { return false }
            return calendar.isDate(date, inSameDayAs: planned)
        }
        let taken = Set((carryOver + due).map(\.id))
        let horizon = calendar.date(byAdding: .day, value: lookaheadDays + 1, to: planned) ?? planned
        let suggestions = open.filter { task in
            guard !taken.contains(task.id) else { return false }
            if task.status == .inProgress || task.priority >= .high { return true }
            guard let date = task.relevantDate else { return false }
            return date >= today && date < horizon
        }
        .sorted { lhs, rhs in
            // In Arbeit zuerst, dann nach Datum und Priorität wie überall.
            if (lhs.status == .inProgress) != (rhs.status == .inProgress) { return lhs.status == .inProgress }
            return TaskGrouping.precedes(lhs, rhs)
        }

        return DayPlan(
            carryOver: TaskGrouping.sorted(carryOver),
            due: TaskGrouping.sorted(due),
            suggestions: Array(suggestions.prefix(suggestionLimit))
        )
    }

    /// Minuten, die am Tag innerhalb der Arbeitszeit schon mit Terminen belegt sind.
    /// Überschneidende Termine zählen nur einmal, ganztägige gar nicht.
    /// - Parameters:
    ///   - startMinutes: Beginn der Arbeitszeit in Minuten nach Mitternacht.
    ///   - endMinutes: Ende der Arbeitszeit in Minuten nach Mitternacht.
    public static func bookedMinutes(_ events: [CalendarEventInfo], on day: Date, startMinutes: Int, endMinutes: Int,
                                     calendar: Calendar = .current) -> Int {
        let midnight = calendar.startOfDay(for: day)
        guard endMinutes > startMinutes,
              let windowStart = calendar.date(byAdding: .minute, value: startMinutes, to: midnight),
              let windowEnd = calendar.date(byAdding: .minute, value: endMinutes, to: midnight) else { return 0 }

        let ranges = events
            .filter { !$0.isAllDay }
            .compactMap { event -> (Date, Date)? in
                let start = max(event.start, windowStart), end = min(event.end, windowEnd)
                return start < end ? (start, end) : nil
            }
            .sorted { $0.0 < $1.0 }

        var total: TimeInterval = 0
        var current: (Date, Date)?
        for range in ranges {
            if let open = current, range.0 <= open.1 {
                current = (open.0, max(open.1, range.1))
            } else {
                if let open = current { total += open.1.timeIntervalSince(open.0) }
                current = range
            }
        }
        if let open = current { total += open.1.timeIntervalSince(open.0) }
        return Int((total / 60).rounded())
    }

    /// Zeitblöcke, die Organizer für eine Aufgabe angelegt hat (Titel und Hinweis auf die Datei stimmen überein).
    public static func timeBlocks(for task: TaskItem, in events: [CalendarEventInfo]) -> [CalendarEventInfo] {
        let marker = task.relativePath
        let title = task.displayTitle
        return events.filter { event in
            !event.isAllDay && event.title == title && (event.notes?.contains(marker) ?? false)
        }
        .sorted { $0.start < $1.start }
    }
}
