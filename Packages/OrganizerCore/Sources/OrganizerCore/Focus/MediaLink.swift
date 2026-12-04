import Foundation

/// Ein Link für Musik im Fokus: Spotify wird über die Spotify-App gesteuert, alles andere im Browser geöffnet.
public enum MediaLink: Sendable, Hashable {
    /// Spotify-URI wie `spotify:playlist:37i9dQZF1DX8NTLI2TtZa6`.
    case spotify(uri: String, kind: String)
    /// Andere Seite (z. B. YouTube), wird im Browser geöffnet.
    case web(URL)

    static let spotifyKinds: Set<String> = ["playlist", "album", "track", "artist", "show", "episode"]

    /// Erkennt `https://open.spotify.com/(intl-de/)playlist/<id>?si=…`, `spotify:playlist:<id>` und Webadressen.
    public static func parse(_ text: String) -> MediaLink? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if trimmed.lowercased().hasPrefix("spotify:") {
            let parts = trimmed.split(separator: ":").map(String.init)
            guard parts.count == 3, spotifyKinds.contains(parts[1].lowercased()), isSpotifyID(parts[2]) else { return nil }
            return .spotify(uri: "spotify:\(parts[1].lowercased()):\(parts[2])", kind: parts[1].lowercased())
        }

        guard let url = URL(string: trimmed), let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
              let host = url.host()?.lowercased(), host.contains(".") else { return nil }

        if host == "open.spotify.com" || host == "play.spotify.com" {
            // Pfad z. B. /intl-de/playlist/<id>
            let parts = url.pathComponents.filter { $0 != "/" && !$0.lowercased().hasPrefix("intl-") }
            guard parts.count >= 2, spotifyKinds.contains(parts[0].lowercased()), isSpotifyID(parts[1]) else { return nil }
            return .spotify(uri: "spotify:\(parts[0].lowercased()):\(parts[1])", kind: parts[0].lowercased())
        }
        return .web(url)
    }

    private static func isSpotifyID(_ id: String) -> Bool {
        id.count >= 10 && id.count <= 40 && id.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) }
    }

    public var isSpotify: Bool {
        if case .spotify = self { return true }
        return false
    }
}
