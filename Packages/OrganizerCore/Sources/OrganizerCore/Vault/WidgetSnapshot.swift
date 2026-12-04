import Foundation

/// Was die Widgets anzeigen. Die App schreibt diese Datei in den gemeinsamen App-Group-Container;
/// die Widget-Erweiterung liest sie nur (sie hat keinen Zugriff auf Vault oder Kalender).
public struct WidgetSnapshot: Codable, Sendable {
    public struct TaskEntry: Codable, Sendable, Hashable {
        public let title: String
        public let due: Date?
        public let isOverdue: Bool
        public let area: String?
        public let priority: Int
        /// Woran die App die Aufgabe beim Abhaken im Widget wiederfindet (fehlt in älteren Dateien).
        public let relativePath: String?
        public let rawLine: String?

        public init(title: String, due: Date?, isOverdue: Bool, area: String?, priority: Int,
                    relativePath: String? = nil, rawLine: String? = nil) {
            self.title = title
            self.due = due
            self.isOverdue = isOverdue
            self.area = area
            self.priority = priority
            self.relativePath = relativePath
            self.rawLine = rawLine
        }

        /// Eindeutig genug für Widget-Knöpfe.
        public var key: String { (relativePath ?? "") + "\n" + (rawLine ?? title) }
    }

    /// Ein Gebet von heute mit Uhrzeit und ob es schon abgehakt ist.
    public struct PrayerEntry: Codable, Sendable, Hashable {
        public let prayer: String
        public let title: String
        public let time: Date
        public var isDone: Bool

        public init(prayer: String, title: String, time: Date, isDone: Bool) {
            self.prayer = prayer
            self.title = title
            self.time = time
            self.isDone = isDone
        }
    }

    public struct EventEntry: Codable, Sendable, Hashable {
        public let title: String
        public let start: Date
        public let end: Date
        public let isAllDay: Bool
        /// Farbe des Kalenders als „#RRGGBB“.
        public let color: String
        public let calendar: String

        public init(title: String, start: Date, end: Date, isAllDay: Bool, color: String, calendar: String) {
            self.title = title
            self.start = start
            self.end = end
            self.isAllDay = isAllDay
            self.color = color
            self.calendar = calendar
        }
    }

    public let generated: Date
    public var tasks: [TaskEntry]
    public let openTaskCount: Int
    public let events: [EventEntry]
    /// Gebete von heute (`nil`, wenn Gebetszeiten bzw. Abhaken aus sind).
    public var prayers: [PrayerEntry]?
    /// Tag, für den `prayers` gelten (`2026-12-02`).
    public var prayerDay: String?
    /// Ort und Methode, damit das Widget beim nächsten Gebetstag (ab Fajr) selbst rechnen kann.
    public var prayerSettings: PrayerSettings?

    public init(generated: Date, tasks: [TaskEntry], openTaskCount: Int, events: [EventEntry],
                prayers: [PrayerEntry]? = nil, prayerDay: String? = nil, prayerSettings: PrayerSettings? = nil) {
        self.generated = generated
        self.tasks = tasks
        self.openTaskCount = openTaskCount
        self.events = events
        self.prayers = prayers
        self.prayerDay = prayerDay
        self.prayerSettings = prayerSettings
    }

    /// Stand für den Gebetstag, in dem `now` liegt (Fajr bis Fajr). Hat ein neuer Gebetstag begonnen,
    /// seit die App die Datei geschrieben hat, rechnet das Widget die Zeiten selbst – alle Gebete wieder offen.
    public func forPrayerDay(at now: Date, calendar: Calendar = .current) -> WidgetSnapshot {
        guard let settings = prayerSettings, settings.hasLocation, let prayers else { return self }
        let day = PrayerCalculator.currentDay(at: now, settings: settings, calendar: calendar)
        let key = PrayerLog.key(for: day.date, calendar: calendar)
        guard key != prayerDay else { return self }
        let titles = Dictionary(prayers.map { ($0.prayer, $0.title) }, uniquingKeysWith: { first, _ in first })
        var copy = self
        copy.prayers = Prayer.allCases.filter(\.isPrayer).compactMap { prayer in
            day.time(prayer).map {
                PrayerEntry(prayer: prayer.rawValue, title: titles[prayer.rawValue] ?? prayer.rawValue.capitalized, time: $0, isDone: false)
            }
        }
        copy.prayerDay = key
        return copy
    }

