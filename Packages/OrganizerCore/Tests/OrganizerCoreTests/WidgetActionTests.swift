import Foundation
import Testing
@testable import OrganizerCore

@Suite("Widget-Aktionen")
struct WidgetActionTests {
    @Test func queueKeepsNewActionsWhenRemoving() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "widget-actions-\(UUID()).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let queue = WidgetActionQueue(url: url)
        #expect(queue.load().isEmpty)
        let first = WidgetAction(kind: .completeTask(relativePath: "Uni/A.md", rawLine: "- [ ] Lesen"))
        let second = WidgetAction(kind: .setPrayer(prayer: "asr", day: "2026-12-02", done: true))
        try queue.append(first)
        let seen = queue.load()
        try queue.append(second)
        try queue.remove(Set(seen.map(\.id)))
        #expect(queue.load().map(\.id) == [second.id])
    }

    @Test func snapshotShowsClicksImmediately() throws {
        let snapshot = WidgetSnapshot(
            generated: .now,
            tasks: [
                .init(title: "Lesen", due: nil, isOverdue: false, area: nil, priority: 0, relativePath: "Uni/A.md", rawLine: "- [ ] Lesen"),
                .init(title: "Schreiben", due: nil, isOverdue: false, area: nil, priority: 0, relativePath: "Uni/A.md", rawLine: "- [ ] Schreiben"),
            ],
            openTaskCount: 2, events: [],
            prayers: [.init(prayer: "asr", title: "Asr", time: .now, isDone: false)], prayerDay: "2026-12-02"
        )
        let done = snapshot.applying(WidgetAction(kind: .completeTask(relativePath: "Uni/A.md", rawLine: "- [ ] Lesen")))
        #expect(done.tasks.map(\.title) == ["Schreiben"])
        let prayed = snapshot.applying(WidgetAction(kind: .setPrayer(prayer: "asr", day: "2026-12-02", done: true)))
        #expect(prayed.prayers?.first?.isDone == true)
        // Anderer Tag (Widget von gestern): nichts ändern.
        let stale = snapshot.applying(WidgetAction(kind: .setPrayer(prayer: "asr", day: "2026-12-01", done: true)))
        #expect(stale.prayers?.first?.isDone == false)

        // Alte Dateien ohne neue Felder lassen sich weiter lesen.
        let old = #"{"generated":"2026-12-02T10:00:00Z","tasks":[{"title":"A","isOverdue":false,"priority":0}],"openTaskCount":1,"events":[]}"#
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(WidgetSnapshot.self, from: Data(old.utf8))
        #expect(decoded.tasks.first?.relativePath == nil && decoded.prayers == nil)
    }
}

@Suite("Widget: neuer Gebetstag")
struct WidgetPrayerDayTests {
    @Test func switchesAtFajrNotMidnight() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        func at(_ d: Int, _ h: Int, _ m: Int = 0) -> Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: d, hour: h, minute: m))! }
        var settings = PrayerSettings.standard
        settings.isEnabled = true
        settings.latitude = 50.9375
        settings.longitude = 6.9603

        // Die App hat am 2. Dezember abends geschrieben; Isha ist noch offen.
        let day2 = PrayerCalculator.day(for: at(2, 12), settings: settings, calendar: calendar)
        let snapshot = WidgetSnapshot(
            generated: at(2, 22), tasks: [], openTaskCount: 0, events: [],
            prayers: Prayer.allCases.filter(\.isPrayer).map {
                .init(prayer: $0.rawValue, title: "T-" + $0.rawValue, time: day2.time($0)!, isDone: $0 != .isha)
            },
            prayerDay: "2026-12-02", prayerSettings: settings
        )
        // 0:30: noch derselbe Gebetstag – Isha bleibt offen und abhakbar.
        let night = snapshot.forPrayerDay(at: at(3, 0, 30), calendar: calendar)
        #expect(night.prayerDay == "2026-12-02")
        #expect(night.prayers?.filter(\.isDone).count == 4)

        // Nach Fajr: neuer Tag, neue Zeiten, alles offen, Titel bleiben.
        let fajr3 = try #require(PrayerCalculator.day(for: at(3, 12), settings: settings, calendar: calendar).time(.fajr))
        let morning = snapshot.forPrayerDay(at: fajr3.addingTimeInterval(60), calendar: calendar)
        #expect(morning.prayerDay == "2026-12-03")
        #expect(morning.prayers?.allSatisfy { !$0.isDone } == true)
        #expect(morning.prayers?.first?.time == fajr3)
        #expect(morning.prayers?.first?.title == "T-fajr")
        // Ein Haken am neuen Tag landet auch beim neuen Tag.
        let ticked = morning.applying(WidgetAction(kind: .setPrayer(prayer: "fajr", day: "2026-12-03", done: true)))
        #expect(ticked.prayers?.first?.isDone == true)
    }
}
