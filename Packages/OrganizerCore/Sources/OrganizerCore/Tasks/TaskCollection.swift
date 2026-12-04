import Foundation

/// Sammelt Aufgaben aus Notizen ein.
public enum TaskExtractor {
    /// Alle Checkbox-Zeilen außerhalb von Codeblöcken.
    public static func tasks(in note: Note) -> [TaskItem] {
        var result: [TaskItem] = []
        var inFence = false
        for (index, line) in note.body.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") { inFence.toggle(); continue }
            guard !inFence, trimmed.hasPrefix("-") || trimmed.hasPrefix("*") || trimmed.hasPrefix("+") || trimmed.first?.isNumber == true,
                  var task = TaskLine.parse(String(line), relativePath: note.relativePath, lineNumber: note.bodyStartLine + index)
            else { continue }
            task.area = note.area
            task.topic = note.topic
            task.noteTitle = note.title
            result.append(task)
        }
        return result
    }

    /// Ordnet Aufgaben ohne Bereich (z. B. aus der zentralen Tasks.md) über ihre Tags zu:
    /// `#uni` → Bereich „Uni“, `#data-science` → Thema „Data Science“.
    public static func assignAreasByTags(_ tasks: [TaskItem], topics: [Topic], areas: [String]) -> [TaskItem] {
        let areaByTag = Dictionary(areas.map { (NoteTemplate.tag(for: $0), $0) }, uniquingKeysWith: { first, _ in first })
        return tasks.map { task in
            guard task.area == nil else { return task }
            var task = task
            let tags = task.tags.map { $0.lowercased() }
            task.area = tags.lazy.compactMap { areaByTag[$0] }.first
            if let area = task.area {
                task.topic = topics.first { $0.area == area && tags.contains(NoteTemplate.tag(for: $0.name)) }?.name
            }
            return task
        }
    }
}

/// Ansichten der Aufgabenliste.
public enum TaskFilter: String, CaseIterable, Sendable, Hashable, Codable {
    case today, week, all, done

    public var title: String {
        switch self {
        case .today: "Heute"
        case .week: "Diese Woche"
        case .all: "Alle"
        case .done: "Erledigt"
        }
    }
}

/// Zeitraum für die Ansicht „Erledigt“ – bezogen auf das Erledigt-Datum (✅).
public enum DonePeriod: String, CaseIterable, Sendable, Hashable, Codable {
    case today, yesterday, thisWeek, lastWeek, thisMonth, lastMonth, thisYear, all

    /// Zeitraum als halboffenes Intervall; `nil` bei „Alle“.
    public func interval(now: Date = .now, calendar: Calendar = .current) -> DateInterval? {
        let startOfToday = calendar.startOfDay(for: now)
        func shifted(_ interval: DateInterval?, _ component: Calendar.Component) -> DateInterval? {
            guard let interval, let start = calendar.date(byAdding: component, value: -1, to: interval.start) else { return nil }
            return DateInterval(start: start, end: interval.start)
        }
        switch self {
        case .today: return calendar.dateInterval(of: .day, for: startOfToday)
        case .yesterday: return shifted(calendar.dateInterval(of: .day, for: startOfToday), .day)
        case .thisWeek: return calendar.dateInterval(of: .weekOfYear, for: now)
        case .lastWeek: return shifted(calendar.dateInterval(of: .weekOfYear, for: now), .weekOfYear)
        case .thisMonth: return calendar.dateInterval(of: .month, for: now)
        case .lastMonth: return shifted(calendar.dateInterval(of: .month, for: now), .month)
        case .thisYear: return calendar.dateInterval(of: .year, for: now)
        case .all: return nil
        }
    }
}

/// Spalten der Board-Ansicht. Verschieben zwischen Spalten ändert nur das Statuszeichen der Zeile.
public enum TaskBoardColumn: String, CaseIterable, Sendable, Hashable, Identifiable {
    case open, inProgress, done

    public var id: String { rawValue }

    /// Status, den eine Aufgabe beim Ablegen in dieser Spalte bekommt.
    public var status: TaskStatus {
        switch self {
        case .open: .open
        case .inProgress: .inProgress
        case .done: .done
        }
    }
}

public struct TaskSection: Identifiable, Sendable, Hashable {
    public let id: String
    public let title: String
    public let tasks: [TaskItem]
    public let isOverdue: Bool
}

public enum TaskGrouping {
    /// Reihenfolge innerhalb einer Gruppe: Datum, dann Priorität, dann Titel.
    static func sorted(_ tasks: [TaskItem]) -> [TaskItem] {
        tasks.sorted(by: precedes)
    }

    static func precedes(_ lhs: TaskItem, _ rhs: TaskItem) -> Bool {
        let l = lhs.relevantDate ?? .distantFuture, r = rhs.relevantDate ?? .distantFuture
        if l != r { return l < r }
        if lhs.priority != rhs.priority { return lhs.priority > rhs.priority }
        return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
    }

    public static func isOverdue(_ task: TaskItem, now: Date = .now, calendar: Calendar = .current) -> Bool {
        guard task.isOpen, let date = task.relevantDate else { return false }
        return date < calendar.startOfDay(for: now)
    }

    public static func isDueToday(_ task: TaskItem, now: Date = .now, calendar: Calendar = .current) -> Bool {
        guard task.isOpen, let date = task.relevantDate else { return false }
        return calendar.isDate(date, inSameDayAs: now)
    }

