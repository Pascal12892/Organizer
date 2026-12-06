import Foundation

/// Feedback ohne Server: als vorausgefüllter Mail-Entwurf (mailto:) oder als GitHub-Issue im Browser.
public struct Feedback: Sendable, Hashable {
    public enum Kind: String, CaseIterable, Sendable, Hashable {
        case bug, wish, praise, question

        /// Kurzform für Betreff und Issue-Titel (deutsch, wie die Release-Notizen).
        public var subjectPrefix: String {
            switch self {
            case .bug: "Fehler"
            case .wish: "Wunsch"
            case .praise: "Lob"
            case .question: "Frage"
            }
        }

        /// Passendes Label im GitHub-Repository.
        public var githubLabel: String {
            switch self {
            case .bug: "bug"
            case .wish: "enhancement"
            case .praise, .question: "question"
            }
        }
    }

    public var kind: Kind
    public var message: String
    public var appVersion: String
    public var build: String
    public var systemVersion: String

    public init(kind: Kind, message: String, appVersion: String, build: String, systemVersion: String) {
        self.kind = kind
        self.message = message
        self.appVersion = appVersion
        self.build = build
        self.systemVersion = systemVersion
    }

    /// Erste Zeile der Nachricht, gekürzt – für Betreff und Titel.
    public var summary: String {
        let first = message.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: "\n", omittingEmptySubsequences: true).first.map(String.init) ?? ""
        let short = first.count > 60 ? String(first.prefix(57)) + "…" : first
        return kind.subjectPrefix + (short.isEmpty ? "" : ": " + short)
    }

    /// Nachricht plus technische Angaben (keine persönlichen Daten, keine Inhalte aus dem Vault).
    public var body: String {
        message.trimmingCharacters(in: .whitespacesAndNewlines)
            + "\n\n---\nOrganizer \(appVersion) (Build \(build)) · macOS \(systemVersion)"
    }

    /// `mailto:`-Link mit Betreff und Text. `nil` ohne gültige Adresse.
    public func mailURL(to address: String) -> URL? {
        let address = address.trimmingCharacters(in: .whitespaces)
        guard address.contains("@"), !address.contains(" ") else { return nil }
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = address
        components.queryItems = [
            URLQueryItem(name: "subject", value: "[Organizer] " + summary),
            URLQueryItem(name: "body", value: body),
        ]
        return components.url
    }

    /// Längste Nachricht, die noch sicher in eine Adresszeile passt.
    static let maximumIssueBody = 6000

    /// Neues Issue im Repository, vorausgefüllt mit Titel, Text und Label.
    public func githubIssueURL(repository: String) -> URL? {
        var text = body
        if text.count > Self.maximumIssueBody {
            text = String(text.prefix(Self.maximumIssueBody)) + "\n\n[gekürzt]"
        }
        var components = URLComponents(string: "https://github.com/\(repository)/issues/new")
        components?.queryItems = [
            URLQueryItem(name: "title", value: summary),
            URLQueryItem(name: "body", value: text),
            URLQueryItem(name: "labels", value: kind.githubLabel),
        ]
        return components?.url
    }
}
