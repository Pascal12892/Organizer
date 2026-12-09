import AppKit
import Observation
import OrganizerCore
@preconcurrency import UserNotifications

/// Pomodoro-Timer: Fokus-Runden und Pausen nach eigenen Einstellungen, optional mit Hintergrundklang.
/// Fokuszeit landet als Zeile in `_Organizer/Fokus/<Monat>.md`; die Aufgabe selbst bleibt unverändert.
/// Läuft nur, solange Organizer geöffnet ist.
@Observable
final class FocusService {
    /// Die Aufgabe, an der gearbeitet wird (optional – Fokus geht auch ohne).
    struct TaskRef: Equatable {
        var id: String
        var relativePath: String
        var rawLine: String
        var title: String
    }

    struct Session: Equatable {
        var task: TaskRef?
        var phase: PomodoroPhase
        var start: Date
        var end: Date
        /// Gesetzt, solange angehalten.
        var pausedAt: Date?

        var duration: TimeInterval { end.timeIntervalSince(start) }
        var title: String { task?.title ?? L("Fokus") }
    }

    /// Angebotene Längen im Menü „Fokus starten“.
    static let choices = [15, 25, 45, 60, 90]
    private static let notificationID = "focus.end"

    private let vault: VaultService
    private let settings: SettingsStore
    let sound = FocusSoundPlayer()
    private let chime = FocusChime()

    private(set) var session: Session?
    /// Nächste Phase, die auf einen Klick wartet (wenn sie nicht automatisch startet).
    private(set) var waiting: PomodoroPhase?
    /// Abgeschlossene Fokus-Runden im aktuellen Zyklus.
    private(set) var completedRounds = 0
    /// Aufgabe des laufenden Zyklus – bleibt über Pausen hinweg erhalten.
    private(set) var cycleTask: TaskRef?
    /// Wird jede Sekunde aktualisiert, damit Anzeigen mitlaufen.
    private(set) var now = Date.now
    var lastError: String?
    @ObservationIgnored private var ticker: Task<Void, Never>?

    init(vault: VaultService, settings: SettingsStore) {
        self.vault = vault
        self.settings = settings
    }

    var plan: PomodoroPlan { settings.settings.pomodoro }
    var isRunning: Bool { session != nil }
    var isPaused: Bool { session?.pausedAt != nil }
    /// Läuft gerade ein Zyklus (Phase aktiv oder wartet auf den nächsten Schritt)?
    var isActive: Bool { session != nil || waiting != nil }

    var remaining: TimeInterval {
        guard let session else { return 0 }
        return max(session.end.timeIntervalSince(session.pausedAt ?? now), 0)
    }

    var progress: Double {
        guard let session, session.duration > 0 else { return 0 }
        return min(max((session.pausedAt ?? now).timeIntervalSince(session.start) / session.duration, 0), 1)
    }

    /// `24:59` bzw. `1:04:59`
    static func clock(_ interval: TimeInterval) -> String {
        let seconds = Int(interval.rounded(.up))
        let h = seconds / 3600, m = (seconds % 3600) / 60, s = seconds % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
    }

    func isFocusing(on task: TaskItem) -> Bool {
        guard isActive, let ref = cycleTask else { return false }
        return ref.id == task.id || (ref.relativePath == task.relativePath && ref.rawLine == task.rawLine)
    }

    static func phaseTitle(_ phase: PomodoroPhase) -> String {
        switch phase {
        case .focus: L("Fokus")
        case .shortBreak: L("Kurze Pause")
        case .longBreak: L("Lange Pause")
        }
    }

    // MARK: - Steuern

    /// Startet einen neuen Zyklus mit einer Fokus-Runde. Läuft schon einer, wird seine Fokuszeit vorher gespeichert.
    /// - Parameter minutes: abweichende Länge nur für diese Runde.
    func start(_ task: TaskItem?, minutes: Int? = nil) {
        if isActive { stop() }
        cycleTask = task.map {
            TaskRef(id: $0.id, relativePath: $0.relativePath, rawLine: $0.rawLine,
                    title: $0.title.isEmpty ? L("Ohne Titel") : $0.displayTitle)
        }
        completedRounds = 0
        begin(.focus, minutes: minutes)
    }

    /// Startet die wartende Phase.
    func startWaiting() {
        guard let phase = waiting else { return }
        begin(phase)
    }

    /// Springt zur nächsten Phase. Eine übersprungene Fokus-Runde zählt mit ihrer bisherigen Zeit.
    func skip() {
        if let session {
            complete(session, at: min(session.pausedAt ?? .now, session.end), natural: false)
        } else if waiting != nil {
            // Wartende Pause auslassen bzw. wartende Runde sofort starten: weiter mit Fokus.
            begin(.focus)
        }
    }

    func pause() {
        guard var session, session.pausedAt == nil else { return }
        session.pausedAt = .now
        self.session = session
        ticker?.cancel()
        removeNotification()
        sound.stop()
    }

    func resume() {
        guard var session, let pausedAt = session.pausedAt else { return }
        let pausedFor = Date.now.timeIntervalSince(pausedAt)
        session.start += pausedFor
        session.end += pausedFor
        session.pausedAt = nil
        self.session = session
        now = .now
        scheduleNotification()
        updateSound()
        startTicker()
    }

