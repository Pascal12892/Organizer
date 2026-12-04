import Foundation
import Testing
@testable import OrganizerCore

@Suite("Playlist-Links")
struct MediaLinkTests {
    @Test func recognizesSpotify() {
        #expect(MediaLink.parse("https://open.spotify.com/playlist/37i9dQZF1DX8NTLI2TtZa6?si=abc123")
                == .spotify(uri: "spotify:playlist:37i9dQZF1DX8NTLI2TtZa6", kind: "playlist"))
        #expect(MediaLink.parse(" https://open.spotify.com/intl-de/album/4aawyAB9vmqN3uQ7FjRGTy ")
                == .spotify(uri: "spotify:album:4aawyAB9vmqN3uQ7FjRGTy", kind: "album"))
        #expect(MediaLink.parse("spotify:playlist:37i9dQZF1DX8NTLI2TtZa6")?.isSpotify == true)
        #expect(MediaLink.parse("https://open.spotify.com/user/xyz") == nil)
        #expect(MediaLink.parse("spotify:playlist:kaputt!") == nil)
    }

    @Test func otherLinksOpenInBrowser() {
        let youtube = "https://www.youtube.com/watch?v=72YoraTjNI0&list=RD72YoraTjNI0&start_radio=1&t=2557s"
        #expect(MediaLink.parse(youtube) == .web(URL(string: youtube)!))
        #expect(MediaLink.parse("") == nil)
        #expect(MediaLink.parse("keine adresse") == nil)
        #expect(MediaLink.parse("file:///etc/passwd") == nil)
    }
}
