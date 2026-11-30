import OrganizerCore
import SwiftUI

/// Pomodoro-Timer mit eigener Einteilung und Hintergrundklang.
struct FocusView: View {
    @Environment(AppModel.self) private var model
    /// Aufgabe für den nächsten Start (ID); leer = ohne Aufgabe.
    @State private var selectedTaskID = ""
    /// Klang probehören, ohne dass ein Timer läuft.
    @State private var isPreviewing = false

    private let columns = [GridItem(.adaptive(minimum: 380), spacing: 16, alignment: .top)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                timerCard
                LazyVGrid(columns: columns, alignment: .leading, spacing: 16) {
                    soundCard
                    pomodoroCard
                }
            }
            .padding(24)
            .frame(maxWidth: 1000, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Fokus")
        .onDisappear { stopPreview() }
    }

    // MARK: - Timer

    private var timerCard: some View {
        let focus = model.focus
        return GroupBox {
            HStack(alignment: .center, spacing: 32) {
                TimerRing()
                    .frame(width: 220, height: 220)
                VStack(alignment: .leading, spacing: 14) {
                    if focus.isActive {
                        Text(focus.cycleTask?.title ?? L("Fokus ohne Aufgabe"))
                            .font(.title2.weight(.semibold))
                            .lineLimit(2)
                        RoundDots(done: focus.completedRounds, total: focus.plan.roundsUntilLongBreak,
                                  running: focus.session?.phase == .focus)
                        FocusControls()
                    } else {
                        Text("Woran arbeitest du?")
                            .font(.title2.weight(.semibold))
                        Picker("Aufgabe", selection: $selectedTaskID) {
                            Text("Ohne Aufgabe").tag("")
                            Divider()
                            ForEach(candidateTasks) { task in
                                Text(task.displayTitle.isEmpty ? L("Ohne Titel") : task.displayTitle).tag(task.id)
                            }
                        }
                        .labelsHidden()
                        .frame(maxWidth: 360)
                        Button {
                            stopPreview()
                            model.focus.start(model.tasks.tasks.first { $0.id == selectedTaskID })
                        } label: {
                            Label(L("Fokus starten (\(focus.plan.minutes(for: .focus)) min)"), systemImage: "play.fill")
                                .padding(.horizontal, 8)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .keyboardShortcut(.return, modifiers: [.command])
                        Text(todaySummary)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(12)
        }
    }

    /// Offene Aufgaben, die heute am ehesten dran sind: in Arbeit, überfällig, heute fällig – dann der Rest.
    private var candidateTasks: [TaskItem] {
        let plan = DayPlan.make(model.tasks.tasks, for: .now)
        let first = plan.carryOver + plan.due + plan.suggestions
        let ids = Set(first.map(\.id))
        let rest = model.tasks.sections(filter: .all, area: nil).flatMap(\.tasks).filter { !ids.contains($0.id) }
        return Array((first + rest).prefix(60))
    }

    private var todaySummary: String {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let interval = DateInterval(start: today, end: calendar.date(byAdding: .day, value: 1, to: today) ?? today)
        let _ = model.vault.version
        let entries = model.focus.entries(in: interval)
        guard !entries.isEmpty else { return L("Heute noch keine Fokuszeit.") }
        let minutes = entries.reduce(0) { $0 + $1.minutes }
        return L("Heute: \(WeeklyReview.durationText(minutes)) Fokus in \(entries.count) Runden")
    }

    // MARK: - Klang

    private var soundCard: some View {
        let settings = model.settings.settings
        let player = model.focus.sound
        return GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 8)], spacing: 8) {
                    ForEach(FocusSound.allCases) { sound in
                        SoundTile(sound: sound, isSelected: settings.focusSound == sound,
                                  isPlaying: player.playing == sound) {
                            choose(sound)
                        }
                    }
                }

                HStack {
                    Image(systemName: "speaker.fill").foregroundStyle(.secondary)
                    Slider(value: Binding(
                        get: { model.settings.settings.soundVolume },
                        set: { value in
                            model.settings.update { $0.soundVolume = value }
                            player.setVolume(value)
                        }
                    ), in: 0...1)
                    .accessibilityLabel(L("Lautstärke"))
                    Image(systemName: "speaker.wave.3.fill").foregroundStyle(.secondary)
                }
                .disabled(settings.focusSound == .none)

                HStack {
                    Toggle("Auch in den Pausen", isOn: Binding(
                        get: { model.settings.settings.soundDuringBreaks },
                        set: { value in
                            model.settings.update { $0.soundDuringBreaks = value }
                            if model.focus.isRunning { model.focus.updateSound() }
                        }
                    ))
                    Spacer()
                    if !model.focus.isRunning, settings.focusSound != .none {
                        Button(isPreviewing ? L("Anhören beenden") : L("Anhören"),
                               systemImage: isPreviewing ? "stop.fill" : "play.fill") {
                            isPreviewing ? stopPreview() : startPreview()
                        }
                    }
                }

                if settings.focusSound == .music || settings.musicFolderBookmark != nil {
                    Divider()
                    musicFolderRow
                }
            }
            .padding(6)
        } label: {
            Label("Klang", systemImage: "headphones").font(.headline)
        }
    }

    private var musicFolderRow: some View {
        let settings = model.settings.settings
        let player = model.focus.sound
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(settings.musicFolderName ?? L("Kein Musikordner gewählt"), systemImage: "folder")
                    .lineLimit(1)
                Spacer()
                Button(settings.musicFolderBookmark == nil ? L("Ordner wählen …") : L("Anderer Ordner …")) {
                    chooseMusicFolder()
                }
            }
            if player.playing == .music, let track = player.currentTrack {
                HStack {
                    Label(track, systemImage: "music.note")
                        .lineLimit(1)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Nächstes Stück", systemImage: "forward.fill") { player.nextTrack() }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                }
            }
            Text("Eigene MP3-, M4A-, WAV- oder FLAC-Dateien aus einem Ordner, zufällig gemischt. Freie Lofi-Musik zum Herunterladen (CC0) gibt es z. B. bei OpenGameArt und im Free Music Archive.")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(spacing: 12) {
                Link("OpenGameArt: Lofi (CC0)", destination: URL(string: "https://opengameart.org/art-search-advanced?keys=lofi&field_art_licenses_tid%5B%5D=4")!)
                Link("Free Music Archive: HoliznaCC0", destination: URL(string: "https://freemusicarchive.org/music/holiznacc0/")!)
            }
            .font(.caption)
        }
    }

    private func choose(_ sound: FocusSound) {
        model.settings.update { $0.focusSound = sound }
        if sound == .music, model.settings.settings.musicFolderBookmark == nil {
            chooseMusicFolder()
        }
        if model.focus.isRunning {
            model.focus.updateSound()
        } else if isPreviewing {
            startPreview()
        }
    }

    private func startPreview() {
        let settings = model.settings.settings
        guard settings.focusSound != .none else { return stopPreview() }
        model.focus.sound.play(settings.focusSound, volume: settings.soundVolume, musicFolder: settings.musicFolderBookmark)
        isPreviewing = model.focus.sound.playing != nil
    }

    private func stopPreview() {
        guard isPreviewing else { return }
        isPreviewing = false
        if !model.focus.isRunning { model.focus.sound.stop() }
    }

    private func chooseMusicFolder() {
        let panel = NSOpenPanel()
        panel.title = L("Musikordner auswählen")
        panel.message = L("Wähle einen Ordner mit Musik. Organizer liest die Audiodateien darin nur zum Abspielen.")
        panel.prompt = L("Auswählen")
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let bookmark = try SecurityScopedBookmark.make(for: url)
            let count = FocusSoundPlayer.tracks(in: url).count
            model.settings.update {
                $0.musicFolderBookmark = bookmark
                $0.musicFolderName = url.lastPathComponent
                $0.focusSound = .music
            }
            if count == 0 {
                model.focus.sound.lastError = L("Im Musikordner liegen keine Audiodateien (MP3, M4A, WAV, AIFF, FLAC).")
            }
            if model.focus.isRunning {
                // Neu starten, damit der neue Ordner gilt.
                model.focus.sound.play(.none, volume: 0, musicFolder: nil)
                model.focus.updateSound()
            } else if isPreviewing {
                model.focus.sound.play(.none, volume: 0, musicFolder: nil)
                startPreview()
            }
        } catch {
            model.focus.sound.lastError = L("Der Musikordner konnte nicht gespeichert werden: \(localizedMessage(error))")
        }
    }

    // MARK: - Pomodoro

    private var pomodoroCard: some View {
        let plan = model.settings.settings.pomodoro
        return GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                MinuteStepper(title: L("Fokus"), value: binding(\.focusMinutes), range: PomodoroPlan.focusRange, step: 5)
                MinuteStepper(title: L("Kurze Pause"), value: binding(\.shortBreakMinutes), range: PomodoroPlan.breakRange, step: 1)
                MinuteStepper(title: L("Lange Pause"), value: binding(\.longBreakMinutes), range: PomodoroPlan.breakRange, step: 5)
                Stepper(value: binding(\.roundsUntilLongBreak), in: PomodoroPlan.roundsRange) {
                    LabeledContent(L("Runden bis zur langen Pause"), value: "\(plan.roundsUntilLongBreak)")
                }
                Divider()
                Toggle("Pausen automatisch starten", isOn: binding(\.autoStartBreaks))
                Toggle("Nächste Runde automatisch starten", isOn: binding(\.autoStartFocus))
                HStack {
                    Text(L("Ein Zyklus dauert \(WeeklyReview.durationText(plan.cycleMinutes))."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Menu("Vorlagen") {
                        Button("Klassisch: 25 / 5 / 15") { apply(focus: 25, short: 5, long: 15, rounds: 4) }
                        Button("Lang: 50 / 10 / 30") { apply(focus: 50, short: 10, long: 30, rounds: 3) }
                        Button("Kurz: 15 / 3 / 10") { apply(focus: 15, short: 3, long: 10, rounds: 4) }
                        Button("52 / 17") { apply(focus: 52, short: 17, long: 17, rounds: 1) }
                    }
                    .fixedSize()
                }
                Text("Änderungen gelten ab der nächsten Phase.")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            .padding(6)
        } label: {
            Label("Pomodoro", systemImage: "repeat").font(.headline)
        }
    }

    private func binding<Value>(_ keyPath: WritableKeyPath<PomodoroPlan, Value>) -> Binding<Value> {
        Binding {
            model.settings.settings.pomodoro[keyPath: keyPath]
        } set: { value in
            model.settings.update { $0.pomodoro[keyPath: keyPath] = value }
        }
    }

    private func apply(focus: Int, short: Int, long: Int, rounds: Int) {
        model.settings.update {
            $0.pomodoro.focusMinutes = focus
            $0.pomodoro.shortBreakMinutes = short
            $0.pomodoro.longBreakMinutes = long
            $0.pomodoro.roundsUntilLongBreak = rounds
        }
    }
}

