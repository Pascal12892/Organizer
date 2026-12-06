import Foundation
import Testing
@testable import OrganizerCore

@Suite("Feedback")
struct FeedbackTests {
    let feedback = Feedback(kind: .bug, message: "Widget zeigt nichts an\nNach dem Update auf 2.5 bleibt es leer.",
                            appVersion: "2.6", build: "260", systemVersion: "26.2")

    @Test func summaryAndBody() {
        #expect(feedback.summary == "Fehler: Widget zeigt nichts an")
        #expect(feedback.body.hasSuffix("---\nOrganizer 2.6 (Build 260) · macOS 26.2"))
        let long = Feedback(kind: .wish, message: String(repeating: "a", count: 100), appVersion: "1", build: "1", systemVersion: "1")
        #expect(long.summary.count == "Wunsch: ".count + 58)
    }

    @Test func mailLink() throws {
        let url = try #require(feedback.mailURL(to: "feedback@example.org"))
        #expect(url.scheme == "mailto")
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(components.path == "feedback@example.org")
        #expect(components.queryItems?.first { $0.name == "subject" }?.value == "[Organizer] Fehler: Widget zeigt nichts an")
        #expect(components.queryItems?.first { $0.name == "body" }?.value == feedback.body)
        #expect(feedback.mailURL(to: "") == nil)
        #expect(feedback.mailURL(to: "kein adresse") == nil)
    }

    @Test func githubLink() throws {
        let url = try #require(feedback.githubIssueURL(repository: "Pascal12892/Organizer"))
        #expect(url.absoluteString.hasPrefix("https://github.com/Pascal12892/Organizer/issues/new?"))
        let items = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
        #expect(items.first { $0.name == "labels" }?.value == "bug")
        #expect(items.first { $0.name == "title" }?.value == "Fehler: Widget zeigt nichts an")
        let huge = Feedback(kind: .wish, message: String(repeating: "x", count: 10_000), appVersion: "1", build: "1", systemVersion: "1")
        let body = try #require(URLComponents(url: huge.githubIssueURL(repository: "a/b")!, resolvingAgainstBaseURL: false)?
            .queryItems?.first { $0.name == "body" }?.value)
        #expect(body.hasSuffix("[gekürzt]"))
    }
}
