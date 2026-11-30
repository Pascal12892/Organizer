import Foundation

/// Lernstand einer Karte, wie ihn das Obsidian-Plugin „Spaced Repetition“ speichert:
/// `<!--SR:!2026-12-03,3,250-->` = fällig am, Abstand in Tagen, Leichtigkeit in Prozent.
public struct CardSchedule: Sendable, Hashable {
    public var due: Date
    public var interval: Int
    public var ease: Int

    public init(due: Date, interval: Int, ease: Int) {
        self.due = due
        self.interval = interval
        self.ease = ease
    }
}

/// Eine Karteikarte aus einer Notiz. Bei Karten in beide Richtungen gibt es zwei Karten mit `side` 0 und 1.
public struct Flashcard: Identifiable, Sendable, Hashable {
    public enum Kind: Sendable, Hashable {
        /// `Frage::Antwort`
        case singleLine
        /// `Frage:::Antwort` – zwei Karten
        case singleLineReversed
        /// Frage, Zeile `?`, Antwort
        case multiLine
        /// Frage, Zeile `??`, Antwort – zwei Karten
        case multiLineReversed

        public var isReversed: Bool { self == .singleLineReversed || self == .multiLineReversed }
        public var isMultiLine: Bool { self == .multiLine || self == .multiLineReversed }
    }

    public let relativePath: String
    public let noteTitle: String
    public let deck: String
    public let kind: Kind
    /// 0 = Vorderseite gefragt, 1 = umgekehrt (nur bei Karten in beide Richtungen).
    public let side: Int
    public let question: String
    public let answer: String
    /// Erste und letzte Zeile der Karte in der Datei (0-basiert, mit Frontmatter), ohne die Lernstand-Zeile.
    public let firstLine: Int
    public let lastLine: Int
    /// Eigene Zeile mit dem Lernstand (nur mehrzeilige Karten), sonst `nil`.
    public let scheduleLine: Int?
    /// Die Zeile, die beim Speichern geändert wird, genau wie sie in der Datei steht
    /// (einzeilig: die Karte selbst; mehrzeilig: die Lernstand-Zeile bzw. die letzte Antwortzeile).
    public let anchorText: String
    /// Lernstand je Seite (bei einseitigen Karten höchstens ein Eintrag).
    public let schedules: [CardSchedule?]

    public var schedule: CardSchedule? { schedules.indices.contains(side) ? schedules[side] : nil }
    public var isNew: Bool { schedule == nil }
    public var id: String { "\(relativePath)#\(firstLine)#\(side)" }

    public func isDue(on day: Date, calendar: Calendar = .current) -> Bool {
        guard let schedule else { return false }
        return calendar.startOfDay(for: schedule.due) <= calendar.startOfDay(for: day)
    }
}

/// Liest und schreibt Karten im Format des Obsidian-Plugins „Spaced Repetition“.
/// Karten stehen in Notizen mit dem Tag `#flashcards` (Stapel z. B. `#flashcards/Statistik`).
public enum FlashcardParser {
    public static let tag = "flashcards"

    /// Ist die Notiz ein Kartenstapel?
    public static func isDeck(_ note: Note) -> Bool {
        note.tags.contains { $0.lowercased() == tag || $0.lowercased().hasPrefix(tag + "/") }
    }

    /// Name des Stapels: Unter-Tag (`#flashcards/Uni/Statistik` → „Uni › Statistik“), sonst der Notiztitel.
    public static func deckName(for note: Note) -> String {
        if let sub = note.tags.first(where: { $0.lowercased().hasPrefix(tag + "/") }) {
            return sub.dropFirst(tag.count + 1).split(separator: "/").joined(separator: " › ")
        }
        return note.title
    }

    public static func cards(in note: Note, timeZone: TimeZone = .current) -> [Flashcard] {
        guard isDeck(note) else { return [] }
        let lines = note.body.components(separatedBy: "\n")
        return cards(lines: lines, offset: note.bodyStartLine, relativePath: note.relativePath,
                     noteTitle: note.title, deck: deckName(for: note), timeZone: timeZone)
    }