/// Großer Ring mit Restzeit und Phase.
private struct TimerRing: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let focus = model.focus
        let phase = focus.session?.phase ?? focus.waiting ?? .focus
        let tint: Color = phase.isBreak ? .green : .accentColor
        ZStack {
            Circle()
                .stroke(.quaternary, lineWidth: 12)
            Circle()
                .trim(from: 0, to: focus.isRunning ? 1 - focus.progress : 1)
                .stroke(tint.opacity(focus.isRunning ? 1 : 0.25), style: StrokeStyle(lineWidth: 12, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.linear(duration: 1), value: focus.progress)
            VStack(spacing: 4) {
                Text(FocusService.clock(focus.isRunning ? focus.remaining : TimeInterval(focus.plan.minutes(for: phase) * 60)))
                    .font(.system(size: 44, weight: .semibold, design: .rounded).monospacedDigit())
                    .contentTransition(.numericText(countsDown: true))
                Text(focus.isPaused ? L("Angehalten") : FocusService.phaseTitle(phase))
                    .font(.headline)
                    .foregroundStyle(phase.isBreak ? AnyShapeStyle(.green) : AnyShapeStyle(.secondary))
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Punkte für die Runden bis zur langen Pause.
private struct RoundDots: View {
    let done: Int
    let total: Int
    let running: Bool

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<max(total, 1), id: \.self) { index in
                Circle()
                    .fill(index < done ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary))
                    .overlay {
                        if running, index == done {
                            Circle().strokeBorder(.tint, lineWidth: 2)
                        }
                    }
                    .frame(width: 10, height: 10)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("\(done) von \(total) Runden"))
    }
}

private struct SoundTile: View {
    let sound: FocusSound
    let isSelected: Bool
    let isPlaying: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: sound.systemImage)
                    .font(.title2)
                    .symbolEffect(.variableColor.iterative, isActive: isPlaying)
                Text(sound.title)
                    .font(.callout)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, minHeight: 64)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isSelected ? AnyShapeStyle(.tint.opacity(0.18)) : AnyShapeStyle(.quaternary.opacity(0.5))))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear), lineWidth: 1.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct MinuteStepper: View {
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    let step: Int

    var body: some View {
        Stepper(value: $value, in: range, step: step) {
            LabeledContent(title, value: L("\(value) min"))
        }
    }
}
