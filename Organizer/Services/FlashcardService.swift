import Foundation
import Observation
import OrganizerCore

/// Karteikarten aus dem Vault lernen. Lernstände stehen direkt in den Notizen (Format des Obsidian-Plugins
/// „Spaced Repetition“), damit dieselben Karten auch in Obsidian funktionieren.
@Observable
final class FlashcardService {
    struct Deck: Identifiable, Hashable {
        let name: String
        let notePaths: [String]
        let total: Int
        let new: Int
        let due: Int
        var id: String { name }
    }

    static let folder = "Karteikarten"

    private let vault: VaultService
    private let settings: SettingsStore
    var lastError: String?

    /// Laufende Sitzung; `nil` zeigt die Stapelübersicht.
    private(set) var session: StudySession?
    /// Stapel der Sitzung (`nil` = alle).
    private(set) var sessionDeck: String?
    var showsAnswer = false

    init(vault: VaultService, settings: SettingsStore) {
        self.vault = vault
        self.settings = settings
    }

    private var writer: VaultWriter? { vault.rootURL.map { VaultWriter(root: $0) } }

    /// Alle Karten im Vault, zwischengespeichert pro Stand.
    var cards: [Flashcard] {
        cardsMemo(vault.version) {
            vault.notes.filter(FlashcardParser.isDeck).flatMap { FlashcardParser.cards(in: $0) }
        }
    }
    @ObservationIgnored private let cardsMemo = Memo<Int, [Flashcard]>()

    /// Neue Karten, die heute noch dazukommen dürfen.
    var newCardsLeftToday: Int {
        let limit = settings.settings.flashcardNewPerDay
        let introduced = settings.settings.flashcardsIntroduced
        let today = PrayerLog.key(for: .now)
        return max(limit - (introduced?.day == today ? introduced!.count : 0), 0)
    }

    func decks(today: Date = .now) -> [Deck] {
        let byDeck = Dictionary(grouping: cards, by: \.deck)
        return byDeck.keys.sorted { $0.localizedStandardCompare($1) == .orderedAscending }.map { name in
            let cards = byDeck[name]!
            // Neue Karten in beide Richtungen zählen einmal (die Gegenseite folgt an einem späteren Tag).
            let newBlocks = Set(cards.filter(\.isNew).map { "\($0.relativePath)#\($0.firstLine)" })
            return Deck(name: name, notePaths: Array(Set(cards.map(\.relativePath))).sorted(), total: cards.count,
                        new: newBlocks.count, due: cards.filter { $0.isDue(on: today) }.count)
        }
    }

    /// Für die Seitenleiste: fällige Karten plus neue im Rahmen des Tageslimits.
    var studyCount: Int {
        let decks = decks()
        return decks.reduce(0) { $0 + $1.due } + min(decks.reduce(0) { $0 + $1.new }, newCardsLeftToday)
    }

    // MARK: - Sitzung

    func start(deck: String?) {
        let selection = deck.map { name in cards.filter { $0.deck == name } } ?? cards
        let session = StudySession(cards: selection, newLimit: newCardsLeftToday)
        guard !session.isFinished else {
            lastError = L("Heute ist in diesem Stapel nichts mehr zu lernen.")
            return
        }
        self.session = session
        sessionDeck = deck
        showsAnswer = false
        lastError = nil
    }

    func end() {
        session = nil
        sessionDeck = nil
        showsAnswer = false
    }

    /// Vorschau der Abstände für die vier Knöpfe.
    func preview(_ card: Flashcard) -> [CardRating: Int] {
        Dictionary(uniqueKeysWithValues: CardRating.allCases.map { ($0, CardScheduler.next(after: card.schedule, rating: $0).interval) })
    }

