import AppKit
import OrganizerCore
import SwiftUI

/// Feedback senden: als Mail-Entwurf an die Adresse aus der Info.plist (`OrganizerFeedbackEmail`)
/// oder als GitHub-Issue. Organizer selbst verschickt nichts – das übernehmen Mailprogramm bzw. Browser.
struct FeedbackSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var kind: Feedback.Kind = .wish
    @State private var message = ""
    @FocusState private var messageFocused: Bool

    static let repository = "Pascal12892/Organizer"

    static var feedbackAddress: String? {
        guard let address = Bundle.main.object(forInfoDictionaryKey: "OrganizerFeedbackEmail") as? String,
              address.contains("@") else { return nil }
        return address
    }

    private var feedback: Feedback {
        let info = Bundle.main.infoDictionary
        let os = ProcessInfo.processInfo.operatingSystemVersion
        return Feedback(kind: kind, message: message,
                        appVersion: info?["CFBundleShortVersionString"] as? String ?? "?",
                        build: info?["CFBundleVersion"] as? String ?? "?",
                        systemVersion: "\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)")
    }

    private var hasMessage: Bool { !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Feedback senden").font(.title2.weight(.semibold))
            Text("Fehler gefunden, eine Idee oder einfach Lob? Schreib kurz, worum es geht.")
                .foregroundStyle(.secondary)

            Picker("Art", selection: $kind) {
                Text("Wunsch").tag(Feedback.Kind.wish)
                Text("Fehler").tag(Feedback.Kind.bug)
                Text("Frage").tag(Feedback.Kind.question)
                Text("Lob").tag(Feedback.Kind.praise)
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            TextEditor(text: $message)
                .font(.body)
                .frame(minHeight: 140)
                .scrollContentBackground(.hidden)
                .padding(6)
                .background(RoundedRectangle(cornerRadius: 6).fill(.background))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.separator))
                .focused($messageFocused)

            Text(L("Mitgeschickt werden nur Organizer- und macOS-Version (\(feedback.appVersion), macOS \(feedback.systemVersion)) – keine Notizen, Aufgaben oder Termine."))
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack {
                Button("Abbrechen") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button("Auf GitHub melden …") { open(feedback.githubIssueURL(repository: Self.repository)) }
                    .disabled(!hasMessage)
                    .help("Öffnet ein vorausgefülltes Issue im Browser (GitHub-Konto nötig, öffentlich sichtbar)")
                if let address = Self.feedbackAddress {
                    Button("Per Mail senden …") { open(feedback.mailURL(to: address)) }
                        .keyboardShortcut(.defaultAction)
                        .buttonStyle(.borderedProminent)
                        .disabled(!hasMessage)
                        .help("Öffnet einen fertigen Entwurf in deinem Mailprogramm – du schickst ihn selbst ab")
                }
            }
        }
        .padding(20)
        .frame(width: 520)
        .onAppear { messageFocused = true }
    }

    private func open(_ url: URL?) {
        guard let url else { return }
        NSWorkspace.shared.open(url)
        dismiss()
    }
}
