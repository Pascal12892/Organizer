import OrganizerCore
import SwiftUI
import UniformTypeIdentifiers

/// Karteikarten lernen: Stapelübersicht oder laufende Sitzung.
struct LearnView: View {
    @Environment(AppModel.self) private var model
    @State private var isShowingNewCard = false
    @State private var importResult: String?

    var body: some View {
        Group {
            if model.flashcards.session != nil {
                StudyView()
            } else {
                deckList
            }
        }
        .navigationTitle("Lernen")
        .toolbar {
            ToolbarItemGroup {
                Button("Neue Karte", systemImage: "plus.rectangle.on.rectangle") { isShowingNewCard = true }
                    .disabled(model.vault.state != .ready)
                    .help("Neue Karteikarte anlegen")
                Button("Aus Anki importieren …", systemImage: "square.and.arrow.down") { importFromAnki() }
                    .disabled(model.vault.state != .ready)
                    .help("Anki-Export „Notizen als Klartext“ (.txt) importieren")
            }
        }
        .sheet(isPresented: $isShowingNewCard) { NewCardSheet() }
        .alert("Import", isPresented: Binding(get: { importResult != nil }, set: { if !$0 { importResult = nil } })) {
            Button("OK") { importResult = nil }
        } message: {
            Text(importResult ?? "")
        }
    }

    // MARK: - Stapel

    @ViewBuilder
    private var deckList: some View {
        let decks = model.flashcards.decks()
        if decks.isEmpty {
            ContentUnavailableView {
                Label("Noch keine Karteikarten", systemImage: "rectangle.on.rectangle.angled")
            } description: {
                Text("Karten stehen in Notizen mit dem Tag #flashcards – eine Karte pro Zeile als „Frage::Antwort“. Das ist das Format des Obsidian-Plugins „Spaced Repetition“, du kannst also auch in Obsidian lernen.")
            } actions: {
                Button("Erste Karte anlegen …") { isShowingNewCard = true }
                    .buttonStyle(.borderedProminent)
                Button("Aus Anki importieren …") { importFromAnki() }
            }
        } else {
            List {
                Section {
                    let due = decks.reduce(0) { $0 + $1.due }
                    let new = min(decks.reduce(0) { $0 + $1.new }, model.flashcards.newCardsLeftToday)
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(due + new == 0 ? L("Für heute ist alles gelernt.") : L("Heute: \(due) fällig, \(new) neu"))
                                .font(.title3.weight(.semibold))
                            Text(L("Bis zu \(model.settings.settings.flashcardNewPerDay) neue Karten pro Tag"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Alle lernen", systemImage: "play.fill") { model.flashcards.start(deck: nil) }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.large)
                            .disabled(due + new == 0)
                            .keyboardShortcut(.return, modifiers: [.command])
                    }
                    .padding(.vertical, 6)
                }
                Section("Stapel") {
                    ForEach(decks) { deck in
                        DeckRow(deck: deck)
                    }
                }
                Section {
                    Stepper(value: Binding(
                        get: { model.settings.settings.flashcardNewPerDay },
                        set: { value in model.settings.update { $0.flashcardNewPerDay = value } }
                    ), in: 0...200, step: 5) {
                        LabeledContent("Neue Karten pro Tag", value: "\(model.settings.settings.flashcardNewPerDay)")
                    }
                } footer: {
                    Text("Karten stehen als „Frage::Antwort“ (beide Richtungen: „:::“) oder mehrzeilig mit einer Zeile „?“ in Notizen mit #flashcards. Der Lernstand wird als Kommentar hinter die Karte geschrieben – kompatibel mit dem Obsidian-Plugin „Spaced Repetition“.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .listStyle(.inset)
        }
    }

    // MARK: - Import

    private func importFromAnki() {
        let panel = NSOpenPanel()
        panel.title = L("Anki-Export importieren")
        panel.message = L("In Anki: Datei › Exportieren › „Notizen als Klartext (.txt)“. Jede Notiz wird eine Karte (Vorderseite::Rückseite).")
        panel.prompt = L("Importieren")
        panel.allowedContentTypes = [.plainText, UTType(filenameExtension: "tsv") ?? .plainText]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let text = try String(contentsOf: url, encoding: .utf8)
            let cards = AnkiTextImport.cards(from: text)
            guard !cards.isEmpty else {
                importResult = L("In der Datei wurden keine Karten gefunden. Exportiere in Anki „Notizen als Klartext“ mit mindestens zwei Feldern.")
                return
            }
            let path = try model.flashcards.createDeck(named: url.deletingPathExtension().lastPathComponent, cards: cards)
            importResult = L("\(cards.count) Karten importiert nach „\(path)“.")
        } catch {
            importResult = L("Import fehlgeschlagen: \(localizedMessage(error))")
        }
    }
}

private struct DeckRow: View {
    @Environment(AppModel.self) private var model
    let deck: FlashcardService.Deck

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "rectangle.stack")
                .foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(deck.name).font(.headline)
                Text(L("\(deck.total) Karten · \(deck.notePaths.joined(separator: ", "))"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            Text(L("\(deck.new) neu")).foregroundStyle(deck.new > 0 ? .blue : .secondary).monospacedDigit()
            Text(L("\(deck.due) fällig")).foregroundStyle(deck.due > 0 ? .green : .secondary).monospacedDigit()
            Button("Lernen") { model.flashcards.start(deck: deck.name) }
                .disabled(deck.due == 0 && (deck.new == 0 || model.flashcards.newCardsLeftToday == 0))
        }
        .padding(.vertical, 4)
        .contextMenu {
            ForEach(deck.notePaths, id: \.self) { path in
                Button(L("„\((path as NSString).lastPathComponent)“ öffnen")) { model.openNote(atPath: path) }
            }
        }
    }
}

// MARK: - Abfrage

private struct StudyView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.undoManager) private var undoManager

