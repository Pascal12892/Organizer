import Foundation

/// Abschnitt eines Pomodoro-Zyklus.
public enum PomodoroPhase: String, Sendable, Hashable, Codable, CaseIterable {
    case focus, shortBreak, longBreak

    public var isBreak: Bool { self != .focus }
}

/// Eigene Einstellungen für den Pomodoro-Timer: Längen, Runden und was automatisch weiterläuft.
public struct PomodoroPlan: Sendable, Hashable, Codable {
    public var focusMinutes: Int
    public var shortBreakMinutes: Int
    public var longBreakMinutes: Int
    /// Nach so vielen Fokus-Runden folgt die lange Pause.
    public var roundsUntilLongBreak: Int
    /// Pausen starten nach einer Fokus-Runde von selbst.
    public var autoStartBreaks: Bool
    /// Nach einer Pause startet die nächste Fokus-Runde von selbst.
    public var autoStartFocus: Bool

    public static let standard = PomodoroPlan(focusMinutes: 25, shortBreakMinutes: 5, longBreakMinutes: 15,
                                              roundsUntilLongBreak: 4, autoStartBreaks: true, autoStartFocus: false)

    public init(focusMinutes: Int, shortBreakMinutes: Int, longBreakMinutes: Int, roundsUntilLongBreak: Int,
                autoStartBreaks: Bool, autoStartFocus: Bool) {
        self.focusMinutes = focusMinutes
        self.shortBreakMinutes = shortBreakMinutes
        self.longBreakMinutes = longBreakMinutes
        self.roundsUntilLongBreak = roundsUntilLongBreak
        self.autoStartBreaks = autoStartBreaks
        self.autoStartFocus = autoStartFocus
    }

    /// Fehlende Schlüssel (ältere Einstellungen) bekommen Standardwerte.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let s = Self.standard
        focusMinutes = try c.decodeIfPresent(Int.self, forKey: .focusMinutes) ?? s.focusMinutes
        shortBreakMinutes = try c.decodeIfPresent(Int.self, forKey: .shortBreakMinutes) ?? s.shortBreakMinutes
        longBreakMinutes = try c.decodeIfPresent(Int.self, forKey: .longBreakMinutes) ?? s.longBreakMinutes
        roundsUntilLongBreak = try c.decodeIfPresent(Int.self, forKey: .roundsUntilLongBreak) ?? s.roundsUntilLongBreak
        autoStartBreaks = try c.decodeIfPresent(Bool.self, forKey: .autoStartBreaks) ?? s.autoStartBreaks
        autoStartFocus = try c.decodeIfPresent(Bool.self, forKey: .autoStartFocus) ?? s.autoStartFocus
    }

    /// Erlaubte Bereiche, damit kaputte Werte nicht zu 0-Minuten-Runden führen.
    public static let focusRange = 1...180
    public static let breakRange = 1...60
    public static let roundsRange = 1...12

    public func minutes(for phase: PomodoroPhase) -> Int {
        switch phase {
        case .focus: Self.clamp(focusMinutes, Self.focusRange)
        case .shortBreak: Self.clamp(shortBreakMinutes, Self.breakRange)
        case .longBreak: Self.clamp(longBreakMinutes, Self.breakRange)
        }
    }

    /// Was nach einer abgeschlossenen Phase kommt.
    /// - Parameter completedFocusRounds: Fokus-Runden im aktuellen Zyklus, die aktuelle schon mitgezählt.
    public func phase(after phase: PomodoroPhase, completedFocusRounds: Int) -> PomodoroPhase {
        guard phase == .focus else { return .focus }
        let rounds = Self.clamp(roundsUntilLongBreak, Self.roundsRange)
        return completedFocusRounds > 0 && completedFocusRounds % rounds == 0 ? .longBreak : .shortBreak
    }

    /// Ob die nächste Phase ohne Klick beginnt.
    public func startsAutomatically(_ next: PomodoroPhase) -> Bool {
        next.isBreak ? autoStartBreaks : autoStartFocus
    }

    /// Länge eines ganzen Zyklus in Minuten (alle Runden mit Pausen, endet mit der langen Pause).
    public var cycleMinutes: Int {
        let rounds = Self.clamp(roundsUntilLongBreak, Self.roundsRange)
        return rounds * minutes(for: .focus) + (rounds - 1) * minutes(for: .shortBreak) + minutes(for: .longBreak)
    }

    private static func clamp(_ value: Int, _ range: ClosedRange<Int>) -> Int {
        min(max(value, range.lowerBound), range.upperBound)
    }
}