    public static func sections(_ tasks: [TaskItem], filter: TaskFilter, area: String? = nil, donePeriod: DonePeriod = .all,
                                now: Date = .now, calendar: Calendar = .current) -> [TaskSection] {
        let scoped = area.map { area in tasks.filter { $0.area == area } } ?? tasks
        let open = scoped.filter(\.isOpen)
        let overdue = sorted(open.filter { isOverdue($0, now: now, calendar: calendar) })
        let overdueSection = overdue.isEmpty ? [] : [TaskSection(id: "overdue", title: "Überfällig", tasks: overdue, isOverdue: true)]

        switch filter {
        case .today:
            let today = sorted(open.filter { isDueToday($0, now: now, calendar: calendar) })
            return overdueSection + (today.isEmpty ? [] : [TaskSection(id: "today", title: "Heute", tasks: today, isOverdue: false)])

        case .week:
            let days = CalendarMath.weekDays(containing: now, calendar: calendar).filter { $0 >= calendar.startOfDay(for: now) }
            let daySections = days.compactMap { day -> TaskSection? in
                let due = sorted(open.filter { $0.relevantDate.map { calendar.isDate($0, inSameDayAs: day) } ?? false })
                guard !due.isEmpty else { return nil }
                let title = calendar.isDateInToday(day) ? "Heute"
                    : calendar.isDateInTomorrow(day) ? "Morgen"
                    : day.formatted(.dateTime.weekday(.wide).day().month(.wide))
                return TaskSection(id: "day-\(Int(day.timeIntervalSinceReferenceDate))", title: title, tasks: due, isOverdue: false)
            }
            return overdueSection + daySections

        case .all:
            let byArea = Dictionary(grouping: open) { $0.area ?? "" }
            let areaNames = byArea.keys.filter { !$0.isEmpty }.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
            var sections = areaNames.map { TaskSection(id: "area-\($0)", title: $0, tasks: sorted(byArea[$0]!), isOverdue: false) }
            if let rest = byArea[""], !rest.isEmpty {
                sections.append(TaskSection(id: "area-none", title: "Ohne Bereich", tasks: sorted(rest), isOverdue: false))
            }
            return sections

        case .done:
            return doneSections(scoped, period: donePeriod, now: now, calendar: calendar)
        }
    }

    /// Höchstens so viele erledigte Aufgaben werden gezeigt (die neuesten).
    public static let doneLimit = 500

    /// Erledigte Aufgaben im Zeitraum, gruppiert nach Erledigt-Tag (neueste zuerst).
    /// Aufgaben ohne ✅-Datum erscheinen nur bei „Alle“, ganz unten.
    static func doneSections(_ tasks: [TaskItem], period: DonePeriod, now: Date, calendar: Calendar) -> [TaskSection] {
        let interval = period.interval(now: now, calendar: calendar)
        let done = tasks.filter { $0.status == .done || $0.status == .cancelled }
        let dated = done.filter { task in
            guard let date = task.doneDate else { return false }
            return interval.map { date >= $0.start && date < $0.end } ?? true
        }
        .sorted { ($0.doneDate!, $1.title) > ($1.doneDate!, $0.title) }
        .prefix(doneLimit)

        let byDay = Dictionary(grouping: dated) { calendar.startOfDay(for: $0.doneDate!) }
        let today = calendar.startOfDay(for: now)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today)
        var sections = byDay.keys.sorted(by: >).map { day -> TaskSection in
            let sameYear = calendar.isDate(day, equalTo: now, toGranularity: .year)
            let title = day == today ? "Heute"
                : day == yesterday ? "Gestern"
                : day.formatted(sameYear ? .dateTime.weekday(.wide).day().month(.wide) : .dateTime.weekday(.wide).day().month(.wide).year())
            return TaskSection(id: "done-\(Int(day.timeIntervalSinceReferenceDate))", title: title, tasks: byDay[day]!, isOverdue: false)
        }
        if period == .all, dated.count < doneLimit {
            let undated = done.filter { $0.doneDate == nil }
                .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
                .prefix(doneLimit - dated.count)
            if !undated.isEmpty {
                sections.append(TaskSection(id: "done-undated", title: "Ohne Datum", tasks: Array(undated), isOverdue: false))
            }
        }
        return sections
    }

    /// Erledigte Aufgaben im Board: nur die der letzten Tage, damit die Spalte überschaubar bleibt.
    public static let boardDoneDays = 7
    public static let boardDoneLimit = 100

    /// Aufgaben für das Board: offen, in Arbeit und kürzlich erledigt. Abgebrochene erscheinen nicht.
    public static func board(_ tasks: [TaskItem], area: String? = nil, now: Date = .now,
                             calendar: Calendar = .current) -> [TaskBoardColumn: [TaskItem]] {
        let scoped = area.map { area in tasks.filter { $0.area == area } } ?? tasks
        let today = calendar.startOfDay(for: now)
        let since = calendar.date(byAdding: .day, value: -(boardDoneDays - 1), to: today) ?? today
        let done = scoped
            .filter { $0.status == .done && ($0.doneDate.map { $0 >= since } ?? false) }
            .sorted { ($0.doneDate!, $1.title) > ($1.doneDate!, $0.title) }
            .prefix(boardDoneLimit)
        return [
            .open: sorted(scoped.filter { $0.status == .open }),
            .inProgress: sorted(scoped.filter { $0.status == .inProgress }),
            .done: Array(done),
        ]
    }

    /// Zahlen für die Seitenleiste.
    public static func counts(_ tasks: [TaskItem], now: Date = .now, calendar: Calendar = .current) -> (open: Int, dueToday: Int, overdue: Int) {
        let open = tasks.filter(\.isOpen)
        return (
            open.count,
            open.filter { isDueToday($0, now: now, calendar: calendar) }.count,
            open.filter { isOverdue($0, now: now, calendar: calendar) }.count
        )
    }
}
