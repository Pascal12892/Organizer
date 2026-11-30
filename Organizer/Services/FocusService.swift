import AppKit
import Observation
import OrganizerCore
@preconcurrency import UserNotifications

/// Fokus-Timer für eine Aufgabe. Die Zeit landet beim Beenden als Zeile in `_Organizer/Fokus/<Monat>.md`,
/// die Aufgabe selbst bleibt unverändert. Läuft nur, solange Organizer geöffnet ist.
@Observable
final class FocusService {
    struct Session: Equatable {
        var taskID: String
        var relativePath: String
        var rawLine: String
        var title: String
        var start: Date
        var end: Date

        var duration: TimeInterval { end.timeIntervalSince(start) }
    }

    /// Angebotene Längen im Menü „Fokus starten“.
    static let choices = [15, 25, 45, 60, 90]
    private static let notificationID = "focus.end"

    private let vault: VaultService
    private(set) var session: Session?
    /// Wird während einer Sitzung jede Sekunde aktualisiert, damit Anzeigen mitlaufen.
    private(set) var now = Date.now
    var lastError: String?
    @ObservationIgnored private var ticker: Task<Void, Never>?

    init(vault: VaultService) {
        self.vault = vault
    }

    var isRunning: Bool { session != nil }

    var remaining: TimeInterval {
        guard let session else { return 0 }
        return max(session.end.timeIntervalSince(now), 0)
    }

    var progress: Double {
        guard let session, session.duration > 0 else { return 0 }
        return min(max(now.timeIntervalSince(session.start) / session.duration, 0), 1)
    }

    /// `24:59` bzw. `1:04:59`
    static func clock(_ interval: TimeInterval) -> String {
        let seconds = Int(interval.rounded(.up))
        let h = seconds / 3600, m = (seconds % 3600) / 60, s = seconds % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
    }

    func isFocusing(on task: TaskItem) -> Bool {
        guard let session else { return false }
        return session.taskID == task.id || (session.relativePath == task.relativePath && session.rawLine == task.rawLine)
    }

    // MARK: - Steuern

    /// Startet eine Sitzung. Läuft schon eine, wird sie vorher beendet und ihre Zeit gespeichert.
    func start(_ task: TaskItem, minutes: Int) {
        if session != nil { stop() }
        let start = Date.now
        session = Session(taskID: task.id, relativePath: task.relativePath, rawLine: task.rawLine,
                          title: task.title.isEmpty ? L("Ohne Titel") : task.displayTitle,
                          start: start, end: start.addingTimeInterval(TimeInterval(max(minutes, 1) * 60)))
        now = start
        scheduleEndNotification()
        startTicker()
    }

    /// Verlängert die laufende Sitzung.
    func extend(byMinutes minutes: Int) {
        guard var session else { return }
        session.end = max(session.end, .now).addingTimeInterval(TimeInterval(minutes * 60))
        self.session = session
        scheduleEndNotification()
    }

    /// Beendet die Sitzung vorzeitig. Gespeichert wird die bisher verstrichene Zeit (ab einer Minute).
    func stop() {
        guard let session else { return }
        finish(session, at: min(.now, session.end))
    }

    /// Bricht ab, ohne etwas zu speichern.
    func cancel() {
        ticker?.cancel()
        session = nil
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.notificationID])
    }

    // MARK: - Intern

    private func startTicker() {
        ticker?.cancel()
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self, !Task.isCancelled, let session = self.session else { return }
                self.now = .now
                if self.now >= session.end {
                    // Die Mitteilung zum Ende bleibt stehen: Sie meldet, dass die Zeit um ist.
                    self.finish(session, at: session.end, keepsNotification: true)
                    return
                }
            }
        }
    }

    private func finish(_ session: Session, at end: Date, keepsNotification: Bool = false) {
        ticker?.cancel()
        self.session = nil
        if !keepsNotification {
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.notificationID])
        }
        let minutes = Int((end.timeIntervalSince(session.start) / 60).rounded())
        guard minutes >= 1 else { return }
        log(FocusEntry(start: session.start, minutes: minutes, title: session.title,
                       noteTarget: FocusLog.noteTarget(forPath: session.relativePath)))
    }

    private func log(_ entry: FocusEntry) {
        guard let root = vault.rootURL else { return }
        let writer = VaultWriter(root: root)
        let path = FocusLog.path(for: entry.start)
        do {
            try writer.appendLine(path, line: FocusLog.line(for: entry), header: FocusLog.header(for: entry.start))
            lastError = nil
            Task { await vault.refresh(paths: [path]) }
        } catch {
            lastError = L("Fokuszeit konnte nicht gespeichert werden: \(localizedMessage(error))")
        }
    }

    /// Mitteilung zum Ende, auch wenn Organizer im Hintergrund ist. Ohne Erlaubnis bleibt es beim Ton.
    private func scheduleEndNotification() {
        guard let session else { return }
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.notificationID])
        let content = UNMutableNotificationContent()
        content.title = L("Fokuszeit vorbei")
        content.body = session.title
        content.sound = .default
        let interval = max(session.end.timeIntervalSinceNow, 1)
        let request = UNNotificationRequest(identifier: Self.notificationID, content: content,
                                            trigger: UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false))
        Task {
            let status = await center.notificationSettings().authorizationStatus
            if status == .notDetermined {
                _ = try? await center.requestAuthorization(options: [.alert, .sound])
            }
            try? await center.add(request)
        }
    }

    // MARK: - Auswerten

    /// Alle Einträge im Zeitraum aus den Monatsdateien.
    func entries(in interval: DateInterval) -> [FocusEntry] {
        guard let root = vault.rootURL else { return [] }
        let writer = VaultWriter(root: root)
        return FocusLog.paths(covering: interval).flatMap { path -> [FocusEntry] in
            guard let content = try? writer.read(path) else { return [] }
            return FocusLog.entries(in: content)
        }
        .filter { interval.start <= $0.start && $0.start < interval.end }
    }
}
