import Foundation
import Testing
@testable import OrganizerCore

private let berlin = TimeZone(identifier: "Europe/Berlin")!
private var calendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = berlin
    calendar.firstWeekday = 2
    return calendar
}
private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
    calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
}
private func task(_ line: String, path: String = "Uni/Hausarbeit.md", number: Int = 0, area: String? = "Uni") -> TaskItem {
    var task = TaskLine.parse(line, relativePath: path, lineNumber: number, timeZone: berlin)!
    task.area = area
    task.noteTitle = (path as NSString).deletingPathExtension.split(separator: "/").last.map(String.init) ?? path
    return task
}

@Suite("Tag planen")
struct DayPlanTests {
    // Montag, 30. November 2026, 10 Uhr
    let now = date(2026, 11, 30, 10)

    @Test func sortsTasksIntoGroups() {
        let tasks = [
            task("- [ ] Alt 📅 2026-11-27", number: 1),
            task("- [ ] Heute 📅 2026-11-30", number: 2),
            task("- [/] Läuft schon", number: 3),
            task("- [ ] Wichtig ⏫", number: 4),
            task("- [ ] Übermorgen 📅 2026-12-02", number: 5),
            task("- [ ] Viel später 📅 2026-12-20", number: 6),
            task("- [ ] Irgendwann", number: 7),
            task("- [x] Fertig 📅 2026-11-30 ✅ 2026-11-30", number: 8),
        ]
        let plan = DayPlan.make(tasks, for: now, now: now, calendar: calendar)
        #expect(plan.carryOver.map(\.title) == ["Alt"])
        #expect(plan.due.map(\.title) == ["Heute"])
        #expect(plan.suggestions.map(\.title) == ["Läuft schon", "Übermorgen", "Wichtig"])
    }

    @Test func plansTomorrowWithoutLosingOverdue() {
        let tasks = [
            task("- [ ] Alt 📅 2026-11-27", number: 1),
            task("- [ ] Heute 📅 2026-11-30", number: 2),
            task("- [ ] Morgen 📅 2026-12-01", number: 3),
        ]
        let plan = DayPlan.make(tasks, for: date(2026, 12, 1), now: now, calendar: calendar)
        #expect(plan.carryOver.map(\.title) == ["Alt"])
        #expect(plan.due.map(\.title) == ["Morgen"])
        // Heute fällig bleibt als Vorschlag sichtbar.
        #expect(plan.suggestions.map(\.title) == ["Heute"])
    }

    @Test func filtersByArea() {
        let tasks = [
            task("- [ ] Uni 📅 2026-11-30", number: 1),
            task("- [ ] Arbeit 📅 2026-11-30", path: "Arbeit/Plan.md", number: 2, area: "Arbeit"),
        ]
        #expect(DayPlan.make(tasks, for: now, area: "Arbeit", now: now, calendar: calendar).due.map(\.title) == ["Arbeit"])
    }

    @Test func countsBookedMinutesInsideWorkdayOnce() {
        let day = date(2026, 11, 30)
        let events = [
            CalendarEventInfo(id: "1", title: "Früh", start: date(2026, 11, 30, 7), end: date(2026, 11, 30, 10), calendarID: "c"),
            CalendarEventInfo(id: "2", title: "Überlappt", start: date(2026, 11, 30, 9, 30), end: date(2026, 11, 30, 11), calendarID: "c"),
            CalendarEventInfo(id: "3", title: "Mittag", start: date(2026, 11, 30, 13), end: date(2026, 11, 30, 13, 45), calendarID: "c"),
            CalendarEventInfo(id: "4", title: "Ganztägig", start: day, end: date(2026, 12, 1), isAllDay: true, calendarID: "c"),
            CalendarEventInfo(id: "5", title: "Abend", start: date(2026, 11, 30, 19), end: date(2026, 11, 30, 20), calendarID: "c"),
        ]
        // Arbeitszeit 9–17: 9:00–11:00 (120) + 13:00–13:45 (45)
        #expect(DayPlan.bookedMinutes(events, on: day, startMinutes: 9 * 60, endMinutes: 17 * 60, calendar: calendar) == 165)
        #expect(DayPlan.bookedMinutes(events, on: day, startMinutes: 17 * 60, endMinutes: 9 * 60, calendar: calendar) == 0)
    }

