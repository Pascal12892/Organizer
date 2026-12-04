import Foundation
import Testing
@testable import OrganizerCore

@Suite("Karteikarten")
struct FlashcardTests {
    let berlin = TimeZone(identifier: "Europe/Berlin")!
    var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = berlin
        return calendar
    }
    func day(_ m: Int, _ d: Int) -> Date { calendar.date(from: DateComponents(year: 2026, month: m, day: d))! }

    func note(_ body: String, tags: [String] = ["flashcards"], bodyStart: Int = 4) -> Note {
        Note(relativePath: "Uni/Statistik.md", url: URL(filePath: "/tmp/Uni/Statistik.md"), title: "Statistik",
             tags: tags, modified: .now, body: body, excerpt: "", bodyStartLine: bodyStart)
    }

    @Test func readsAllCardKinds() {
        let body = """
        # Begriffe
        Mittelwert::Summe durch Anzahl
        Median:::Mittlerer Wert <!--SR:!2026-12-01,3,250!2026-12-05,6,270-->
        - [ ] Aufgabe:: keine Karte

        Was ist eine Varianz?
        Mehrzeilig gefragt
        ?
        Mittlere quadratische
        Abweichung
        <!--SR:!2026-11-28,10,230-->

        Links
        ??
        Rechts
        ```
        Code::kein Karte
        ```
        """
        let cards = FlashcardParser.cards(in: note(body), timeZone: berlin)
        #expect(cards.count == 6)
        #expect(cards[0].question == "Mittelwert" && cards[0].answer == "Summe durch Anzahl" && cards[0].isNew)
        #expect(cards[0].firstLine == 5)
        #expect(cards[1].kind == .singleLineReversed && cards[1].side == 0 && cards[1].question == "Median")
        #expect(cards[2].side == 1 && cards[2].question == "Mittlerer Wert" && cards[2].answer == "Median")
        #expect(cards[1].schedule == CardSchedule(due: day(12, 1), interval: 3, ease: 250))
        #expect(cards[2].schedule == CardSchedule(due: day(12, 5), interval: 6, ease: 270))
        #expect(cards[3].kind == .multiLine)
        #expect(cards[3].question == "Was ist eine Varianz?\nMehrzeilig gefragt")
        #expect(cards[3].answer == "Mittlere quadratische\nAbweichung")
        #expect(cards[3].scheduleLine == 14 && cards[3].schedule?.interval == 10)
        #expect(cards[3].isDue(on: day(11, 30), calendar: calendar))
        #expect(cards[4].kind == .multiLineReversed && cards[4].question == "Links" && cards[4].answer == "Rechts")
        #expect(cards[5].side == 1 && cards[5].question == "Rechts")
        #expect(FlashcardParser.cards(in: note(body, tags: ["uni"])).isEmpty)
        #expect(FlashcardParser.deckName(for: note("", tags: ["flashcards/Uni/Statistik"])) == "Uni › Statistik")
    }

    @Test func writesSchedules() {
        let body = """
        Mittelwert::Summe durch Anzahl
        Median:::Mitte <!--SR:!2026-12-01,3,250-->

        Frage
        ?
        Antwort
        """
        let cards = FlashcardParser.cards(in: note(body, bodyStart: 0), timeZone: berlin)
        let schedule = CardSchedule(due: day(12, 2), interval: 2, ease: 250)

        #expect(FlashcardParser.edit(for: cards[0], schedule: schedule, timeZone: berlin)
                == .replace(line: 0, old: "Mittelwert::Summe durch Anzahl", new: "Mittelwert::Summe durch Anzahl <!--SR:!2026-12-02,2,250-->"))
        // Rückseite einer Karte in beide Richtungen: die Vorderseite bleibt erhalten.
        #expect(FlashcardParser.edit(for: cards[2], schedule: schedule, timeZone: berlin)
                == .replace(line: 1, old: "Median:::Mitte <!--SR:!2026-12-01,3,250-->",
                            new: "Median:::Mitte <!--SR:!2026-12-01,3,250!2026-12-02,2,250-->"))
        // Neue Karte in beide Richtungen: Gegenseite bekommt einen Platzhalter für morgen.
        let both = FlashcardParser.cards(in: note("Links:::Rechts", bodyStart: 0), timeZone: berlin)
        #expect(FlashcardParser.edit(for: both[0], schedule: schedule, today: day(11, 30), timeZone: berlin)
                == .replace(line: 0, old: "Links:::Rechts", new: "Links:::Rechts <!--SR:!2026-12-02,2,250!2026-12-01,1,250-->"))
        #expect(FlashcardParser.edit(for: cards[3], schedule: schedule, timeZone: berlin)
                == .insert(after: 5, old: "Antwort", new: "<!--SR:!2026-12-02,2,250-->"))
        #expect(FlashcardParser.line(question: "A::b\nc", answer: " Antwort ", reversed: false) == "A: :b<br>c::Antwort")
    }

    @Test func findsCardInChangedFile() {
        let content = "---\ntags: [flashcards]\n---\nNeu::Zeile\nMittelwert::Summe <!--SR:!2026-12-01,3,250-->\n"
        let cards = FlashcardParser.cards(inFileContent: content, relativePath: "a.md", noteTitle: "a", deck: "a", timeZone: berlin)
        #expect(cards.count == 2)
        #expect(cards[1].firstLine == 4)
        let old = Flashcard(relativePath: "a.md", noteTitle: "a", deck: "a", kind: .singleLine, side: 0, question: "Mittelwert",
                            answer: "Summe", firstLine: 3, lastLine: 3, scheduleLine: nil, anchorText: "Mittelwert::Summe", schedules: [])
        #expect(FlashcardParser.match(old, in: cards)?.firstLine == 4)
    }

    @Test func schedulesWithGrowingIntervals() {
        let today = day(11, 30)
        let new = CardScheduler.next(after: nil, rating: .good, today: today, calendar: calendar)
        #expect(new == CardSchedule(due: day(12, 2), interval: 2, ease: 250))
        #expect(CardScheduler.next(after: nil, rating: .easy, today: today, calendar: calendar).interval == 4)
        let review = CardSchedule(due: today, interval: 10, ease: 250)
        #expect(CardScheduler.next(after: review, rating: .good, today: today, calendar: calendar).interval == 25)
        #expect(CardScheduler.next(after: review, rating: .hard, today: today, calendar: calendar) == CardSchedule(due: day(12, 12), interval: 12, ease: 235))
        #expect(CardScheduler.next(after: review, rating: .easy, today: today, calendar: calendar).interval == 33)
        let again = CardScheduler.next(after: review, rating: .again, today: today, calendar: calendar)
        #expect(again.interval == 1 && again.ease == 230)
        #expect(CardScheduler.next(after: CardSchedule(due: today, interval: 5, ease: 131), rating: .again, today: today, calendar: calendar).ease == 130)
        #expect(CardScheduler.intervalText(3) == "3 T")
        #expect(CardScheduler.intervalText(45) == "1,5 Mo")
        #expect(CardScheduler.intervalText(730) == "2 J")
    }

    @Test func sessionOrderAndAgain() {
        let body = """
        A::1 <!--SR:!2026-11-29,3,250-->
        B::2 <!--SR:!2026-12-05,3,250-->
        C::3
        D:::4
        E::5
        F::6 <!--SR:!2026-11-20,3,250-->
        """
        let cards = FlashcardParser.cards(in: note(body, bodyStart: 0), timeZone: berlin)
        var session = StudySession(cards: cards, newLimit: 2, today: day(11, 30), calendar: calendar)
        #expect(session.queue.map(\.question) == ["F", "A", "C", "D"])
        session.answer(.again)
        #expect(session.queue.map(\.question) == ["A", "C", "D", "F"])
        session.answer(.good)
        #expect(session.remaining == 3 && session.reviewed == 2 && session.againCount == 1)
    }
}

@Suite("Anki-Import")
struct AnkiImportTests {
    @Test func readsAnkiTextExport() {
        let text = "#separator:tab\n#html:true\n#tags column:3\nHauptstadt von Frankreich?\tParis\tgeo\n\"Mehrzeilig\nFrage\"\t\"<b>fett</b><br>und &amp; mehr\"\n\nNur ein Feld\n"
        let cards = AnkiTextImport.cards(from: text)
        #expect(cards.count == 2)
        #expect(cards[0] == .init(front: "Hauptstadt von Frankreich?", back: "Paris"))
        #expect(cards[1] == .init(front: "Mehrzeilig\nFrage", back: "fett\nund & mehr"))
    }

    @Test func otherSeparatorAndPlainText() {
        let cards = AnkiTextImport.cards(from: "#separator:semicolon\n#html:false\nA;B\n\"x;y\";\"z \"\"q\"\"\"\n")
        #expect(cards == [.init(front: "A", back: "B"), .init(front: "x;y", back: "z \"q\"")])
    }
}
