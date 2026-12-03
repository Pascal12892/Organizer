import AppIntents
import OrganizerCore
import SwiftUI
import WidgetKit

// MARK: - Aktionen

/// Hakt eine Aufgabe im Widget ab. Das Widget legt die Aktion nur ab – Organizer schreibt sie in den Vault.
struct CompleteTaskIntent: AppIntent {
    static let title: LocalizedStringResource = "Aufgabe abhaken"
    static let isDiscoverable = false

    @Parameter(title: "Datei") var relativePath: String
    @Parameter(title: "Zeile") var rawLine: String

    init() {}

    init(relativePath: String, rawLine: String) {
        self.relativePath = relativePath
        self.rawLine = rawLine
    }

    func perform() async throws -> some IntentResult {
        try WidgetIntentStore.record(.completeTask(relativePath: relativePath, rawLine: rawLine))
        return .result()
    }
}

/// Hakt ein Gebet ab bzw. nimmt den Haken zurück.
struct SetPrayerIntent: AppIntent {
    static let title: LocalizedStringResource = "Gebet abhaken"
    static let isDiscoverable = false

    @Parameter(title: "Gebet") var prayer: String
    @Parameter(title: "Tag") var day: String
    @Parameter(title: "Verrichtet") var done: Bool

    init() {}

    init(prayer: String, day: String, done: Bool) {
        self.prayer = prayer
        self.day = day
        self.done = done
    }

    func perform() async throws -> some IntentResult {
        try WidgetIntentStore.record(.setPrayer(prayer: prayer, day: day, done: done))
        return .result()
    }
}

enum WidgetIntentStore {
    /// Aktion in die Warteschlange legen und das Widget sofort mit dem neuen Stand zeigen.
    static func record(_ kind: WidgetAction.Kind) throws {
        guard let queue = WidgetActionQueue.shared else { return }
        let action = WidgetAction(kind: kind)
        try queue.append(action)
        if let snapshot = WidgetSnapshot.load() {
            try snapshot.forPrayerDay(at: .now).applying(action).save()
        }
    }
}