    /// Setzt die Restzeit der laufenden Phase (z. B. beim Drehen am Ring), mindestens eine Minute.
    func setRemaining(minutes: Int) {
        guard var session else { return }
        session.end = (session.pausedAt ?? .now).addingTimeInterval(TimeInterval(max(minutes, 1) * 60))
        self.session = session
        now = .now
        if session.pausedAt == nil { scheduleNotification() }
    }

    /// Verlängert die laufende Phase.
    func extend(byMinutes minutes: Int) {
        guard var session else { return }
        session.end = max(session.end, session.pausedAt ?? .now).addingTimeInterval(TimeInterval(minutes * 60))
        self.session = session
        if session.pausedAt == nil { scheduleNotification() }
    }

    /// Beendet den Zyklus. Eine laufende Fokus-Runde wird mit der bisherigen Zeit gespeichert (ab einer Minute).
    func stop() {
        ticker?.cancel()
        removeNotification()
        if let session, session.phase == .focus {
            log(session, until: min(session.pausedAt ?? .now, session.end))
        }
        session = nil
        waiting = nil
        cycleTask = nil
        completedRounds = 0
        sound.stop()
    }

    /// Klang an die Einstellungen anpassen (z. B. nach einem Wechsel in der Fokus-Ansicht).
    func updateSound() {
        let settings = settings.settings
        guard let session, session.pausedAt == nil, !session.phase.isBreak || settings.soundDuringBreaks else {
            sound.stop()
            return
        }
        sound.play(settings.focusSound, volume: settings.soundVolume, musicFolder: settings.musicFolderBookmark, link: settings.focusLink)
    }

    // MARK: - Intern

    private func begin(_ phase: PomodoroPhase, minutes: Int? = nil) {
        let start = Date.now
        let length = minutes ?? plan.minutes(for: phase)
        session = Session(task: cycleTask, phase: phase, start: start,
                          end: start.addingTimeInterval(TimeInterval(max(length, 1) * 60)))
        waiting = nil
        now = start
        // Jede Phase beginnt mit der Glocke – egal ob von selbst, per Knopf oder beim Überspringen.
        ringChime(for: phase)
        scheduleNotification()
        updateSound()
        startTicker()
    }

    private func ringChime(for phase: PomodoroPhase) {
        guard settings.settings.chimeOnPhaseChange else { return }
        chime.play(phase.isBreak ? .breakStarts : .focusStarts)
    }

    private func startTicker() {
        ticker?.cancel()
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self, !Task.isCancelled, let session = self.session, session.pausedAt == nil else { return }
                self.now = .now
                if self.now >= session.end {
                    self.complete(session, at: session.end, natural: true)
                    return
                }
            }
        }
    }

    /// Phase ist vorbei (abgelaufen oder übersprungen): speichern und die nächste vorbereiten.
    private func complete(_ session: Session, at end: Date, natural: Bool) {
        ticker?.cancel()
        // Bei natürlichem Ende bleibt die Mitteilung stehen: Sie meldet, dass die Zeit um ist.
        if !natural { removeNotification() }
        if session.phase == .focus {
            log(session, until: end)
            completedRounds += 1
        }
        let next = plan.phase(after: session.phase, completedFocusRounds: completedRounds)
        if next == .focus, session.phase == .longBreak { completedRounds = 0 }
        self.session = nil
        if plan.startsAutomatically(next) {
            begin(next)
        } else {
            waiting = next
            sound.stop()
            // Die nächste Phase wartet auf einen Klick: Glocke meldet, dass die Zeit um ist.
            if natural { ringChime(for: next) }
        }
    }

    private func log(_ session: Session, until end: Date) {
        let minutes = Int((end.timeIntervalSince(session.start) / 60).rounded())
        guard minutes >= 1, let root = vault.rootURL else { return }
        let entry = FocusEntry(start: session.start, minutes: minutes, title: session.title,
                               noteTarget: session.task.map { FocusLog.noteTarget(forPath: $0.relativePath) })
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

    // MARK: - Mitteilungen

    private func removeNotification() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.notificationID])
    }

    /// Mitteilung zum Ende der Phase, auch wenn Organizer im Hintergrund ist.
    private func scheduleNotification() {
        guard let session else { return }
        let center = UNUserNotificationCenter.current()
        removeNotification()
        let next = plan.phase(after: session.phase, completedFocusRounds: completedRounds + (session.phase == .focus ? 1 : 0))
        let content = UNMutableNotificationContent()
        switch session.phase {
        case .focus:
            content.title = L("Fokuszeit vorbei")
            content.body = next == .longBreak
                ? L("Zeit für eine lange Pause (\(plan.minutes(for: .longBreak)) min).")
                : L("Zeit für eine kurze Pause (\(plan.minutes(for: .shortBreak)) min).")
        case .shortBreak, .longBreak:
            content.title = L("Pause vorbei")
            content.body = L("Weiter mit: \(session.title)")
        }
        // Läutet schon die Glocke, bleibt die Mitteilung still (sonst klingt es doppelt).
        content.sound = settings.settings.chimeOnPhaseChange ? nil : .default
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
