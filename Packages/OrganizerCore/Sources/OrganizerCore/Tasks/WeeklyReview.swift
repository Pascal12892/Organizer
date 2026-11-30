import Foundation

/// Wochenrückblick: was erledigt wurde, was liegen geblieben ist und was als Nächstes ansteht.
/// Gespeichert wird er als normale Notiz `_Organizer/Rückblicke/2026-W49.md`.
public struct WeeklyReview: Sendable, Hashable {
    public struct AreaCount: Sendable, Hashable {
        public var area: String
        public var count: Int
    }

    public var week: DateInterval
    /// Erledigt in dieser Woche (✅-Datum), neueste zuerst.
    public var done: [TaskItem]
    public var doneByArea: [AreaCount]
    /// Offen und Datum vor dem Ende der Woche (aus Sicht von heute überfällig bzw. liegen geblieben).
    public var leftOpen: [TaskItem]
    /// In der Folgewoche fällig oder geplant.
    public var nextWeek: [TaskItem]
    /// Laufende Projekte ohne offene Aufgabe in ihren Meilensteinen.
    public var stalledProjects: [RoadmapProject]
    public var focusMinutes: Int
    /// Fokusminuten pro Wochentag (Index 0 = erster Tag der Woche).
    public var focusByDay: [Int]

    public static let folder = VaultLayout.organizerFolderName + "/Rückblicke"

    public static func make(tasks: [TaskItem], projects: [RoadmapProject], focus: [FocusEntry], week: DateInterval,
                            now: Date = .now, calendar: Calendar = .current) -> WeeklyReview {
        let done = tasks
            .filter { $0.status == .done && ($0.doneDate.map { week.start <= $0 && $0 < week.end } ?? false) }
            .sorted { ($0.doneDate!, $1.title) > ($1.doneDate!, $0.title) }

        var counts: [String: Int] = [:]
        for task in done { counts[task.area ?? "", default: 0] += 1 }
        let doneByArea = counts
            .map { AreaCount(area: $0.key, count: $0.value) }
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.area.localizedStandardCompare($1.area) == .orderedAscending }

        // Was bis zum Ende der Woche (bzw. bis heute, falls die Woche noch läuft) hätte passieren sollen.
        let today = calendar.startOfDay(for: now)
        let cutoff = min(week.end, max(today, week.start))
        let leftOpen = TaskGrouping.sorted(tasks.filter { task in
            guard task.isOpen, let date = task.relevantDate else { return false }
            return date < cutoff
        })

        let nextEnd = calendar.date(byAdding: .day, value: 7, to: week.end) ?? week.end
        let nextWeek = TaskGrouping.sorted(tasks.filter { task in
            guard task.isOpen, let date = task.relevantDate else { return false }
            return week.end <= date && date < nextEnd
        })

        let stalled = projects.filter { project in
            project.status != .done && !project.milestones.isEmpty
                && !project.milestones.contains { $0.status != .done && $0.tasks.contains(where: \.isOpen) }
        }

        let inWeek = focus.filter { week.start <= $0.start && $0.start < week.end }
        var byDay = Array(repeating: 0, count: 7)
        for entry in inWeek {
            let day = calendar.dateComponents([.day], from: week.start, to: calendar.startOfDay(for: entry.start)).day ?? 0
            if byDay.indices.contains(day) { byDay[day] += entry.minutes }
        }

        return WeeklyReview(
            week: week, done: done, doneByArea: doneByArea, leftOpen: leftOpen, nextWeek: nextWeek,
            stalledProjects: stalled, focusMinutes: inWeek.reduce(0) { $0 + $1.minutes }, focusByDay: byDay
        )
    }

    // MARK: - Datei

    /// ISO-Kalenderwoche wie `2026-W49`.
    public static func weekName(for date: Date, timeZone: TimeZone = .current) -> String {
        var iso = Calendar(identifier: .iso8601)
        iso.timeZone = timeZone
        let components = iso.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        return String(format: "%04d-W%02d", components.yearForWeekOfYear ?? 0, components.weekOfYear ?? 0)
    }

    public static func path(for week: DateInterval, timeZone: TimeZone = .current) -> String {
        // Mitte der Woche, damit ein Wochenbeginn am Sonntag die richtige ISO-Woche bekommt.
        folder + "/" + weekName(for: week.start.addingTimeInterval(3 * 86_400 + 43_200), timeZone: timeZone) + ".md"
    }

    /// Inhalt der Rückblick-Notiz: Frontmatter, Zahlen, Listen mit Links und die eigenen Gedanken.
    public func markdown(reflection: String, created: Date = .now, calendar: Calendar = .current) -> String {
        let timeZone = calendar.timeZone
        func day(_ date: Date) -> String { OrganizerDateFormat.string(from: date, includingTime: false, timeZone: timeZone) }
        func link(_ task: TaskItem) -> String {
            "[[" + FocusLog.noteTarget(forPath: task.relativePath) + "|" + task.noteTitle + "]]"
        }
        func item(_ task: TaskItem, date: Date?) -> String {
            let title = task.displayTitle.isEmpty ? "Ohne Titel" : task.displayTitle
            return "- " + title + (date.map { " (" + day($0) + ")" } ?? "") + " – " + link(task)
        }

        let lastDay = calendar.date(byAdding: .day, value: -1, to: week.end) ?? week.end
        var lines = [
            "---",
            "typ: wochenrückblick",
            "woche: " + Self.weekName(for: week.start.addingTimeInterval(3 * 86_400 + 43_200), timeZone: timeZone),
            "von: " + day(week.start),
            "bis: " + day(lastDay),
            "erstellt: " + OrganizerDateFormat.string(from: created, includingTime: true, timeZone: timeZone),
            "---",
            "",
            "# Wochenrückblick " + Self.weekName(for: week.start.addingTimeInterval(3 * 86_400 + 43_200), timeZone: timeZone),
            "",
            "- Erledigt: \(done.count)",
            "- Liegen geblieben: \(leftOpen.count)",
            "- Fokuszeit: " + Self.durationText(focusMinutes),
            "",
        ]

        let thoughts = reflection.trimmingCharacters(in: .whitespacesAndNewlines)
        if !thoughts.isEmpty {
            lines += ["## Gedanken", "", thoughts, ""]
        }
        if !done.isEmpty {
            lines += ["## Erledigt", ""]
            for entry in doneByArea {
                lines.append("### " + (entry.area.isEmpty ? "Ohne Bereich" : entry.area) + " (\(entry.count))")
                lines += done.filter { ($0.area ?? "") == entry.area }.map { item($0, date: $0.doneDate) }
                lines.append("")
            }
        }
        if !leftOpen.isEmpty {
            lines += ["## Liegen geblieben", ""] + leftOpen.map { item($0, date: $0.relevantDate) } + [""]
        }
        if !nextWeek.isEmpty {
            lines += ["## Nächste Woche", ""] + nextWeek.map { item($0, date: $0.relevantDate) } + [""]
        }
        if !stalledProjects.isEmpty {
            lines += ["## Projekte ohne nächsten Schritt", ""]
            lines += stalledProjects.map { "- [[" + FocusLog.noteTarget(forPath: $0.relativePath) + "|" + $0.title + "]]" }
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }

    /// `95` → `1 h 35 min`
    public static func durationText(_ minutes: Int) -> String {
        let hours = minutes / 60, rest = minutes % 60
        switch (hours, rest) {
        case (0, _): return "\(rest) min"
        case (_, 0): return "\(hours) h"
        default: return "\(hours) h \(rest) min"
        }
    }
}
