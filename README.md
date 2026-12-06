<p align="center">
  <img src="Design/AppIcon-1024.png" width="128" alt="Organizer-Symbol">
</p>

<h1 align="center">Organizer</h1>

<p align="center">
  Notizen aus Obsidian, Apple Kalender, Aufgaben mit Deadlines und eine Roadmap – in einer Mac-App.<br>
  Lokal, ohne Server, ohne Cloud, ohne Account.
</p>

<p align="center">
  <a href="#download">Download</a> ·
  <a href="#funktionen">Funktionen</a> ·
  <a href="#erste-schritte">Erste Schritte</a> ·
  <a href="Docs/VAULT-FORMAT.md">Dateiformat</a> ·
  <a href="Docs/ENTWICKLUNG.md">Entwicklung</a> ·
  <a href="#english">English</a>
</p>

---

## Die Idee

Obsidian bleibt die einzige Quelle. Organizer liest und schreibt ganz normale Markdown-Dateien in deinem Vault –
alles, was die App anlegt, ist in Obsidian ohne Organizer lesbar und bearbeitbar. Dazu kommen deine Termine aus
dem Apple Kalender, Aufgaben mit Deadlines und eine Roadmap für Projekte, in einer Oberfläche, die sich wie eine
App von Apple anfühlt.

## Funktionen

- **Dashboard** – Termine heute und morgen, fällige Aufgaben, zuletzt bearbeitete Notizen, nächste Meilensteine.
- **Notizen** – der Ordnerbaum deines Vaults, Volltextsuche, Markdown-Vorschau, Bearbeiten mit automatischem Speichern,
  „In Obsidian öffnen“, Rückverweise („Verlinkt von“). Änderungen aus Obsidian erscheinen sofort.