    /// Karten aus dem kompletten Dateiinhalt (mit Frontmatter), z. B. direkt vor dem Speichern.
    public static func cards(inFileContent content: String, relativePath: String, noteTitle: String, deck: String,
                             timeZone: TimeZone = .current) -> [Flashcard] {
        var lines = content.components(separatedBy: "\n")
        var offset = 0
        if lines.first?.trimmingCharacters(in: .whitespaces) == "---",
           let end = lines.dropFirst().firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "---" }) {
            offset = end + 1
            lines = Array(lines[offset...])
        }
        return cards(lines: lines, offset: offset, relativePath: relativePath, noteTitle: noteTitle, deck: deck, timeZone: timeZone)
    }

    /// Dieselbe Karte in einem neueren Stand der Datei (Zeilen können sich verschoben haben).
    public static func match(_ card: Flashcard, in cards: [Flashcard]) -> Flashcard? {
        cards.filter { $0.side == card.side && $0.kind == card.kind && $0.question == card.question && $0.answer == card.answer }
            .min { abs($0.firstLine - card.firstLine) < abs($1.firstLine - card.firstLine) }
    }

    static func cards(lines rawLines: [String], offset: Int, relativePath: String, noteTitle: String, deck: String,
                      timeZone: TimeZone) -> [Flashcard] {
        let lines = rawLines.map { $0.hasSuffix("\r") ? String($0.dropLast()) : $0 }
        var result: [Flashcard] = []
        var inFence = false
        var index = 0
        /// Zeilen, die schon zu einer Karte gehören (damit mehrzeilige Fragen nicht hineinreichen).
        var consumedUntil = -1

        func make(kind: Flashcard.Kind, question: String, answer: String, first: Int, last: Int, scheduleLine: Int?,
                  anchor: String, schedules: [CardSchedule?]) {
            let sides = kind.isReversed ? 2 : 1
            for side in 0..<sides {
                result.append(Flashcard(
                    relativePath: relativePath, noteTitle: noteTitle, deck: deck, kind: kind, side: side,
                    question: side == 0 ? question : answer, answer: side == 0 ? answer : question,
                    firstLine: first + offset, lastLine: last + offset, scheduleLine: scheduleLine.map { $0 + offset },
                    anchorText: anchor, schedules: schedules
                ))
            }
        }
        while index < lines.count {
            let line = lines[index]
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") { inFence.toggle(); index += 1; continue }
            if inFence || trimmed.isEmpty || TaskLine.parts(of: line) != nil { index += 1; continue }

            // Mehrzeilige Karte: Trennzeile `?` bzw. `??`
            if trimmed == "?" || trimmed == "??" {
                var start = index - 1
                while start > consumedUntil, start >= 0 {
                    let previous = lines[start].trimmingCharacters(in: .whitespaces)
                    if previous.isEmpty || previous.hasPrefix("#") { break }
                    start -= 1
                }
                start += 1
                var end = index + 1
                var scheduleLine: Int?
                while end < lines.count {
                    let next = lines[end].trimmingCharacters(in: .whitespaces)
                    // Die Antwort endet an einer Leerzeile, einem Codeblock oder einer Überschrift.
                    if next.isEmpty || next.hasPrefix("```") || next.hasPrefix("~~~") || next.hasPrefix("# ") || next.hasPrefix("## ") { break }
                    if next.hasPrefix("<!--SR:") { scheduleLine = end; break }
                    end += 1
                }
                let answerEnd = end - 1
                if start < index, answerEnd > index {
                    let question = lines[start..<index].joined(separator: "\n")
                    let answer = lines[(index + 1)...answerEnd].joined(separator: "\n")
                    let kind: Flashcard.Kind = trimmed == "??" ? .multiLineReversed : .multiLine
                    let anchorIndex = scheduleLine ?? answerEnd
                    make(kind: kind, question: question, answer: answer, first: start, last: answerEnd,
                         scheduleLine: scheduleLine, anchor: lines[anchorIndex],
                         schedules: scheduleLine.map { parseSchedules(lines[$0], timeZone: timeZone) } ?? [])
                    consumedUntil = scheduleLine ?? answerEnd
                    index = consumedUntil + 1
                    continue
                }
            }

            // Einzeilige Karten: `:::` (beide Richtungen) vor `::`
            let (content, schedules) = splittingSchedule(line, timeZone: timeZone)
            for (separator, kind) in [(":::", Flashcard.Kind.singleLineReversed), ("::", Flashcard.Kind.singleLine)] {
                guard let range = content.range(of: separator) else { continue }
                let question = content[..<range.lowerBound].trimmingCharacters(in: .whitespaces)
                let answer = content[range.upperBound...].trimmingCharacters(in: .whitespaces)
                guard !question.isEmpty, !answer.isEmpty, !answer.hasPrefix(":") else { break }
                make(kind: kind, question: question, answer: answer, first: index, last: index,
                     scheduleLine: nil, anchor: line, schedules: schedules)
                consumedUntil = index
                break
            }
            index += 1
        }
        return result
    }

    // MARK: - Lernstand

    /// Trennt `<!--SR:…-->` vom Rest der Zeile.
    static func splittingSchedule(_ line: String, timeZone: TimeZone) -> (String, [CardSchedule?]) {
        guard let start = line.range(of: "<!--SR:"),
              let end = line.range(of: "-->", range: start.upperBound..<line.endIndex) else { return (line, []) }
        let content = String(line[..<start.lowerBound]).trimmingCharacters(in: .whitespaces)
        return (content, parseSchedules(String(line[start.lowerBound..<end.upperBound]), timeZone: timeZone))
    }

    static func parseSchedules(_ text: String, timeZone: TimeZone) -> [CardSchedule?] {
        guard let start = text.range(of: "<!--SR:"), let end = text.range(of: "-->") , start.upperBound <= end.lowerBound else { return [] }
        return text[start.upperBound..<end.lowerBound]
            .split(separator: "!", omittingEmptySubsequences: true)
            .map { entry -> CardSchedule? in
                let parts = entry.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
                guard parts.count >= 3, let due = OrganizerDateFormat.fastParse(parts[0], timeZone: timeZone),
                      let interval = Int(parts[1]), let ease = Int(parts[2]) else { return nil }
                return CardSchedule(due: due, interval: interval, ease: ease)
            }
    }

    static func scheduleComment(_ schedules: [CardSchedule], timeZone: TimeZone) -> String {
        "<!--SR:" + schedules.map {
            "!" + OrganizerDateFormat.string(from: $0.due, includingTime: false, timeZone: timeZone) + ",\($0.interval),\($0.ease)"
        }.joined() + "-->"
    }

    /// Die Änderung, die einen neuen Lernstand speichert.
    public enum Edit: Sendable, Hashable {
        /// Zeile `line` (bisher `old`) durch `new` ersetzen.
        case replace(line: Int, old: String, new: String)
        /// Neue Zeile `new` nach Zeile `after` einfügen (deren Inhalt `old` sein muss).
        case insert(after: Int, old: String, new: String)
    }

    /// Schreibt den Lernstand für die gefragte Seite. Bei Karten in beide Richtungen bekommt eine noch neue
    /// Gegenseite einen Platzhalter (morgen fällig, Abstand 1), weil das Format beide Einträge der Reihe nach erwartet –
    /// so kommt die Gegenseite nicht noch am selben Tag dran.
    public static func edit(for card: Flashcard, schedule: CardSchedule, today: Date = .now,
                            timeZone: TimeZone = .current) -> Edit {
        let sides = card.kind.isReversed ? 2 : 1
        var all = (0..<sides).map { card.schedules.indices.contains($0) ? card.schedules[$0] : nil }
        all[card.side] = schedule
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: today)) ?? today
        let filled = all.map { $0 ?? CardSchedule(due: tomorrow, interval: 1, ease: CardScheduler.startEase) }
        let comment = scheduleComment(filled, timeZone: timeZone)

        if card.kind.isMultiLine {
            if let line = card.scheduleLine {
                // Einrückung der bisherigen Zeile behalten.
                let indent = card.anchorText.prefix { $0 == " " || $0 == "\t" }
                return .replace(line: line, old: card.anchorText, new: indent + comment)
            }
            return .insert(after: card.lastLine, old: card.anchorText, new: comment)
        }
        let (content, _) = splittingSchedule(card.anchorText, timeZone: timeZone)
        return .replace(line: card.firstLine, old: card.anchorText, new: content + " " + comment)
    }

    /// Neue einzeilige Karte; Zeilenumbrüche werden zu `<br>`, damit sie einzeilig bleibt.
    public static func line(question: String, answer: String, reversed: Bool) -> String {
        func clean(_ text: String) -> String {
            text.trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "\r\n", with: "<br>")
                .replacingOccurrences(of: "\n", with: "<br>")
                .replacingOccurrences(of: ":::", with: ": : :")
                .replacingOccurrences(of: "::", with: ": :")
        }
        return clean(question) + (reversed ? ":::" : "::") + clean(answer)
    }
}
