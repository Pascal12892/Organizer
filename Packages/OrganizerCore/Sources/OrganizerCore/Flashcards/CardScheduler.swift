import Foundation

/// Bewertung nach dem Aufdecken.
public enum CardRating: Int, CaseIterable, Sendable, Hashable {
    case again = 1, hard, good, easy
}

/// Wiederholung in wachsenden Abständen (angelehnt an SM-2, wie im Obsidian-Plugin „Spaced Repetition“):
/// Jede Karte hat einen Abstand in Tagen und eine Leichtigkeit (Ease, Start 250 %).
public enum CardScheduler {
    public static let startEase = 250
    public static let minimumEase = 130
    public static let maximumInterval = 3650

    /// Neuer Lernstand nach einer Bewertung.
    /// „Nochmal“ setzt den Abstand auf einen Tag zurück; die Karte kommt in derselben Sitzung noch einmal dran.
    public static func next(after schedule: CardSchedule?, rating: CardRating, today: Date = .now,
                            calendar: Calendar = .current) -> CardSchedule {
        let ease = schedule?.ease ?? startEase
        let interval: Int
        let newEase: Int
        if let schedule {
            let base = max(schedule.interval, 1)
            switch rating {
            case .again:
                interval = 1
                newEase = ease - 20
            case .hard:
                interval = max(Int((Double(base) * 1.2).rounded()), base + 1)
                newEase = ease - 15
            case .good:
                interval = max(Int((Double(base) * Double(ease) / 100).rounded()), base + 1)
                newEase = ease
            case .easy:
                interval = max(Int((Double(base) * Double(ease) / 100 * 1.3).rounded()), base + 2)
                newEase = ease + 15
            }
        } else {
            // Neue Karte
            switch rating {
            case .again: interval = 1; newEase = ease - 20
            case .hard: interval = 1; newEase = ease - 15
            case .good: interval = 2; newEase = ease
            case .easy: interval = 4; newEase = ease + 15
            }
        }
        let clamped = min(max(interval, 1), maximumInterval)
        let start = calendar.startOfDay(for: today)
        return CardSchedule(due: calendar.date(byAdding: .day, value: clamped, to: start) ?? start,
                            interval: clamped, ease: max(newEase, minimumEase))
    }

    /// Kurzer Text für die Knöpfe: „1 T“, „3 T“, „2 Mo“, „1,5 J“.
    public static func intervalText(_ days: Int) -> String {
        switch days {
        case ..<30: return "\(days) T"
        case ..<365:
            let months = Double(days) / 30
            return (months < 10 ? String(format: "%.1f", months) : String(Int(months.rounded()))).replacingOccurrences(of: ".0", with: "")
                .replacingOccurrences(of: ".", with: ",") + " Mo"
        default:
            let years = Double(days) / 365
            return String(format: "%.1f", years).replacingOccurrences(of: ".0", with: "").replacingOccurrences(of: ".", with: ",") + " J"
        }
    }
}

/// Lernsitzung: erst fällige, dann neue Karten (bis zum Tageslimit). „Nochmal“ stellt die Karte etwas weiter hinten wieder an.
public struct StudySession: Sendable, Hashable {
    public private(set) var queue: [Flashcard]
    public private(set) var reviewed = 0
    public private(set) var againCount = 0

    /// Nach so vielen Karten kommt eine mit „Nochmal“ bewertete Karte wieder.
    public static let againGap = 3

    public init(cards: [Flashcard], newLimit: Int, today: Date = .now, calendar: Calendar = .current) {
        let due = cards.filter { $0.isDue(on: today, calendar: calendar) }
            .sorted { ($0.schedule!.due, $0.relativePath, $0.firstLine) < ($1.schedule!.due, $1.relativePath, $1.firstLine) }
        // Neue Karten in Dateireihenfolge; von Karten in beide Richtungen zuerst nur eine Seite.
        var seenBlocks = Set<String>()
        let new = cards.filter(\.isNew).filter { card in
            seenBlocks.insert("\(card.relativePath)#\(card.firstLine)").inserted
        }
        queue = due + Array(new.prefix(max(newLimit, 0)))
    }

    public var current: Flashcard? { queue.first }
    public var remaining: Int { queue.count }
    public var isFinished: Bool { queue.isEmpty }

    /// Karte bewertet: aus der Schlange nehmen, bei „Nochmal“ später erneut zeigen.
    public mutating func answer(_ rating: CardRating, updated: Flashcard? = nil) {
        guard !queue.isEmpty else { return }
        let card = queue.removeFirst()
        reviewed += 1
        if rating == .again {
            againCount += 1
            queue.insert(updated ?? card, at: min(Self.againGap, queue.count))
        }
    }
}
