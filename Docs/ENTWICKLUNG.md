# Organizer – Entwicklung

Technische Details für alle, die Organizer selbst bauen oder weiterentwickeln wollen.
Überblick für Nutzer: [README](../README.md) · Dateiformat: [VAULT-FORMAT.md](VAULT-FORMAT.md)

## Aufbau

- `Organizer/` – App (MVVM: `App/`, `Services/`, `ViewModels/`, `Views/`)
- `Packages/OrganizerCore/` – Modelle und Parser ohne UI, mit Unit Tests
- `Samples/Beispiel-Vault/` – kleiner Vault zum Ausprobieren
- `OrganizerWidgets/` – WidgetKit-Erweiterung
- `Docs/VAULT-FORMAT.md` – welche Dateien Organizer wie liest und schreibt
- `Scripts/` – Installieren, DMG bauen, MCP-Server installieren

## Bauen und testen

    open Organizer.xcodeproj                                    # in Xcode: ⌘R (Debug, zum Entwickeln)
    Scripts/install-app.sh                                      # optimierter Build nach /Applications – für den Alltag
    Scripts/package-app.sh                                      # DMG zum Weitergeben → dist/Organizer-<Version>.dmg
    cd Packages/OrganizerCore && swift test                     # Parser-Tests
    Scripts/claude-project.sh                                   # Wissensdateien für ein Claude-Projekt → dist/claude-project/

Die App läuft in der Sandbox. Der Zugriff auf den Vault wird als Security-Scoped Bookmark gespeichert.
Bei lokaler Ad-hoc-Signierung kann ein Bookmark nach einem Neubuild ungültig werden. Organizer fragt dann nach dem Ordner.
Mit einem Apple-ID-Team unter *Signing & Capabilities* passiert das nicht.

## Schnellerfassung

Systemweit mit **⌃⌥ Leertaste** (änderbar unter Einstellungen › Allgemein) oder im Dashboard.
⇥ wechselt zwischen Aufgabe, Termin und Notiz, ⏎ speichert, esc schließt.

Verstanden werden u. a.: heute, morgen, übermorgen, Freitag, nächsten Montag, nächste Woche, Ende der Woche,
in 3 Tagen, in zwei Wochen, 20.11., 20. November, 2026-11-20, 14 Uhr, um 9, 18:30, abends –
dazu `!`/`!!`/`!!!` als Priorität und `#bereich` zur Zuordnung.

## Drag and Drop

- Aufgaben auf einen Tag im Kalender ziehen (Monat, Kopfzeile oder Zeile „ganztägig“) → Fälligkeit.
- Aufgaben in die Zeitleiste von Tag oder Woche ziehen → Zeitblock (1 Stunde, auf 15 Minuten gerundet) im Standardkalender.
  Der Termin verlinkt auf die Notiz in Obsidian, die Aufgabe selbst bleibt unverändert.
- Aufgaben im Board in eine andere Spalte ziehen → Status (`[ ]`, `[/]`, `[x]`). Ohne Maus: Kontextmenü › Status.
- Notizen auf einen Ordner in der Seitenleiste ziehen → verschieben (Bereich/Thema im Frontmatter werden angepasst).
- Ordner aus dem Finder auf einen Ordner in der Seitenleiste ziehen → als Mac-Ordner verknüpfen.

Alles lässt sich mit ⌘Z rückgängig machen.

## Claude über MCP (mit deinem Claude-Abo)

Organizer bringt einen MCP-Server mit (`Packages/OrganizerCore/Sources/organizer-mcp`). Damit nutzt Claude in der
Desktop-App oder in Claude Code – über dein Abo, ohne API-Schlüssel – deinen Vault, deine Aufgaben und den Kalender:
Notizen suchen, lesen, anlegen und ergänzen, Aufgaben ansehen, anlegen und ändern, Roadmap ansehen, Termine ansehen und anlegen.

1. Einmalig installieren: `Scripts/install-mcp.sh` (legt `~/.local/bin/organizer-mcp` an).
2. Verbinden – die fertigen Befehle mit deinem Vault-Pfad stehen in Organizer unter Einstellungen › Claude:
   - Claude Code: `claude mcp add --scope user organizer -- ~/.local/bin/organizer-mcp --vault "/Pfad/zum/Vault"`
   - Claude Desktop: Eintrag `organizer` unter `mcpServers` in `claude_desktop_config.json`.

Claude fragt vor jedem Werkzeugaufruf. Der Server schreibt wie Organizer nur zeilengenau und überschreibt nie Dateien.
Organizer selbst braucht dafür keinen Internetzugang.

## Menüleiste, Mitteilungen, Widgets

- **Menüleiste:** Symbol mit den Terminen und Aufgaben von heute und einer Schnellerfassung
  (abschaltbar unter Einstellungen › Allgemein).
- **Mitteilungen:** Erinnerung am Fälligkeitstag zur gewählten Uhrzeit, für Aufgaben und Meilensteine.
  In der Mitteilung lässt sich eine Aufgabe direkt abhaken.
