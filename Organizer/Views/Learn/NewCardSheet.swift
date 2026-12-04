import OrganizerCore
import SwiftUI

/// Neue Karteikarte: Stapel wählen (oder neu anlegen), Frage und Antwort. Bleibt offen für die nächste Karte.
struct NewCardSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.undoManager) private var undoManager
    @State private var deckPath = ""
    @State private var newDeckName = ""
    @State private var question = ""
    @State private var answer = ""
    @State private var reversed = false
    @State private var added = 0
    @FocusState private var questionFocused: Bool

    private static let newDeckTag = "__new__"

    private var deckNotes: [Note] {
        model.vault.notes.filter(FlashcardParser.isDeck)
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    private var canAdd: Bool {
        !question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && (deckPath != Self.newDeckTag || !newDeckName.trimmingCharacters(in: .whitespaces).isEmpty)
            && !deckPath.isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Neue Karteikarte").font(.title2.weight(.semibold))
            Form {
                Picker("Stapel", selection: $deckPath) {
                    ForEach(deckNotes) { note in
                        Text(verbatim: FlashcardParser.deckName(for: note)).tag(note.relativePath)
                    }
                    if !deckNotes.isEmpty { Divider() }
                    Text("Neuer Stapel …").tag(Self.newDeckTag)
                }
                if deckPath == Self.newDeckTag {
                    TextField("Name des Stapels", text: $newDeckName, prompt: Text("z. B. Statistik"))
                }
                TextField("Frage", text: $question, axis: .vertical)
                    .lineLimit(2...6)
                    .focused($questionFocused)
                TextField("Antwort", text: $answer, axis: .vertical)
                    .lineLimit(2...8)
                Toggle("In beide Richtungen lernen", isOn: $reversed)
            }
            .formStyle(.grouped)

            HStack {
                if added > 0 {
                    Label(L("\(added) hinzugefügt"), systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                }
                Spacer()
                Button("Fertig") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Hinzufügen", action: add)
                    .keyboardShortcut(.return, modifiers: [.command])
                    .buttonStyle(.borderedProminent)
                    .disabled(!canAdd)
            }
        }
        .padding(20)
        .frame(width: 520)
        .onAppear {
            deckPath = deckNotes.first?.relativePath ?? Self.newDeckTag
            questionFocused = true
        }
    }

    private func add() {
        var path = deckPath
        if path == Self.newDeckTag {
            do {
                path = try model.flashcards.createDeck(named: newDeckName)
            } catch {
                model.flashcards.lastError = L("Stapel konnte nicht angelegt werden: \(localizedMessage(error))")
                return
            }
        }
        if model.flashcards.add(question: question, answer: answer, reversed: reversed, to: path, undoManager: undoManager) {
            added += 1
            deckPath = path
            newDeckName = ""
            question = ""
            answer = ""
            questionFocused = true
        }
    }
}