- **Aufgaben** – jede Zeile `- [ ] …` im Vault, im Format des Obsidian-Plugins [Tasks](https://publish.obsidian.md/tasks/):
  Heute, Diese Woche, nach Bereich, Erledigt – als Liste oder als Board (Offen, In Arbeit, Erledigt).
  Abhaken, Datum, Priorität, Wiederholung, verlinkte Notizen (`[[Notiz]]`) – geändert wird immer genau eine Zeile. Wiederkehrende Aufgaben (🔁) bekommen
  beim Abhaken wie im Tasks-Plugin automatisch die nächste Wiederholung.
- **Kalender** – Tag, Woche, Monat aus dem Apple Kalender; Termine anlegen; fällige Aufgaben per Drag and Drop verschieben;
  Aufgaben in die Zeitleiste ziehen legt einen Zeitblock im Apple Kalender an.
- **Roadmap** – Projekte mit Meilensteinen als Zeitleiste, Fortschritt aus den Aufgaben.
- **Tag planen** – Liegengebliebenes, heute Fälliges und Vorschläge neben dem Tag im Kalender. Aufgaben in die Zeitleiste
  ziehen blockt Zeit, oben steht, wie viel von der Arbeitszeit noch frei ist. Umschaltbar auf morgen.
- **Wochenrückblick** – Erledigtes nach Bereichen, Liegengebliebenes, nächste Woche, Projekte ohne nächsten Schritt und
  Fokuszeit pro Tag. Mit eigenen Gedanken als Notiz in `_Organizer/Rückblicke/2026-W49.md` speichern.
- **Fokus mit Pomodoro** – eigene Längen für Fokus, kurze und lange Pause, Runden bis zur langen Pause, Vorlagen
  (25/5/15, 50/10/30 …). Hintergrundklang: Regen, Meeresrauschen, weißes, rosa oder braunes Rauschen (von Organizer
  erzeugt, ohne Internet) oder eigene Musik: einfach in `Musik › Organizer` legen oder auf die Fokus-Ansicht ziehen,
  z. B. freie CC0-Lofi-Musik. Oder ein Playlist-Link: Spotify-Playlists spielen in der Spotify-App
  (Pause und Weiter automatisch), andere Links wie YouTube öffnen sich im Browser. Start an jeder Aufgabe,
  Restzeit unten im Fenster und in der Menüleiste. Fokuszeit landet in `_Organizer/Fokus/<Monat>.md`.
- **Gebetszeiten** (optional) – Fajr, Dhuhr, Asr, Maghrib und Isha offline berechnet: Ort über den Ortungsdienst des Mac
  (sonst der zuletzt bekannte) oder eine Stadt bzw. Koordinaten; Methoden wie Diyanet, Muslim World League, Umm al-Qura,
  Asr nach Standard oder Hanafi, Sommerregel und eigene Korrekturen. Klein im Dashboard, in der Menüleiste, als Linien
  in Kalender und „Tag planen“ und auf Wunsch als Mitteilung. Verrichtete Gebete abhaken (Dashboard, Menüleiste oder
  „Gebetet“ in der Mitteilung) – gespeichert nur auf deinem Mac, nicht im Vault.
- **Lernen mit Karteikarten** – Wiederholung in wachsenden Abständen (Nochmal / Schwer / Gut / Leicht, Tasten 1–4).
  Karten stehen in Notizen mit `#flashcards` als `Frage::Antwort` (beide Richtungen `:::`, mehrzeilig mit `?`) – im Format
  des Obsidian-Plugins „Spaced Repetition“, der Lernstand als Kommentar direkt hinter der Karte. Neue Karten per Dialog,
  Import aus Anki („Notizen als Klartext“), Tageslimit für neue Karten.
- **Ansichten nach Bedarf** – Roadmap, Tag planen, Wochenrückblick, Fokus und Lernen lassen sich unter
  Einstellungen › Allgemein einzeln ausblenden; die Daten bleiben im Vault.
- **Mac-Ordner pro Thema** – Projektordner vom Schreibtisch mit einem Thema verknüpfen.
- **Schnellerfassung** – mit ⌃⌥ Leertaste aus jeder App: „Hausarbeit bis Freitag #uni !!“ wird eine Aufgabe mit Datum,
  Bereich und Priorität.
- **Apple Erinnerungen** (optional) – Aufgaben mit Datum auch auf dem iPhone; Abhaken dort landet wieder im Markdown.
- **Menüleiste, Mitteilungen, Widgets** – heute auf einen Blick, Erinnerung am Fälligkeitstag. Im Widget „Heute“
  lassen sich Aufgaben und Gebete direkt auf dem Schreibtisch abhaken.
- **Claude** (optional) – über [MCP](https://modelcontextprotocol.io) mit Claude Code oder Claude Desktop: Claude legt
  Notizen, Aufgaben und Termine an – über dein eigenes Claude-Abo, Organizer selbst bleibt offline.
- **Feedback** – im Menü Hilfe › Feedback senden …: als fertiger Mail-Entwurf oder als GitHub-Issue,
  nur mit Organizer- und macOS-Version.
- **Deutsch, English, العربية** – umschaltbar in den Einstellungen.

## Download

Die aktuelle Version gibt es unter [**Releases**](../../releases) als `Organizer-<Version>.dmg`. Ab Version 2.0 meldet sich Organizer selbst, wenn es ein Update gibt.

**Voraussetzung:** macOS 26 oder neuer, Apple Silicon oder Intel.

1. DMG öffnen und **Organizer** auf **Programme** ziehen.
2. Beim ersten Start meldet macOS, dass Apple die App nicht überprüfen konnte – sie kommt nicht aus dem App Store.
   Öffnen trotzdem: **Systemeinstellungen › Datenschutz & Sicherheit › „Trotzdem öffnen“** (nur einmal nötig).

## Erste Schritte

1. **Vault wählen** – Ablage › Vault öffnen … (⇧⌘O). Jeder Ordner mit `.md`-Dateien funktioniert, auch ohne Obsidian.
2. **Bereiche** – Ordner auf oberster Ebene sind Bereiche (z. B. `Uni`, `Arbeit`), ihre Unterordner Themen.
3. **Kalender, Erinnerungen, Mitteilungen** – erlauben, wenn macOS fragt (alles optional).
4. **Sprache** – Einstellungen (⌘,) › Allgemein › Sprache.

Wichtige Tastenkürzel: ⌘1–⌘9 Bereiche · ⌘N neu · ⌘F suchen · ⌘E bearbeiten · ⌃⌥ Leertaste Schnellerfassung · ⌘Z rückgängig.

## Datenschutz

- Organizer arbeitet **vollständig lokal**; die App selbst hat **keinen Internetzugang** (App-Sandbox ohne Netzwerkrecht).
- **Einzige Ausnahme: Updates.** Einmal am Tag fragt Sparkles Update-Dienst bei GitHub nach einer neuen Version
  (`appcast.xml`) und lädt sie auf Wunsch. Dabei werden keine persönlichen Daten gesendet; abschaltbar unter
  Einstellungen › Allgemein › Updates.
- Zugriff nur auf Ordner, die du ausdrücklich auswählst, auf `Musik › Organizer` und – wenn du es erlaubst – auf Kalender,
  Erinnerungen und den Standort (nur für die Gebetszeiten; er bleibt auf deinem Mac).
- Keine Analyse, keine Telemetrie, kein Account.
- Die optionale Claude-Anbindung läuft über die Claude-App bzw. Claude Code mit deinem eigenen Konto; Organizer
  sendet selbst nichts.

## Dein Vault bleibt deiner

- Organizer überschreibt keine Dateien ungefragt und ändert bei Aufgaben immer nur die betroffene Zeile.
- Vor jedem Speichern wird geprüft, ob die Datei inzwischen in Obsidian geändert wurde – dann gewinnt nichts ungefragt.
- Fast alles lässt sich mit ⌘Z rückgängig machen.
- Das genaue Format (Frontmatter, Aufgaben, Roadmap, verknüpfte Ordner) steht in [Docs/VAULT-FORMAT.md](Docs/VAULT-FORMAT.md).

## Selbst bauen

Voraussetzungen: Xcode 27 (macOS 26 SDK).

```bash
git clone https://github.com/Pascal12892/Organizer.git
cd Organizer
open Organizer.xcodeproj                 # ⌘R in Xcode
Scripts/package-app.sh                   # DMG unter dist/
cd Packages/OrganizerCore && swift test  # Tests
```

Mehr dazu in [Docs/ENTWICKLUNG.md](Docs/ENTWICKLUNG.md).

## Lizenz

[PolyForm Noncommercial 1.0.0](LICENSE) © 2026 Pascal Lupo.

- **Erlaubt:** Organizer privat, im Studium, in der Forschung und in gemeinnützigen Organisationen nutzen, den Code
  lesen, ändern und nicht-kommerziell weitergeben (mit dieser Lizenz und dem Hinweis „Required Notice“).
- **Nicht erlaubt:** Organizer oder darauf aufbauende Software verkaufen oder kommerziell einsetzen.
  Für eine kommerzielle Lizenz bitte über GitHub melden.
- Bis einschließlich Version 1.6 stand Organizer unter der MIT-Lizenz; für diese älteren Versionen gilt sie weiter.

Verwendete Open-Source-Komponenten: [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md).

Organizer ist ein unabhängiges Projekt und steht in keiner Verbindung zu Obsidian, Apple oder Anthropic.

---

## English

**Organizer** is a local macOS app that brings your Obsidian notes, Apple Calendar, tasks with deadlines and a project
roadmap together in one place. Obsidian stays the single source of truth: Organizer reads and writes plain Markdown
files in your vault (tasks use the format of the Obsidian [Tasks](https://publish.obsidian.md/tasks/) plugin).
No server, no cloud, no account – and no network access at all.

- Download the DMG from [Releases](../../releases). Requires macOS 26 or later (Apple Silicon or Intel).
  On first launch, allow it via *System Settings › Privacy & Security › Open Anyway*, since it is not from the App Store.
- Choose your vault with *File › Open Vault …* (⇧⌘O). Switch the language to English in *Settings › General › Language*.
- Optional: sync tasks with Apple Reminders, connect Claude Code or Claude Desktop via MCP.

Licensed under the [PolyForm Noncommercial License 1.0.0](LICENSE): free for personal, educational, research and nonprofit use; no commercial use or resale. Versions up to and including 1.6 were released under the MIT License.