    var body: some View {
        let service = model.flashcards
        VStack(spacing: 0) {
            if let session = service.session, let card = session.current {
                header(session)
                Divider()
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        Text(card.deck)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        CardText(text: card.question)
                            .font(.title2)
                        if service.showsAnswer {
                            Divider()
                            CardText(text: card.answer)
                                .font(.title3)
                                .transition(.opacity)
                        }
                    }
                    .frame(maxWidth: 720, alignment: .leading)
                    .padding(32)
                    .frame(maxWidth: .infinity)
                }
                Divider()
                buttons(card)
                    .padding(16)
            } else {
                finished
            }
        }
    }

    private func header(_ session: StudySession) -> some View {
        HStack {
            Text(L("Noch \(session.remaining)"))
                .monospacedDigit()
            if session.reviewed > 0 {
                Text(L("· \(session.reviewed) gelernt")).foregroundStyle(.secondary)
            }
            Spacer()
            if let card = session.current {
                Button("In Notiz zeigen", systemImage: "doc.text") { model.openNote(atPath: card.relativePath) }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help("Notiz mit dieser Karte öffnen")
            }
            Button("Beenden") { model.flashcards.end() }
                .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    @ViewBuilder
    private func buttons(_ card: Flashcard) -> some View {
        let service = model.flashcards
        if service.showsAnswer {
            let preview = service.preview(card)
            HStack(spacing: 12) {
                ForEach(CardRating.allCases, id: \.self) { rating in
                    Button {
                        withAnimation(.snappy) { service.answer(rating, undoManager: undoManager) }
                    } label: {
                        VStack(spacing: 2) {
                            Text(rating.title).fontWeight(.semibold)
                            Text(rating == .again ? L("gleich nochmal") : CardScheduler.intervalText(preview[rating] ?? 1))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                    }
                    .tint(rating.tint)
                    .keyboardShortcut(KeyEquivalent(Character("\(rating.rawValue)")), modifiers: [])
                    .help(L("Taste \(rating.rawValue)"))
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        } else {
            Button {
                withAnimation(.snappy) { service.showsAnswer = true }
            } label: {
                Text("Antwort zeigen").frame(maxWidth: 320)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.space, modifiers: [])
            .frame(maxWidth: .infinity)
        }
    }

    private var finished: some View {
        let session = model.flashcards.session
        return ContentUnavailableView {
            Label("Geschafft!", systemImage: "checkmark.seal")
        } description: {
            Text(L("\(session?.reviewed ?? 0) Karten gelernt, \(session?.againCount ?? 0) davon nochmal."))
        } actions: {
            Button("Zur Übersicht") { model.flashcards.end() }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.return, modifiers: [])
        }
    }
}

/// Karteninhalt mit einfachem Markdown (fett, kursiv, Code, Links); `<br>` und Wikilinks werden lesbar.
private struct CardText: View {
    let text: String

    var body: some View {
        let prepared = TaskLine.displayTitle(text)
            .replacingOccurrences(of: "<br>", with: "\n", options: .caseInsensitive)
            .replacingOccurrences(of: "<br/>", with: "\n", options: .caseInsensitive)
        let attributed = (try? AttributedString(markdown: prepared, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(prepared)
        Text(attributed)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private extension CardRating {
    var title: String {
        switch self {
        case .again: L("Nochmal")
        case .hard: L("Schwer")
        case .good: L("Gut")
        case .easy: L("Leicht")
        }
    }

    var tint: Color {
        switch self {
        case .again: .red
        case .hard: .orange
        case .good: .green
        case .easy: .blue
        }
    }
}