    /// Sofort im Widget zeigen, was angeklickt wurde – die App übernimmt es danach in den Vault.
    public func applying(_ action: WidgetAction) -> WidgetSnapshot {
        var copy = self
        switch action.kind {
        case .completeTask(let path, let rawLine):
            copy.tasks.removeAll { $0.relativePath == path && $0.rawLine == rawLine }
        case .setPrayer(let prayer, let day, let done):
            guard day == prayerDay, var prayers = copy.prayers else { break }
            for index in prayers.indices where prayers[index].prayer == prayer { prayers[index].isDone = done }
            copy.prayers = prayers
        }
        return copy
    }

    public static let fileName = "widget-snapshot.json"

    /// Ordner, den App und Widget gemeinsam nutzen: `~/Library/Application Support/Organizer Widget/`.
    /// Beide haben dafür eine Sandbox-Ausnahme. Eine App Group ginge nur mit Apple-Entwicklerkonto (Team-ID) –
    /// ohne Team lehnt macOS den Zugriff des Widgets auf den Gruppen-Container ab.
    public static var sharedDirectory: URL {
        // In der Sandbox zeigt das Home-Verzeichnis auf den Container; gebraucht wird das echte.
        let home = getpwuid(getuid()).flatMap { String(validatingCString: $0.pointee.pw_dir) }
            .map { URL(filePath: $0, directoryHint: .isDirectory) } ?? URL.homeDirectory
        return home.appending(path: sharedDirectoryPath, directoryHint: .isDirectory)
    }

    /// Pfad relativ zum Home-Verzeichnis – muss mit den Sandbox-Ausnahmen in den Entitlements übereinstimmen.
    public static let sharedDirectoryPath = "Library/Application Support/Organizer Widget/"

    public static var fileURL: URL? {
        sharedDirectory.appending(path: fileName)
    }

    public static func load() -> WidgetSnapshot? {
        guard let url = fileURL, let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(WidgetSnapshot.self, from: data)
    }

    public func save() throws {
        guard let url = Self.fileURL else {
            throw CocoaError(.fileNoSuchFile, userInfo: [NSLocalizedDescriptionKey: "Kein gemeinsamer Ordner für die Widgets."])
        }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try encoder.encode(self).write(to: url, options: .atomic)
    }
}

/// Etwas, das im Widget angeklickt wurde. Das Widget darf nicht in den Vault schreiben; es legt die Aktion
/// in den gemeinsamen Container, und Organizer führt sie aus (sofort, wenn die App läuft, sonst beim nächsten Start).
public struct WidgetAction: Codable, Sendable, Hashable, Identifiable {
    public enum Kind: Codable, Sendable, Hashable {
        case completeTask(relativePath: String, rawLine: String)
        case setPrayer(prayer: String, day: String, done: Bool)
    }

    public let id: UUID
    public let created: Date
    public let kind: Kind

    public init(id: UUID = UUID(), created: Date = .now, kind: Kind) {
        self.id = id
        self.created = created
        self.kind = kind
    }
}

/// Warteschlange der Widget-Aktionen als JSON-Datei.
public struct WidgetActionQueue: Sendable {
    public static let fileName = "widget-actions.json"
    public let url: URL

    public init(url: URL) { self.url = url }

    /// Im gemeinsamen Ordner von App und Widget.
    public static var shared: WidgetActionQueue? {
        WidgetActionQueue(url: WidgetSnapshot.sharedDirectory.appending(path: fileName))
    }

    public func load() -> [WidgetAction] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([WidgetAction].self, from: data)) ?? []
    }

    public func append(_ action: WidgetAction) throws {
        try write(load() + [action])
    }

    /// Entfernt nur die erledigten Aktionen; was das Widget inzwischen hinzugefügt hat, bleibt.
    public func remove(_ ids: Set<UUID>) throws {
        guard !ids.isEmpty else { return }
        try write(load().filter { !ids.contains($0.id) })
    }

    private func write(_ actions: [WidgetAction]) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try encoder.encode(actions).write(to: url, options: .atomic)
    }
}
