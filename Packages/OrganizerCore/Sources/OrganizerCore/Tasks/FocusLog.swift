import Foundation

/// Eine abgeschlossene Fokus-Sitzung.
public struct FocusEntry: Sendable, Hashable {
    public var start: Date
    public var minutes: Int
    public var title: String
    /// Notiz, in der die Aufgabe steht (relativer Pfad ohne `.md`), als Wikilink-Ziel.
    public var noteTarget: String?

    public init(start: Date, minutes: Int, title: String, noteTarget: String? = nil) {
        self.start = start
        self.minutes = minutes
        self.title = title
        self.noteTarget = noteTarget
    }
}

/// Protokoll der Fokuszeit als normale Markdown-Liste, eine Datei pro Monat:
///
///     - 2026-11-30 09:00 · 25 min · Kapitel 2 schreiben · [[Uni/Hausarbeit]]
///
/// Die Zeilen sind keine Checkboxen, damit sie nicht als Aufgaben erscheinen.
public enum FocusLog {
    public static let folder = VaultLayout.organizerFolderName + "/Fokus"
    static let separator = " · "

    /// `_Organizer/Fokus/2026-11.md`
    public static func path(for date: Date, calendar: Calendar = .current) -> String {
        let components = calendar.dateComponents([.year, .month], from: date)
        return folder + "/" + String(format: "%04d-%02d", components.year ?? 0, components.month ?? 0) + ".md"
    }

    /// Kopf einer neuen Monatsdatei.
    public static func header(for date: Date, calendar: Calendar = .current) -> String {
        let components = calendar.dateComponents([.year, .month], from: date)
        return "# Fokuszeit " + String(format: "%04d-%02d", components.year ?? 0, components.month ?? 0) + "\n\n"
    }

    public static func line(for entry: FocusEntry, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: entry.start)
        let stamp = String(format: "%04d-%02d-%02d %02d:%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0, c.hour ?? 0, c.minute ?? 0)
        // Zeilenumbrüche und das Trennzeichen aus dem Titel nehmen, damit die Zeile lesbar bleibt.
        let title = entry.title
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: separator, with: " – ")
            .trimmingCharacters(in: .whitespaces)
        var pieces = [stamp, "\(entry.minutes) min", title.isEmpty ? "Ohne Titel" : title]
        if let target = entry.noteTarget, !target.isEmpty { pieces.append("[[" + target + "]]") }
        return "- " + pieces.joined(separator: separator)
    }

    /// Liest alle Einträge einer Datei; andere Zeilen (Überschrift, eigene Notizen) werden übersprungen.
    public static func entries(in content: String, calendar: Calendar = .current) -> [FocusEntry] {
        content.split(separator: "\n", omittingEmptySubsequences: true).compactMap { line in
            parse(String(line).trimmingCharacters(in: .whitespaces), calendar: calendar)
        }
    }

    static func parse(_ line: String, calendar: Calendar) -> FocusEntry? {
        guard line.hasPrefix("- ") else { return nil }
        var pieces = line.dropFirst(2).components(separatedBy: separator)
        guard pieces.count >= 3 else { return nil }

        let stamp = pieces.removeFirst()
        let parts = stamp.split(whereSeparator: { $0 == "-" || $0 == " " || $0 == ":" }).compactMap { Int($0) }
        guard parts.count == 5,
              let start = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2],
                                                             hour: parts[3], minute: parts[4])) else { return nil }

        let duration = pieces.removeFirst()
        guard duration.hasSuffix(" min"), let minutes = Int(duration.dropLast(4)), minutes >= 0 else { return nil }

        var target: String?
        if let last = pieces.last, last.hasPrefix("[["), last.hasSuffix("]]"), pieces.count > 1 {
            target = String(last.dropFirst(2).dropLast(2))
            pieces.removeLast()
        }
        return FocusEntry(start: start, minutes: minutes, title: pieces.joined(separator: separator), noteTarget: target)
    }

    /// Wikilink-Ziel für eine Datei: `Uni/Hausarbeit.md` → `Uni/Hausarbeit`.
    public static func noteTarget(forPath relativePath: String) -> String {
        relativePath.hasSuffix(".md") ? String(relativePath.dropLast(3)) : relativePath
    }

    /// Alle Monatsdateien, die ein Zeitraum berührt.
    public static func paths(covering interval: DateInterval, calendar: Calendar = .current) -> [String] {
        var result: [String] = []
        guard var month = calendar.dateInterval(of: .month, for: interval.start)?.start else { return [] }
        while month < interval.end {
            result.append(path(for: month, calendar: calendar))
            guard let next = calendar.date(byAdding: .month, value: 1, to: month) else { break }
            month = next
        }
        return result
    }
}
