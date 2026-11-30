import Foundation

/// Welche Gebete an welchem Tag verrichtet wurden. Schlüssel ist der Tag als `2026-11-30`.
public struct PrayerLog: Sendable, Hashable, Codable {
    public private(set) var days: [String: Set<Prayer>]

    public init(days: [String: Set<Prayer>] = [:]) {
        self.days = days
    }

    public static func key(for date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    public func isDone(_ prayer: Prayer, on date: Date, calendar: Calendar = .current) -> Bool {
        days[Self.key(for: date, calendar: calendar)]?.contains(prayer) ?? false
    }

    /// Abhaken bzw. wieder öffnen. Der Sonnenaufgang ist kein Gebet und wird ignoriert.
    public mutating func set(_ prayer: Prayer, done: Bool, on date: Date, calendar: Calendar = .current) {
        guard prayer.isPrayer else { return }
        let key = Self.key(for: date, calendar: calendar)
        var set = days[key] ?? []
        if done { set.insert(prayer) } else { set.remove(prayer) }
        days[key] = set.isEmpty ? nil : set
    }

    public mutating func toggle(_ prayer: Prayer, on date: Date, calendar: Calendar = .current) {
        set(prayer, done: !isDone(prayer, on: date, calendar: calendar), on: date, calendar: calendar)
    }

    /// Verrichtete Gebete eines Tages (0–5).
    public func count(on date: Date, calendar: Calendar = .current) -> Int {
        days[Self.key(for: date, calendar: calendar)]?.count ?? 0
    }

    /// Verrichtete Gebete in einem Zeitraum.
    public func count(in interval: DateInterval, calendar: Calendar = .current) -> Int {
        var total = 0
        var day = calendar.startOfDay(for: interval.start)
        while day < interval.end {
            total += count(on: day, calendar: calendar)
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return total
    }

    /// Tage in Folge (bis heute bzw. gestern, falls heute noch nicht alle), an denen alle fünf Gebete abgehakt sind.
    public func streak(until date: Date, calendar: Calendar = .current) -> Int {
        var day = calendar.startOfDay(for: date)
        if count(on: day, calendar: calendar) < 5, let yesterday = calendar.date(byAdding: .day, value: -1, to: day) {
            day = yesterday
        }
        var streak = 0
        while count(on: day, calendar: calendar) == 5 {
            streak += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        return streak
    }
}
