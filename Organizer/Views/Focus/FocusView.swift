import OrganizerCore
import SwiftUI
import UniformTypeIdentifiers

/// Pomodoro-Timer mit eigener Einteilung und Hintergrundklang.
struct FocusView: View {
    @Environment(AppModel.self) private var model
    /// Aufgabe für den nächsten Start (ID); leer = ohne Aufgabe.
    @State private var selectedTaskID = ""
    /// Am Ring eingestellte Minuten für die nächste Runde (nil = wie in den Einstellungen).
    @State private var idleMinutes: Int?
    /// Klang probehören, ohne dass ein Timer läuft.
    @State private var isPreviewing = false
    /// Erhöht nach dem Hinzufügen von Musik, damit die Anzahl der Titel neu gelesen wird.
    @State private var musicRevision = 0
    @State private var isMusicDropTarget = false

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
                TimerRing(idleMinutes: $idleMinutes)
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
                            model.focus.start(model.tasks.tasks.first { $0.id == selectedTaskID }, minutes: idleMinutes)
                            idleMinutes = nil
                        } label: {
                            Label(L("Fokus starten (\(idleMinutes ?? focus.plan.minutes(for: .focus)) min)"), systemImage: "play.fill")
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

                if settings.focusSound == .link {
                    Divider()
                    linkRow
                }
                if settings.focusSound == .music {
                    Divider()
                    musicFolderRow
                }
            }
            .padding(6)
            .dropDestination(for: URL.self) { urls, _ in
                importMusic(urls)
            } isTargeted: { isMusicDropTarget = $0 }
            .overlay {
                if isMusicDropTarget {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(.tint, lineWidth: 2)
                        .accessibilityHidden(true)
                }
            }
        } label: {
            Label("Klang", systemImage: "headphones").font(.headline)
        }
    }

    /// Link zu einer Spotify-Playlist oder Webseite (YouTube …).
    private var linkRow: some View {
        let link = model.settings.settings.focusLink
        let media = MediaLink.parse(link)
        return VStack(alignment: .leading, spacing: 8) {
            TextField("Link", text: Binding(
                get: { model.settings.settings.focusLink },
                set: { value in model.settings.update { $0.focusLink = value } }
            ), prompt: Text(verbatim: "https://open.spotify.com/playlist/…"))
            .textFieldStyle(.roundedBorder)
            .onSubmit { restartLinkIfNeeded() }
            switch media {
            case .spotify(_, let kind)?:
                Label(L("Spotify (\(kind)) – spielt beim Fokus-Start in der Spotify-App, pausiert in Pausen und beim Beenden."),
                      systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            case .web(let url)?:
                Label(L("Wird beim Fokus-Start im Browser geöffnet (\(url.host() ?? "")) – anhalten musst du dort selbst."),
                      systemImage: "safari")
                    .foregroundStyle(.secondary)
            case nil:
                Label(link.isEmpty ? L("Füge den Link einer Spotify-Playlist oder z. B. eines YouTube-Mixes ein.")
                                   : L("Das ist kein gültiger Link."),
                      systemImage: link.isEmpty ? "info.circle" : "exclamationmark.triangle")
                    .foregroundStyle(link.isEmpty ? AnyShapeStyle(.secondary) : AnyShapeStyle(.orange))
            }
        }
        .font(.caption)
    }

    /// Nach einem neuen Link die Wiedergabe neu starten, falls gerade etwas läuft.
    private func restartLinkIfNeeded() {
        guard model.focus.sound.playing == .link else { return }
        if model.focus.isRunning {
            model.focus.updateSound()
        } else if isPreviewing {
            startPreview()
        }
    }

    private var musicFolderRow: some View {
        let settings = model.settings.settings
        let player = model.focus.sound
        let info = musicFolderInfo
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(info.name, systemImage: "folder")
                    .lineLimit(1)
                Spacer()
                Text(info.count == 1 ? L("1 Titel") : L("\(info.count) Titel"))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            HStack {
                Button("Musik hinzufügen …", systemImage: "plus") { addMusic() }
                Button("Im Finder zeigen", systemImage: "folder") { revealMusicFolder() }
                Spacer()
                Menu("Ordner") {
                    Button("Anderen Ordner wählen …") { chooseMusicFolder() }
                    if settings.musicFolderBookmark != nil {
                        Button("Organizer-Musikordner verwenden") { useDefaultMusicFolder() }
                    }
                }
                .fixedSize()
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
            Text("Zieh Musikdateien (MP3, M4A, WAV, FLAC) auf dieses Feld oder leg sie im Finder in den Ordner – sie laufen zufällig gemischt. Freie Lofi-Musik zum Herunterladen (CC0) gibt es z. B. bei OpenGameArt und im Free Music Archive.")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(spacing: 12) {
                Link("OpenGameArt: Lofi (CC0)", destination: URL(string: "https://opengameart.org/art-search-advanced?keys=lofi&field_art_licenses_tid%5B%5D=4")!)
                Link("Free Music Archive: HoliznaCC0", destination: URL(string: "https://freemusicarchive.org/music/holiznacc0/")!)
            }
            .font(.caption)
        }
    }

    /// Name und Anzahl der Titel im aktuellen Musikordner.
    private var musicFolderInfo: (name: String, count: Int) {
        let _ = musicRevision
        let settings = model.settings.settings
        let name = settings.musicFolderBookmark == nil ? L("Musik › Organizer") : (settings.musicFolderName ?? L("Eigener Ordner"))
        guard let (url, scoped) = FocusSoundPlayer.resolveMusicFolder(bookmark: settings.musicFolderBookmark) else { return (name, 0) }
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        return (name, FocusSoundPlayer.tracks(in: url).count)
    }

    private func revealMusicFolder() {
        guard let (url, scoped) = FocusSoundPlayer.resolveMusicFolder(bookmark: model.settings.settings.musicFolderBookmark) else {
            model.focus.sound.lastError = L("Der Musikordner ~/Musik/Organizer konnte nicht angelegt werden.")
            return
        }
        NSWorkspace.shared.open(url)
        if scoped { url.stopAccessingSecurityScopedResource() }
    }

    /// Dateien auswählen und in den Musikordner kopieren.
    private func addMusic() {
        let panel = NSOpenPanel()
        panel.title = L("Musik hinzufügen")
        panel.message = L("Die gewählten Dateien werden in den Musikordner kopiert.")
        panel.prompt = L("Hinzufügen")
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.audio]
        guard panel.runModal() == .OK else { return }
        importMusic(panel.urls)
    }

    @discardableResult
    private func importMusic(_ urls: [URL]) -> Bool {
        let settings = model.settings.settings
        guard let (folder, scoped) = FocusSoundPlayer.resolveMusicFolder(bookmark: settings.musicFolderBookmark) else {
            model.focus.sound.lastError = L("Der Musikordner ~/Musik/Organizer konnte nicht angelegt werden.")
            return false
        }
        defer { if scoped { folder.stopAccessingSecurityScopedResource() } }
        do {
            let copied = try FocusSoundPlayer.importTracks(urls, into: folder)
            musicRevision += 1
            guard copied > 0 else {
                model.focus.sound.lastError = L("Keine Audiodateien dabei. Unterstützt werden MP3, M4A, WAV, AIFF und FLAC.")
                return false
            }
            model.focus.sound.lastError = nil
            if settings.focusSound != .music { model.settings.update { $0.focusSound = .music } }
            return true
        } catch {
            model.focus.sound.lastError = L("Musik konnte nicht kopiert werden: \(localizedMessage(error))")
            return false
        }
    }

    private func useDefaultMusicFolder() {
        model.settings.update {
            $0.musicFolderBookmark = nil
            $0.musicFolderName = nil
        }
        musicRevision += 1
        restartMusicIfNeeded()
    }

    /// Nach einem Ordnerwechsel neu starten, damit der neue Ordner gilt.
    private func restartMusicIfNeeded() {
        guard model.focus.sound.playing == .music else { return }
        model.focus.sound.play(.none, volume: 0, musicFolder: nil)
        if model.focus.isRunning {
            model.focus.updateSound()
        } else if isPreviewing {
            startPreview()
        }
    }

    private func choose(_ sound: FocusSound) {
        model.settings.update { $0.focusSound = sound }
        if sound == .music { _ = try? FocusSoundPlayer.ensureDefaultMusicFolder() }
        if model.focus.isRunning {
            model.focus.updateSound()
        } else if isPreviewing {
            startPreview()
        }
    }

    private func startPreview() {
        let settings = model.settings.settings
        guard settings.focusSound != .none else { return stopPreview() }
        model.focus.sound.play(settings.focusSound, volume: settings.soundVolume, musicFolder: settings.musicFolderBookmark,
                               link: settings.focusLink)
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
            musicRevision += 1
            restartMusicIfNeeded()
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
                Toggle("Glocke beim Wechsel zwischen Fokus und Pause", isOn: Binding(
                    get: { model.settings.settings.chimeOnPhaseChange },
                    set: { value in model.settings.update { $0.chimeOnPhaseChange = value } }
                ))
                .help("Kurzer Glockenton, wenn eine Fokus- oder Pausenphase beginnt oder abgelaufen ist")
                Toggle("Mini-Timer, wenn Organizer im Hintergrund ist", isOn: Binding(
                    get: { model.settings.settings.showsFocusMiniTimer },
                    set: { value in model.settings.update { $0.showsFocusMiniTimer = value } }
                ))
                .help("Kleines Fenster oben rechts mit Restzeit, Anhalten und Beenden – auch wenn Organizer minimiert ist")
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

/// Großer Ring mit Restzeit und Phase. Am Ring drehen ändert die Zeit in ganzen Minuten: im Uhrzeigersinn
/// mehr, dagegen weniger; eine volle Umdrehung sind 60 Minuten. Vor dem Start gilt das für die nächste
/// Runde, während einer Phase für deren Restzeit.
private struct TimerRing: View {
    @Environment(AppModel.self) private var model
    /// Vor dem Start am Ring eingestellte Minuten (nil = wie in den Einstellungen).
    @Binding var idleMinutes: Int?
    @State private var drag: (angle: Double, turned: Double, baseMinutes: Int, lastMinutes: Int)?

    private static let maxMinutes = 180

    /// Winkel des Punkts um die Ringmitte, im Uhrzeigersinn ab 12 Uhr, in Grad.
    private func angle(of point: CGPoint, in size: CGSize) -> Double {
        let dx = point.x - size.width / 2, dy = point.y - size.height / 2
        return atan2(dx, -dy) * 180 / .pi
    }

    private func dial(start: CGPoint, location: CGPoint, size: CGSize) {
        let focus = model.focus
        guard focus.isRunning || !focus.isActive else { return }
        let current = angle(of: location, in: size)
        var state = drag ?? {
            let minutes = focus.isRunning
                ? Int((focus.remaining / 60).rounded(.up))
                : idleMinutes ?? focus.plan.minutes(for: .focus)
            return (angle(of: start, in: size), 0, minutes, minutes)
        }()
        var delta = current - state.angle
        if delta > 180 { delta -= 360 } else if delta < -180 { delta += 360 }
        state.turned += delta
        state.angle = current
        let minutes = min(max(state.baseMinutes + Int((state.turned / 6).rounded()), 1), Self.maxMinutes)
        if minutes != state.lastMinutes {
            state.lastMinutes = minutes
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            if focus.isRunning { focus.setRemaining(minutes: minutes) } else { idleMinutes = minutes }
        }
        drag = state
    }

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
                .animation(drag == nil ? .linear(duration: 1) : nil, value: focus.progress)
            VStack(spacing: 4) {
                Text(FocusService.clock(focus.isRunning
                    ? focus.remaining
                    : TimeInterval((focus.isActive ? focus.plan.minutes(for: phase) : idleMinutes ?? focus.plan.minutes(for: phase)) * 60)))
                    .font(.system(size: 44, weight: .semibold, design: .rounded).monospacedDigit())
                    .contentTransition(.numericText(countsDown: true))
                Text(focus.isPaused ? L("Angehalten") : FocusService.phaseTitle(phase))
                    .font(.headline)
                    .foregroundStyle(phase.isBreak ? AnyShapeStyle(.green) : AnyShapeStyle(.secondary))
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAdjustableAction { direction in
            let focus = model.focus
            let step = direction == .increment ? 1 : -1
            if focus.isRunning {
                focus.setRemaining(minutes: Int((focus.remaining / 60).rounded(.up)) + step)
            } else if !focus.isActive {
                idleMinutes = min(max((idleMinutes ?? focus.plan.minutes(for: .focus)) + step, 1), Self.maxMinutes)
            }
        }
        // Ganz oben, damit nichts anderes die Maus abfängt.
        .overlay {
            GeometryReader { proxy in
                RingDragCatcher(
                    help: focus.isRunning || !focus.isActive ? L("Am Ring drehen, um die Zeit zu ändern") : nil,
                    changed: { start, location in dial(start: start, location: location, size: proxy.size) },
                    ended: { drag = nil }
                )
            }
        }
    }
}

/// Fängt Klicken und Ziehen über dem Ring direkt ab – auch wenn das Fenster gerade nicht vorne ist.
/// Ein Klick ohne Ziehen ändert nichts.
private struct RingDragCatcher: NSViewRepresentable {
    let help: String?
    let changed: (_ start: CGPoint, _ location: CGPoint) -> Void
    let ended: () -> Void

    final class CatcherView: NSView {
        var changed: ((CGPoint, CGPoint) -> Void)?
        var ended: (() -> Void)?
        private var start: CGPoint?

        override var isFlipped: Bool { true }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func mouseDown(with event: NSEvent) {
            start = convert(event.locationInWindow, from: nil)
        }

        override func mouseDragged(with event: NSEvent) {
            guard let start else { return }
            changed?(start, convert(event.locationInWindow, from: nil))
        }

        override func mouseUp(with event: NSEvent) {
            start = nil
            ended?()
        }

        override func resetCursorRects() {
            addCursorRect(bounds, cursor: .openHand)
        }
    }

    func makeNSView(context: Context) -> CatcherView {
        let view = CatcherView()
        view.toolTip = help
        view.changed = changed
        view.ended = ended
        return view
    }

    func updateNSView(_ view: CatcherView, context: Context) {
        view.toolTip = help
        view.changed = changed
        view.ended = ended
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
