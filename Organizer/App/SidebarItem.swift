import OrganizerCore

/// Ein Eintrag in der Seitenleiste.
enum SidebarItem: Hashable {
    case dashboard
    case notes
    case calendar
    case tasks
    case roadmap
    case plan
    case review
    case focus
    case learn
    /// Ein Ordner im Vault (relativer Pfad), beliebig tief verschachtelt.
    case folder(String)

    /// Bereiche, die sich in den Einstellungen ausblenden lassen (Schlüssel in `AppSettings.hiddenSections`).
    static let optionalSections: [SidebarItem] = [.roadmap, .plan, .review, .focus, .learn]

    /// Schlüssel für die Einstellung; `nil` bei Bereichen, die immer sichtbar sind.
    var settingsKey: String? {
        switch self {
        case .roadmap: "roadmap"
        case .plan: "plan"
        case .review: "review"
        case .focus: "focus"
        case .learn: "learn"
        default: nil
        }
    }

    static let sections: [SidebarItem] = [.dashboard, .notes, .calendar, .tasks, .roadmap, .plan, .review, .focus, .learn]

    var title: String {
        switch self {
        case .dashboard: L("Dashboard")
        case .notes: L("Notizen")
        case .calendar: L("Kalender")
        case .tasks: L("Aufgaben")
        case .roadmap: L("Roadmap")
        case .plan: L("Tag planen")
        case .review: L("Wochenrückblick")
        case .focus: L("Fokus")
        case .learn: L("Lernen")
        case .folder(let path): path.split(separator: "/").last.map(String.init) ?? path
        }
    }

    var systemImage: String {
        switch self {
        case .dashboard: "square.grid.2x2"
        case .notes: "note.text"
        case .calendar: "calendar"
        case .tasks: "checklist"
        case .roadmap: "map"
        case .plan: "sun.horizon"
        case .review: "arrow.counterclockwise.circle"
        case .focus: "timer"
        case .learn: "rectangle.on.rectangle.angled"
        case .folder(let path): path.contains("/") ? "folder" : Self.areaSymbol(for: path)
        }
    }

    /// Zeigt dieser Eintrag eine Notizliste (dreispaltiges Layout)?
    var noteScope: NoteScope? {
        switch self {
        case .notes: .all
        case .folder(let path): .folder(path)
        default: nil
        }
    }

    var folderPath: String? {
        if case .folder(let path) = self { return path }
        return nil
    }

    /// In welcher Phase der Bereich fertig wird (für Platzhalter).
    var plannedPhase: Int? {
        nil
    }

    static func areaSymbol(for name: String) -> String {
        switch name.lowercased() {
        case "uni", "studium", "schule": "graduationcap"
        case "arbeit", "job", "beruf": "briefcase"
        case "freizeit", "privat": "sun.max"
        case "sport": "figure.run"
        case "finanzen": "eurosign.circle"
        case "familie": "person.2"
        case "projekte": "hammer"
        case "archiv": "archivebox"
        case "inbox", "eingang": "tray"
        case "_hub": "square.grid.2x2"
        default: "folder"
        }
    }
}