    @Test func findsTimeBlocksOfTask() {
        let item = task("- [ ] Kapitel [[Gliederung|2]] schreiben 📅 2026-11-30")
        let events = [
            CalendarEventInfo(id: "1", title: "Kapitel 2 schreiben", start: date(2026, 11, 30, 14), end: date(2026, 11, 30, 15),
                              calendarID: "c", notes: "Aufgabe aus Organizer: Uni/Hausarbeit.md"),
            CalendarEventInfo(id: "2", title: "Kapitel 2 schreiben", start: date(2026, 11, 30, 9), end: date(2026, 11, 30, 10),
                              calendarID: "c", notes: nil),
        ]
        #expect(DayPlan.timeBlocks(for: item, in: events).map(\.id) == ["1"])
    }
}

@Suite("Fokus-Protokoll")
struct FocusLogTests {
    @Test func writesAndReadsEntries() {
        let entry = FocusEntry(start: date(2026, 11, 30, 9, 5), minutes: 25, title: "Kapitel · 2\nschreiben", noteTarget: "Uni/Hausarbeit")
        let line = FocusLog.line(for: entry, calendar: calendar)
        #expect(line == "- 2026-11-30 09:05 · 25 min · Kapitel – 2 schreiben · [[Uni/Hausarbeit]]")

        let content = FocusLog.header(for: entry.start, calendar: calendar) + line + "\n- 2026-11-30 14:00 · 50 min · Lesen\nEigene Notiz\n- kaputt"
        let entries = FocusLog.entries(in: content, calendar: calendar)
        #expect(entries.count == 2)
        #expect(entries[0] == FocusEntry(start: date(2026, 11, 30, 9, 5), minutes: 25, title: "Kapitel – 2 schreiben", noteTarget: "Uni/Hausarbeit"))
        #expect(entries[1] == FocusEntry(start: date(2026, 11, 30, 14), minutes: 50, title: "Lesen", noteTarget: nil))
    }

    @Test func monthFiles() {
        #expect(FocusLog.path(for: date(2026, 11, 30), calendar: calendar) == "_Organizer/Fokus/2026-11.md")
        let week = DateInterval(start: date(2026, 11, 30), end: date(2026, 12, 7))
        #expect(FocusLog.paths(covering: week, calendar: calendar) == ["_Organizer/Fokus/2026-11.md", "_Organizer/Fokus/2026-12.md"])
        #expect(FocusLog.noteTarget(forPath: "Uni/Hausarbeit.md") == "Uni/Hausarbeit")
    }
}

@Suite("Wochenrückblick")
struct WeeklyReviewTests {
    let week = DateInterval(start: date(2026, 11, 23), end: date(2026, 11, 30))
    let now = date(2026, 11, 30, 10)

    @Test func collectsWeek() {
        let tasks = [
            task("- [x] Fertig Uni ✅ 2026-11-25", number: 1),
            task("- [x] Fertig Arbeit ✅ 2026-11-24", path: "Arbeit/Plan.md", number: 2, area: "Arbeit"),
            task("- [x] Zu früh ✅ 2026-11-20", number: 3),
            task("- [ ] Liegen geblieben 📅 2026-11-26", number: 4),
            task("- [ ] Nächste Woche 📅 2026-12-03", number: 5),
            task("- [ ] Übernächste 📅 2026-12-10", number: 6),
            task("- [x] Fertig Uni 2 ✅ 2026-11-29", number: 7),
        ]
        let focus = [
            FocusEntry(start: date(2026, 11, 23, 9), minutes: 25, title: "A"),
            FocusEntry(start: date(2026, 11, 29, 9), minutes: 50, title: "B"),
            FocusEntry(start: date(2026, 11, 30, 9), minutes: 25, title: "Nächste Woche"),
        ]
        let review = WeeklyReview.make(tasks: tasks, projects: [], focus: focus, week: week, now: now, calendar: calendar)
        #expect(review.done.map(\.title) == ["Fertig Uni 2", "Fertig Uni", "Fertig Arbeit"])
        #expect(review.doneByArea == [.init(area: "Uni", count: 2), .init(area: "Arbeit", count: 1)])
        #expect(review.leftOpen.map(\.title) == ["Liegen geblieben"])
        #expect(review.nextWeek.map(\.title) == ["Nächste Woche"])
        #expect(review.focusMinutes == 75)
        #expect(review.focusByDay == [25, 0, 0, 0, 0, 0, 50])
    }