- **Widgets:** „Heute“ (Aufgaben und Gebete zum Abhaken), „Heutige Aufgaben“ und „Nächste Termine“.
  App und Widget tauschen sich über den Ordner `~/Library/Application Support/Organizer Widget/` aus
  (`widget-snapshot.json`, `widget-actions.json`); beide haben dafür eine Sandbox-Ausnahme
  (`temporary-exception.files.home-relative-path.read-write`). Eine App Group ginge nur mit Team-ID –
  ohne Apple-Entwicklerkonto lehnt macOS den Zugriff des Widgets auf den Gruppen-Container ab.
  Haken im Widget landen in `widget-actions.json`; Organizer übernimmt sie innerhalb weniger Sekunden
  bzw. beim nächsten Start in den Vault.

## Tastatur

| Kürzel | Aktion |
|---|---|
| ⌘1 … ⌘5 | Dashboard, Notizen, Kalender, Aufgaben, Roadmap |
| ⌘N | Neue Notiz (im Kalender: Termin, in Aufgaben: Aufgabe) |
| ⌥⌘N | Neuer Ordner |
| ⌘F | Suchen |
| ⌘E | Bearbeiten / Vorschau |
| ⌥⌘O | In Obsidian öffnen |
| Leertaste | Quick Look (Notizliste), abhaken (Aufgaben) |
| ⏎ | Notiz bearbeiten, im Kalender Tag öffnen |
| ⌘← ⌘→ ⌘T | Kalender zurück, weiter, heute |
| ⌃⌥ Leertaste | Schnellerfassung aus jeder App |
| ⌘Z / ⇧⌘Z | Rückgängig / Wiederholen |

## Sprachen

Deutsch, English und العربية (Einstellungen › Allgemein › Sprache, wirkt nach Neustart; Arabisch von rechts nach links).
Texte stehen in `Organizer/Localizable.xcstrings`. Im Code: SwiftUI-Literale werden automatisch übersetzt,
alles andere läuft über `L("…")`. Daten im Vault (Frontmatter-Schlüssel, Status, Dateinamen) bleiben bewusst deutsch.

## Weitergeben

`Scripts/package-app.sh` baut eine universelle App (Apple Silicon und Intel) mit eingebautem MCP-Server und packt sie
mit Kurzanleitung in ein DMG. Ohne Apple-Entwicklerkonto ist sie nur lokal signiert: Empfänger müssen sie einmal unter
Systemeinstellungen › Datenschutz & Sicherheit › „Trotzdem öffnen“ freigeben. Voraussetzung: macOS 26.

### Updates (Sparkle)

Ab 2.0 sucht Organizer täglich über [Sparkle](https://sparkle-project.org) nach Updates. Die App selbst bleibt ohne
Netzwerkrecht: Prüfen und Laden erledigt Sparkles Download-Dienst, Installieren der Installer-Dienst (beide als XPC im
Framework). Die Update-Liste ist `appcast.xml` im Repository (`SUFeedURL` zeigt auf die Datei in `main`).

Neue Version veröffentlichen:

1. `MARKETING_VERSION` und **`CURRENT_PROJECT_VERSION`** erhöhen (Build-Nummer, z. B. 2.1 → 210) – Sparkle vergleicht sie.
2. `Scripts/package-app.sh` baut `dist/Organizer-<Version>.dmg`.
3. GitHub-Release `v<Version>` mit der DMG anlegen.
4. `Scripts/release-update.sh <Version> <Notizen.md>` signiert die DMG und trägt sie in `appcast.xml` ein;
   die Datei committen und auf `main` pushen. Erst dann sehen Nutzer das Update.

Der private EdDSA-Schlüssel liegt im Schlüsselbund (Konto `de.pascallupo.Organizer`, erzeugt mit Sparkles
`generate_keys`), der öffentliche als `SUPublicEDKey` in `Organizer/Info.plist`. **Schlüssel sichern** (z. B. mit
`generate_keys --account de.pascallupo.Organizer -x <Datei>` in einen Passwortmanager): Ohne ihn lassen sich keine
Updates mehr signieren, die bestehende Installationen annehmen.

## Technik in Kürze

- Swift 6 (strikte Nebenläufigkeit), SwiftUI, macOS 26, MVVM mit getrennten Services
  (`VaultService`, `CalendarService`, `TaskService`, `FolderLinkService`, `RoadmapService`, `RemindersSyncService` …).
- Einzige externe Abhängigkeit: Apples [swift-markdown](https://github.com/swiftlang/swift-markdown).
- App-Sandbox mit Security-Scoped Bookmarks; Schreiben immer zeilengenau und mit Prüfung, ob die Datei sich geändert hat.
- `OrganizerCore` ist UI-frei und mit `swift test` in Sekunden testbar (Frontmatter, Aufgaben-Zeilen, Datumserkennung,
  Roadmap, Abgleich mit Erinnerungen, Kalenderlogik).
