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