    @Test func findsStalledProjects() {
        let open = task("- [ ] Offen", number: 1)
        let closed = task("- [x] Zu", number: 2)
        func milestone(_ tasks: [TaskItem], status: MilestoneStatus = .active) -> Milestone {
            Milestone(relativePath: "p.md", title: "M", start: nil, end: nil, status: status, tasks: tasks, headingLine: 1)
        }
        func project(_ title: String, _ milestones: [Milestone], status: MilestoneStatus = .active) -> RoadmapProject {
            RoadmapProject(relativePath: title + ".md", title: title, area: nil, color: nil, start: nil, end: nil,
                           status: status, milestones: milestones)
        }
        let projects = [
            project("Läuft", [milestone([open])]),
            project("Steht", [milestone([closed])]),
            project("Fertig", [milestone([closed])], status: .done),
            project("Leer", []),
        ]
        let review = WeeklyReview.make(tasks: [], projects: projects, focus: [], week: week, now: now, calendar: calendar)
        #expect(review.stalledProjects.map(\.title) == ["Steht"])
    }

    @Test func fileNameAndMarkdown() {
        #expect(WeeklyReview.path(for: week, timeZone: berlin) == "_Organizer/Rückblicke/2026-W48.md")
        #expect(WeeklyReview.weekName(for: date(2027, 1, 1), timeZone: berlin) == "2026-W53")
        #expect(WeeklyReview.durationText(95) == "1 h 35 min")
        #expect(WeeklyReview.durationText(120) == "2 h")
        #expect(WeeklyReview.durationText(5) == "5 min")

        let tasks = [task("- [x] Fertig ✅ 2026-11-25", number: 1)]
        let review = WeeklyReview.make(tasks: tasks, projects: [], focus: [], week: week, now: now, calendar: calendar)
        let text = review.markdown(reflection: "  Gut gelaufen.  ", created: now, calendar: calendar)
        #expect(text.hasPrefix("---\ntyp: wochenrückblick\nwoche: 2026-W48\nvon: 2026-11-23\nbis: 2026-11-29\n"))
        #expect(text.contains("## Gedanken\n\nGut gelaufen.\n"))
        #expect(text.contains("### Uni (1)\n- Fertig (2026-11-25) – [[Uni/Hausarbeit|Hausarbeit]]"))
        #expect(!text.contains("## Liegen geblieben"))
    }
}

@Suite("Pomodoro")
struct PomodoroTests {
    @Test func cyclesThroughPhases() {
        let plan = PomodoroPlan.standard
        #expect(plan.phase(after: .focus, completedFocusRounds: 1) == .shortBreak)
        #expect(plan.phase(after: .focus, completedFocusRounds: 3) == .shortBreak)
        #expect(plan.phase(after: .focus, completedFocusRounds: 4) == .longBreak)
        #expect(plan.phase(after: .focus, completedFocusRounds: 8) == .longBreak)
        #expect(plan.phase(after: .shortBreak, completedFocusRounds: 1) == .focus)
        #expect(plan.phase(after: .longBreak, completedFocusRounds: 4) == .focus)
        #expect(plan.cycleMinutes == 4 * 25 + 3 * 5 + 15)
    }

    @Test func clampsBrokenValues() {
        let plan = PomodoroPlan(focusMinutes: 0, shortBreakMinutes: 500, longBreakMinutes: -3, roundsUntilLongBreak: 0,
                                autoStartBreaks: true, autoStartFocus: false)
        #expect(plan.minutes(for: .focus) == 1)
        #expect(plan.minutes(for: .shortBreak) == 60)
        #expect(plan.minutes(for: .longBreak) == 1)
        // Mindestens eine Runde: jede Fokus-Runde endet dann mit der langen Pause.
        #expect(plan.phase(after: .focus, completedFocusRounds: 1) == .longBreak)
        #expect(plan.startsAutomatically(.shortBreak))
        #expect(!plan.startsAutomatically(.focus))
    }

    @Test func decodesOldSettings() throws {
        let plan = try JSONDecoder().decode(PomodoroPlan.self, from: Data(#"{"focusMinutes": 50}"#.utf8))
        #expect(plan.focusMinutes == 50)
        #expect(plan.shortBreakMinutes == 5)
        #expect(plan.roundsUntilLongBreak == 4)
    }
}