    /// Bewertet die aktuelle Karte, speichert den Lernstand in der Notiz und registriert Rückgängig.
    func answer(_ rating: CardRating, undoManager: UndoManager?) {
        guard var session, let card = session.current, let writer else { return }
        let before = session
        let introducedBefore = settings.settings.flashcardsIntroduced
        do {
            let content = try writer.read(card.relativePath)
            let fresh = FlashcardParser.cards(inFileContent: content, relativePath: card.relativePath,
                                              noteTitle: card.noteTitle, deck: card.deck)
            guard let current = FlashcardParser.match(card, in: fresh) else {
                lastError = L("Die Karte „\(card.question.prefix(40))“ wurde in der Notiz geändert. Sie wird übersprungen.")
                session.answer(.good)
                self.session = session
                showsAnswer = false
                return
            }
            // Vom aktuellen Stand der Datei aus rechnen (z. B. nach „Nochmal“ in dieser Sitzung).
            let schedule = CardScheduler.next(after: current.schedule, rating: rating)
            let revert = try apply(FlashcardParser.edit(for: current, schedule: schedule), in: card.relativePath, writer: writer)
            if card.isNew { countIntroduced() }
            // Für „Nochmal“ die Karte mit dem neuen Stand wieder einreihen.
            let updated = (try? writer.read(card.relativePath)).flatMap { content in
                FlashcardParser.match(card, in: FlashcardParser.cards(inFileContent: content, relativePath: card.relativePath,
                                                                      noteTitle: card.noteTitle, deck: card.deck))
            }
            session.answer(rating, updated: updated)
            self.session = session
            showsAnswer = false
            lastError = nil
            Task { await vault.refresh(paths: [card.relativePath]) }

            undoManager?.registerUndo(withTarget: self) { service in
                do {
                    try revert()
                    service.session = before
                    service.showsAnswer = true
                    service.settings.update { $0.flashcardsIntroduced = introducedBefore }
                    Task { await service.vault.refresh(paths: [card.relativePath]) }
                } catch {
                    service.lastError = L("Bewertung konnte nicht rückgängig gemacht werden: \(localizedMessage(error))")
                }
            }
            undoManager?.setActionName(L("Karte bewerten"))
        } catch {
            lastError = L("Lernstand konnte nicht gespeichert werden: \(localizedMessage(error))")
        }
    }

    /// Schreibt die Änderung und gibt eine Funktion zurück, die sie wieder entfernt.
    private func apply(_ edit: FlashcardParser.Edit, in path: String, writer: VaultWriter) throws -> () throws -> Void {
        switch edit {
        case .replace(let line, let old, let new):
            let index = try writer.replaceLine(path, lineNumber: line, expected: old, with: new)
            return { _ = try writer.replaceLine(path, lineNumber: index, expected: new, with: old) }
        case .insert(let after, let old, let new):
            let index = try writer.replaceLine(path, lineNumber: after, expected: old, with: old)
            try writer.insertLine(path, at: index + 1, line: new)
            return { _ = try writer.replaceLine(path, lineNumber: index + 1, expected: new, with: nil) }
        }
    }

    private func countIntroduced() {
        let today = PrayerLog.key(for: .now)
        settings.update {
            let count = $0.flashcardsIntroduced?.day == today ? $0.flashcardsIntroduced!.count : 0
            $0.flashcardsIntroduced = DayCount(day: today, count: count + 1)
        }
    }

    // MARK: - Anlegen

    /// Hängt eine Karte an einen Stapel an.
    func add(question: String, answer: String, reversed: Bool, to path: String, undoManager: UndoManager?) -> Bool {
        guard let writer else { return false }
        let line = FlashcardParser.line(question: question, answer: answer, reversed: reversed)
        do {
            let index = try writer.appendLine(path, line: line)
            undoManager?.registerUndo(withTarget: self) { service in
                _ = try? writer.replaceLine(path, lineNumber: index, expected: line, with: nil)
                Task { await service.vault.refresh(paths: [path]) }
            }
            undoManager?.setActionName(L("Karte hinzufügen"))
            Task { await vault.refresh(paths: [path]) }
            lastError = nil
            return true
        } catch {
            lastError = L("Karte konnte nicht gespeichert werden: \(localizedMessage(error))")
            return false
        }
    }

    /// Neuer Stapel als Notiz `Karteikarten/<Name>.md` mit dem Tag `#flashcards`. Gibt den Pfad zurück.
    func createDeck(named name: String, cards: [AnkiTextImport.Card] = []) throws -> String {
        guard let writer else { throw VaultWriter.WriteError.invalidName }
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        var body = "#flashcards\n\n"
        body += cards.map { FlashcardParser.line(question: $0.front, answer: $0.back, reversed: false) }.joined(separator: "\n")
        let content = NoteTemplate.content(area: nil, topic: nil, created: .now, body: body.trimmingCharacters(in: .newlines)) + "\n"
        let path = try writer.createNote(folder: Self.folder, title: trimmed.isEmpty ? L("Neuer Stapel") : trimmed, content: content)
        Task { await vault.refresh(paths: [path]) }
        return path
    }
}

/// Zähler für einen Tag (z. B. neue Karten heute).
struct DayCount: Codable, Equatable {
    var day: String
    var count: Int
}