// MARK: - Widget

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "de.pascallupo.Organizer.today", provider: SnapshotProvider()) { entry in
            TodayWidgetView(entry: entry)
                .containerBackground(.background, for: .widget)
                .widgetURL(URL(string: "organizer://dashboard"))
        }
        .configurationDisplayName("Heute")
        .description("Aufgaben von heute und die Gebete – direkt im Widget abhaken.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct TodayWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SnapshotEntry

    var body: some View {
        // Gebetstag von Fajr bis Fajr: nach Fajr rechnet das Widget den neuen Tag selbst.
        if let snapshot = entry.snapshot?.forPrayerDay(at: entry.date) {
            switch family {
            case .systemSmall:
                if let prayers = snapshot.prayers, !prayers.isEmpty {
                    PrayerColumn(prayers: prayers, day: snapshot.prayerDay ?? "", now: entry.date, compact: true)
                } else {
                    TaskColumn(tasks: snapshot.tasks, limit: 4, compact: true)
                }
            case .systemMedium:
                HStack(alignment: .top, spacing: 14) {
                    TaskColumn(tasks: snapshot.tasks, limit: 5, compact: false)
                    if let prayers = snapshot.prayers, !prayers.isEmpty {
                        Divider()
                        PrayerColumn(prayers: prayers, day: snapshot.prayerDay ?? "", now: entry.date, compact: false)
                            .frame(width: 118)
                    }
                }
            default:
                VStack(alignment: .leading, spacing: 10) {
                    TaskColumn(tasks: snapshot.tasks, limit: 9, compact: false)
                    if let prayers = snapshot.prayers, !prayers.isEmpty {
                        Divider()
                        PrayerRow(prayers: prayers, day: snapshot.prayerDay ?? "", now: entry.date)
                    }
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Label("Heute", systemImage: "sun.max").font(.headline).foregroundStyle(.tint)
                Spacer()
                Text("Öffne Organizer, um deine Aufgaben und Gebete hier zu sehen.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
            }
        }
    }
}

/// Aufgaben mit runden Knöpfen zum Abhaken.
private struct TaskColumn: View {
    let tasks: [WidgetSnapshot.TaskEntry]
    let limit: Int
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 4 : 6) {
            HStack(alignment: .firstTextBaseline) {
                Label("Heute", systemImage: "checklist")
                    .font(.headline)
                    .foregroundStyle(.tint)
                Spacer()
                Text("\(tasks.count)")
                    .font(.headline)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            if tasks.isEmpty {
                Spacer(minLength: 0)
                Label("Alles erledigt", systemImage: "checkmark.circle")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            } else {
                ForEach(tasks.prefix(limit), id: \.key) { task in
                    HStack(spacing: 6) {
                        if let path = task.relativePath, let line = task.rawLine {
                            Button(intent: CompleteTaskIntent(relativePath: path, rawLine: line)) {
                                Image(systemName: "circle")
                                    .foregroundStyle(task.isOverdue ? AnyShapeStyle(.red) : AnyShapeStyle(.tint))
                            }
                            .buttonStyle(.plain)
                        } else {
                            Image(systemName: "circle").foregroundStyle(.tint)
                        }
                        Text(task.title)
                            .font(compact ? .caption : .callout)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                }
                Spacer(minLength: 0)
                if tasks.count > limit {
                    Text("und \(tasks.count - limit) weitere")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

/// Die fünf Gebete untereinander (klein und mittel).
private struct PrayerColumn: View {
    let prayers: [WidgetSnapshot.PrayerEntry]
    let day: String
    let now: Date
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 3 : 5) {
            HStack {
                Label("Gebete", systemImage: "moon.stars")
                    .font(.headline)
                    .foregroundStyle(.tint)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Text("\(prayers.filter(\.isDone).count)/\(prayers.count)")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(prayers.allSatisfy(\.isDone) ? .green : .secondary)
            }
            ForEach(prayers, id: \.prayer) { prayer in
                PrayerButton(prayer: prayer, day: day, now: now) {
                    HStack(spacing: 5) {
                        PrayerCheck(prayer: prayer, now: now)
                        Text(prayer.title).font(.caption).lineLimit(1)
                        Spacer(minLength: 0)
                        Text(prayer.time, format: .dateTime.hour().minute())
                            .font(.caption2)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }
}

/// Die fünf Gebete nebeneinander (groß).
private struct PrayerRow: View {
    let prayers: [WidgetSnapshot.PrayerEntry]
    let day: String
    let now: Date

    var body: some View {
        HStack(spacing: 0) {
            ForEach(prayers, id: \.prayer) { prayer in
                PrayerButton(prayer: prayer, day: day, now: now) {
                    VStack(spacing: 3) {
                        PrayerCheck(prayer: prayer, now: now).font(.title3)
                        Text(prayer.title).font(.caption).lineLimit(1)
                        Text(prayer.time, format: .dateTime.hour().minute())
                            .font(.caption2)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }
}

/// Knopf zum Abhaken – erst ab Beginn der Gebetszeit (zurücknehmen geht immer).
private struct PrayerButton<Label: View>: View {
    let prayer: WidgetSnapshot.PrayerEntry
    let day: String
    let now: Date
    @ViewBuilder let label: Label

    var body: some View {
        if prayer.isDone || prayer.time <= now {
            Button(intent: SetPrayerIntent(prayer: prayer.prayer, day: day, done: !prayer.isDone)) { label }
                .buttonStyle(.plain)
        } else {
            label.opacity(0.55)
        }
    }
}

private struct PrayerCheck: View {
    let prayer: WidgetSnapshot.PrayerEntry
    let now: Date

    var body: some View {
        Image(systemName: prayer.isDone ? "checkmark.circle.fill" : "circle")
            .foregroundStyle(prayer.isDone ? AnyShapeStyle(.green) : prayer.time <= now ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
    }
}

extension WidgetSnapshot {
    static let previewToday: WidgetSnapshot = {
        let now = Date.now
        var snapshot = WidgetSnapshot.preview
        snapshot.prayers = [
            .init(prayer: "fajr", title: "Fajr", time: now.addingTimeInterval(-30_000), isDone: true),
            .init(prayer: "dhuhr", title: "Dhuhr", time: now.addingTimeInterval(-10_000), isDone: true),
            .init(prayer: "asr", title: "Asr", time: now.addingTimeInterval(-1_000), isDone: false),
            .init(prayer: "maghrib", title: "Maghrib", time: now.addingTimeInterval(5_000), isDone: false),
            .init(prayer: "isha", title: "Isha", time: now.addingTimeInterval(10_000), isDone: false),
        ]
        snapshot.prayerDay = "preview"
        return snapshot
    }()
}

#Preview("Heute", as: .systemMedium) {
    TodayWidget()
} timeline: {
    SnapshotEntry(date: .now, snapshot: .previewToday)
}
