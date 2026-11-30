import Foundation
import Observation
import OrganizerCore

/// Abgehakte Gebete. Bewusst nur auf diesem Mac gespeichert (Application Support), nicht im Vault –
/// der wird oft synchronisiert oder geteilt.
@Observable
final class PrayerLogStore {
    private(set) var log: PrayerLog
    private(set) var lastError: String?
    private let fileURL: URL?

    /// - Parameter fileURL: `nil` hält das Protokoll nur im Speicher (Previews).
    init(fileURL: URL?) {
        self.fileURL = fileURL
        guard let fileURL else {
            log = PrayerLog()
            return
        }
        do {
            log = try JSONDecoder().decode(PrayerLog.self, from: Data(contentsOf: fileURL))
        } catch CocoaError.fileReadNoSuchFile {
            log = PrayerLog()
        } catch {
            log = PrayerLog()
            lastError = L("Abgehakte Gebete konnten nicht gelesen werden: \(localizedMessage(error))")
        }
    }

    static var defaultFileURL: URL {
        URL.applicationSupportDirectory
            .appending(path: "Organizer", directoryHint: .isDirectory)
            .appending(path: "prayer-log.json")
    }

    func isDone(_ prayer: Prayer, on date: Date = .now) -> Bool {
        log.isDone(prayer, on: date)
    }

    func toggle(_ prayer: Prayer, on date: Date = .now) {
        log.toggle(prayer, on: date)
        save()
    }

    func set(_ prayer: Prayer, done: Bool, on date: Date = .now) {
        log.set(prayer, done: done, on: date)
        save()
    }

    private func save() {
        guard let fileURL else { return }
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(log).write(to: fileURL, options: .atomic)
            lastError = nil
        } catch {
            lastError = L("Abgehakte Gebete konnten nicht gespeichert werden: \(localizedMessage(error))")
        }
    }
}
