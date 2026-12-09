import AppKit
import AVFoundation
import Observation
import OrganizerCore

/// Hintergrundklang während des Fokus.
nonisolated enum FocusSound: String, Codable, CaseIterable, Identifiable, Sendable {
    case none, rain, ocean, white, pink, brown, music, link

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: L("Stille")
        case .rain: L("Regen")
        case .ocean: L("Meeresrauschen")
        case .white: L("Weißes Rauschen")
        case .pink: L("Rosa Rauschen")
        case .brown: L("Braunes Rauschen")
        case .music: L("Eigene Musik")
        case .link: L("Playlist-Link")
        }
    }

    var systemImage: String {
        switch self {
        case .none: "speaker.slash"
        case .rain: "cloud.rain"
        case .ocean: "water.waves"
        case .white: "waveform"
        case .pink: "waveform.path"
        case .brown: "waveform.path.ecg"
        case .music: "music.note.list"
        case .link: "link"
        }
    }

    /// Klänge, die Organizer selbst erzeugt (kein Download, keine Lizenz).
    var isGenerated: Bool { ![.none, .music, .link].contains(self) }
}

/// Spielt erzeugte Klänge (Regen, Meer, Rauschen) oder Musik aus einem selbst gewählten Ordner.
/// Organizer hat keinen Internetzugang – gestreamt wird nichts.
@Observable
final class FocusSoundPlayer: NSObject, AVAudioPlayerDelegate {
    static let musicExtensions: Set<String> = ["mp3", "m4a", "aac", "wav", "aiff", "aif", "caf", "flac"]

    private(set) var playing: FocusSound?
    /// Titel des gerade laufenden Musikstücks.
    private(set) var currentTrack: String?
    var lastError: String?

    @ObservationIgnored private var engine: AVAudioEngine?
    @ObservationIgnored private var generator: NoiseGenerator?
    @ObservationIgnored private var musicPlayer: AVAudioPlayer?
    @ObservationIgnored private var playlist: [URL] = []
    @ObservationIgnored private var playlistIndex = 0
    @ObservationIgnored private var folderURL: URL?
    /// Wo die Musik zuletzt angehalten wurde (Reihenfolge, Stück, Stelle). So geht es nach „Anhalten“ oder
    /// einer Pause mit demselben Song an derselben Stelle weiter, statt neu gemischt von vorn.
    @ObservationIgnored private var musicFolderPath: String?
    @ObservationIgnored private var musicResume: (folder: String, order: [URL], index: Int, time: TimeInterval)?
    @ObservationIgnored private var fadeTask: Task<Void, Never>?
    @ObservationIgnored private var volume: Float = 0.5
    /// Link, der gerade läuft (für „Playlist-Link“).
    @ObservationIgnored private var currentLink = ""
    /// In dieser Sitzung bei Spotify gestartete Playlist – dann setzt „Weiter“ fort, statt neu zu beginnen.
    @ObservationIgnored private var spotifyURI: String?
    /// Zuletzt im Browser geöffneter Link, damit er nicht bei jeder Fokus-Runde ein neues Fenster öffnet.
    @ObservationIgnored private var openedWeb: (url: URL, at: Date)?
    static let spotifyBundleID = "com.spotify.client"

    // MARK: - Steuern

    /// Startet einen Klang (oder wechselt ihn). Musik braucht den Ordner als Security-Scoped Bookmark.
    func play(_ sound: FocusSound, volume: Double, musicFolder: Data?, link: String = "") {
        self.volume = Float(min(max(volume, 0), 1))
        if playing == sound, sound != .link || link == currentLink {
            setVolume(volume)
            return
        }
        stopNow()
        switch sound {
        case .none:
            return
        case .music:
            startMusic(bookmark: musicFolder)
        case .link:
            startLink(link)
        default:
            startGenerated(sound)
        }
    }

    func setVolume(_ value: Double) {
        volume = Float(min(max(value, 0), 1))
        fadeTask?.cancel()
        engine?.mainMixerNode.outputVolume = volume
        musicPlayer?.volume = volume
    }

    /// Leise ausblenden und anhalten.
    func stop() {
        guard playing != nil else { return }
        fadeTask?.cancel()
        fadeTask = Task { [weak self] in
            for step in stride(from: 1.0, through: 0.0, by: -0.1) {
                guard let self, !Task.isCancelled else { return }
                self.engine?.mainMixerNode.outputVolume = self.volume * Float(step)
                self.musicPlayer?.volume = self.volume * Float(step)
                try? await Task.sleep(for: .milliseconds(60))
            }
            guard !Task.isCancelled else { return }
            self?.stopNow()
        }
    }

    /// Nächstes Stück im Musikordner.
    func nextTrack() {
        guard playing == .music, !playlist.isEmpty else { return }
        playTrack(at: playlistIndex + 1)
    }

    private func stopNow() {
        fadeTask?.cancel()
        if playing == .music, let player = musicPlayer, !playlist.isEmpty {
            // Eine Sekunde zurück, damit nach dem Ausblenden nichts fehlt.
            musicResume = (musicFolderPath ?? "", playlist, playlistIndex, max(player.currentTime - 1, 0))
        }
        if playing == .link, spotifyURI != nil { runSpotify("pause") }
        engine?.stop()
        engine = nil
        generator = nil
        musicPlayer?.stop()
        musicPlayer = nil
        folderURL?.stopAccessingSecurityScopedResource()
        folderURL = nil
        playlist = []
        currentTrack = nil
        playing = nil
    }

    // MARK: - Playlist-Link

    /// Spotify-Links steuern die Spotify-App (Wiedergabe startet bzw. setzt fort, Pause hält an).
    /// Andere Links (z. B. YouTube) öffnet Organizer im Browser – höchstens alle vier Stunden neu.
    private func startLink(_ text: String) {
        guard let media = MediaLink.parse(text) else {
            lastError = L("Bitte einen Link zu einer Spotify-Playlist oder einer Webseite (z. B. YouTube) eintragen.")
            return
        }
        currentLink = text
        switch media {
        case .spotify(let uri, _):
            guard NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.spotifyBundleID) != nil else {
                lastError = L("Spotify ist auf diesem Mac nicht installiert.")
                return
            }
            runSpotify(spotifyURI == uri ? "play" : "play track \"\(uri)\"")
            spotifyURI = uri
            playing = .link
            lastError = nil
        case .web(let url):
            if let openedWeb, openedWeb.url == url, Date.now.timeIntervalSince(openedWeb.at) < 4 * 3600 {
                playing = .link
                return
            }
            NSWorkspace.shared.open(url)
            openedWeb = (url, .now)
            playing = .link
            lastError = nil
        }
    }

    /// Befehl an die Spotify-App (Apple Events). Läuft im Hintergrund, Fehler landen in `lastError`.
    private func runSpotify(_ command: String) {
        let source = "tell application id \"\(Self.spotifyBundleID)\" to \(command)"
        Task.detached {
            var error: NSDictionary?
            NSAppleScript(source: source)?.executeAndReturnError(&error)
            let code = error?[NSAppleScript.errorNumber] as? Int
            guard let code else { return }
            await MainActor.run { [weak self] in
                self?.lastError = code == -1743
                    ? L("Organizer darf Spotify nicht steuern. Erlaube es unter Systemeinstellungen › Datenschutz & Sicherheit › Automation.")
                    : L("Spotify konnte nicht gesteuert werden (Fehler \(code)).")
            }
        }
    }

    // MARK: - Erzeugte Klänge

    private func startGenerated(_ sound: FocusSound) {
        let engine = AVAudioEngine()
        let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)!
        let generator = NoiseGenerator(sound: sound, sampleRate: 44_100)
        let source = NoiseGenerator.sourceNode(for: generator, format: format)
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = 0
        do {
            try engine.start()
        } catch {
            lastError = L("Klang konnte nicht gestartet werden: \(localizedMessage(error))")
            return
        }
        self.engine = engine
        self.generator = generator
        playing = sound
        fadeIn()
    }

    private func fadeIn() {
        fadeTask?.cancel()
        fadeTask = Task { [weak self] in
            for step in stride(from: 0.1, through: 1.0, by: 0.1) {
                guard let self, !Task.isCancelled else { return }
                self.engine?.mainMixerNode.outputVolume = self.volume * Float(step)
                self.musicPlayer?.volume = self.volume * Float(step)
                try? await Task.sleep(for: .milliseconds(80))
            }
        }
    }

    // MARK: - Musik

    /// Musikstücke im Ordner (ohne Unterordner), zufällig gemischt.
    static func tracks(in folder: URL) -> [URL] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil,
                                                                   options: [.skipsHiddenFiles])) ?? []
        return files.filter { musicExtensions.contains($0.pathExtension.lowercased()) }
    }

    // MARK: Organizer-Musikordner

    /// Der eigene Musikordner von Organizer: `~/Musik/Organizer`. Dateien, die dort liegen, spielt „Eigene Musik“ ab,
    /// solange kein anderer Ordner gewählt ist. In der Sandbox zeigt `musicDirectory` auf den Container,
    /// darum wird der echte Benutzerordner verwendet.
    static var defaultMusicFolder: URL {
        let home = getpwuid(getuid()).flatMap { String(validatingCString: $0.pointee.pw_dir) }
            .map { URL(filePath: $0, directoryHint: .isDirectory) } ?? URL.homeDirectory
        return home.appending(path: "Music", directoryHint: .isDirectory)
            .appending(path: "Organizer", directoryHint: .isDirectory)
    }

    /// Legt `~/Musik/Organizer` an, falls es ihn noch nicht gibt.
    @discardableResult
    static func ensureDefaultMusicFolder() throws -> URL {
        let folder = defaultMusicFolder
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// Ordner, aus dem „Eigene Musik“ spielt: der gewählte (Bookmark) oder der Organizer-Musikordner.
    /// Beim gewählten Ordner muss der Aufrufer `stopAccessingSecurityScopedResource()` aufrufen, wenn `scoped` gesetzt ist.
    static func resolveMusicFolder(bookmark: Data?) -> (url: URL, scoped: Bool)? {
        if let bookmark {
            guard let (url, _) = try? SecurityScopedBookmark.resolve(bookmark),
                  url.startAccessingSecurityScopedResource() else { return nil }
            return (url, true)
        }
        return (try? ensureDefaultMusicFolder()).map { ($0, false) }
    }

    /// Kopiert Audiodateien in den Musikordner. Gleichnamige Dateien bekommen eine Nummer.
    /// - Returns: wie viele Dateien kopiert wurden.
    static func importTracks(_ files: [URL], into folder: URL) throws -> Int {
        var copied = 0
        for file in files where musicExtensions.contains(file.pathExtension.lowercased()) {
            let scoped = file.startAccessingSecurityScopedResource()
            defer { if scoped { file.stopAccessingSecurityScopedResource() } }
            let base = file.deletingPathExtension().lastPathComponent
            var target = folder.appending(path: file.lastPathComponent)
            var number = 2
            while FileManager.default.fileExists(atPath: target.path(percentEncoded: false)) {
                target = folder.appending(path: "\(base) \(number).\(file.pathExtension)")
                number += 1
            }
            try FileManager.default.copyItem(at: file, to: target)
            copied += 1
        }
        return copied
    }

    private func startMusic(bookmark: Data?) {
        guard let (url, scoped) = Self.resolveMusicFolder(bookmark: bookmark) else {
            lastError = bookmark == nil
                ? L("Der Musikordner ~/Musik/Organizer konnte nicht angelegt werden.")
                : L("Organizer hat keinen Zugriff mehr auf den Musikordner. Wähle ihn bitte erneut aus.")
            return
        }
        let tracks = Self.tracks(in: url)
        guard !tracks.isEmpty else {
            if scoped { url.stopAccessingSecurityScopedResource() }
            lastError = L("Im Musikordner liegen noch keine Audiodateien (MP3, M4A, WAV, AIFF, FLAC). Zieh sie einfach auf „Eigene Musik“.")
            return
        }
        folderURL = scoped ? url : nil
        musicFolderPath = url.standardizedFileURL.path
        playing = .music
        // Gleicher Ordner mit denselben Stücken: dort weitermachen, wo zuletzt angehalten wurde.
        if let resume = musicResume, resume.folder == musicFolderPath,
           Set(resume.order.map(\.standardizedFileURL)) == Set(tracks.map(\.standardizedFileURL)) {
            playlist = resume.order
            playTrack(at: resume.index, startingAt: resume.time)
        } else {
            playlist = tracks.shuffled()
            playTrack(at: 0)
        }
    }

    private func playTrack(at index: Int, startingAt time: TimeInterval = 0, attempts: Int = 0) {
        guard !playlist.isEmpty, attempts < playlist.count else {
            lastError = L("Keines der Musikstücke ließ sich abspielen.")
            stopNow()
            return
        }
        playlistIndex = index % playlist.count
        let url = playlist[playlistIndex]
        do {
            let player = try AVAudioPlayer(contentsOf: url)
            player.delegate = self
            player.volume = volume
            if time > 0, time < player.duration - 2 { player.currentTime = time }
            player.play()
            musicPlayer = player
            currentTrack = url.deletingPathExtension().lastPathComponent
            lastError = nil
        } catch {
            playTrack(at: playlistIndex + 1, attempts: attempts + 1)
        }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let finished = ObjectIdentifier(player)
        Task { @MainActor in
            guard let current = self.musicPlayer, ObjectIdentifier(current) == finished, self.playing == .music else { return }
            self.playTrack(at: self.playlistIndex + 1)
        }
    }
}

/// Erzeugt Rauschen in Echtzeit. Läuft auf dem Audio-Thread: keine Speicheranforderungen, keine Sperren,
/// darum liegt der ganze Zustand in einem festen Speicherblock.
nonisolated private final class NoiseGenerator: @unchecked Sendable {
    private let sound: FocusSound
    private let sampleRate: Float
    private var seed: UInt64 = 0x9E37_79B9_7F4A_7C15

    // Aufteilung des Zustands je Kanal (c = 0 oder 1)
    private static let pinkBase = 0       // 7 Werte je Kanal: 0…13
    private static let brownBase = 14
    private static let lowBase = 16
    private static let rumbleBase = 18
    private static let dropLevelBase = 20
    private static let dropToneBase = 22
    private static let rainWarmBase = 24     // 3 Filterstufen je Kanal: 24…29
    private static let stateCount = 30
    private let state = UnsafeMutablePointer<Float>.allocate(capacity: stateCount)

    // Meer: Wellen mit zufälliger Länge
    private var waveTime: Float = 0
    private var waveLength: Float = 8
    private var wavePeak: Float = 1

    init(sound: FocusSound, sampleRate: Float) {
        self.sound = sound
        self.sampleRate = sampleRate
        state.initialize(repeating: 0, count: Self.stateCount)
    }

    deinit {
        state.deallocate()
    }

    /// Knoten für die Audio-Engine. Bewusst `nonisolated`, damit der Render-Block nicht an den Main Actor gebunden ist.
    static func sourceNode(for generator: NoiseGenerator, format: AVAudioFormat) -> AVAudioSourceNode {
        AVAudioSourceNode(format: format) { _, _, frameCount, audioBufferList -> OSStatus in
            generator.render(frameCount: Int(frameCount), buffers: UnsafeMutableAudioBufferListPointer(audioBufferList))
            return noErr
        }
    }

    @inline(__always) private func random() -> Float {
        // xorshift64*
        seed ^= seed >> 12
        seed ^= seed << 25
        seed ^= seed >> 27
        let value = seed &* 2_685_821_657_736_338_717
        return Float(value >> 40) / Float(1 << 24) * 2 - 1
    }

    @inline(__always) private func pinkSample(_ c: Int) -> Float {
        let white = random()
        let b = state + Self.pinkBase + c * 7
        b[0] = 0.99886 * b[0] + white * 0.0555179
        b[1] = 0.99332 * b[1] + white * 0.0750759
        b[2] = 0.96900 * b[2] + white * 0.1538520
        b[3] = 0.86650 * b[3] + white * 0.3104856
        b[4] = 0.55000 * b[4] + white * 0.5329522
        b[5] = -0.7616 * b[5] - white * 0.0168980
        let value = b[0] + b[1] + b[2] + b[3] + b[4] + b[5] + b[6] + white * 0.5362
        b[6] = white * 0.115926
        return value * 0.09
    }

    @inline(__always) private func brownSample(_ c: Int) -> Float {
        let b = state + Self.brownBase + c
        b.pointee = (b.pointee + 0.02 * random()) / 1.02
        return b.pointee * 3.0
    }

    func render(frameCount: Int, buffers: UnsafeMutableAudioBufferListPointer) {
        guard buffers.count >= 2,
              let left = buffers[0].mData?.assumingMemoryBound(to: Float.self),
              let right = buffers[1].mData?.assumingMemoryBound(to: Float.self) else {
            for buffer in buffers { memset(buffer.mData, 0, Int(buffer.mDataByteSize)) }
            return
        }
        for frame in 0..<frameCount {
            // Begrenzen, falls sich Spitzen einmal addieren.
            left[frame] = min(max(sample(0), -0.98), 0.98)
            right[frame] = min(max(sample(1), -0.98), 0.98)
            if sound == .ocean { advanceWave() }
        }
    }

    @inline(__always) private func sample(_ c: Int) -> Float {
        switch sound {
        case .white: random() * 0.25
        case .pink: pinkSample(c)
        case .brown: brownSample(c)
        case .ocean: oceanSample(c)
        case .rain: rainSample(c)
        case .none, .music, .link: 0
        }
    }

    // MARK: Meer

    private func advanceWave() {
        waveTime += 1 / sampleRate
        if waveTime >= waveLength {
            waveTime = 0
            waveLength = 6 + (random() + 1) * 2.5      // 6–11 Sekunden
            wavePeak = 0.6 + (random() + 1) * 0.2      // 0.6–1.0
        }
    }

    @inline(__always) private func oceanSample(_ c: Int) -> Float {
        // Welle: langsam an, Bruch, langes Auslaufen; die Kanäle leicht versetzt.
        let phase = min(max(waveTime / waveLength + (c == 0 ? 0 : 0.04), 0), 1)
        let swell = phase < 0.45 ? (phase / 0.45) * (phase / 0.45) : pow(1 - (phase - 0.45) / 0.55, 1.6)
        let envelope = 0.15 + 0.85 * swell * wavePeak
        // Je höher die Welle, desto heller das Rauschen.
        let cutoff: Float = 0.02 + 0.25 * envelope
        let low = state + Self.lowBase + c
        let rumble = state + Self.rumbleBase + c
        low.pointee += cutoff * (pinkSample(c) - low.pointee)
        rumble.pointee += 0.004 * (brownSample(c) - rumble.pointee)
        return low.pointee * envelope * 1.6 + rumble.pointee * 0.45
    }

    // MARK: Regen

    @inline(__always) private func rainSample(_ c: Int) -> Float {
        // Gleichmäßiges, warmes Rauschen: rosa Rauschen, zweimal tiefpassgefiltert (Höhen gedämpft, damit es
        // nicht zischt), dazu ein wenig vom helleren Anteil und ohne ganz tiefes Brummen.
        let warm = state + Self.rainWarmBase + c * 3
        let input = pinkSample(c)
        warm[0] += 0.35 * (input - warm[0])      // erste Stufe, etwa 2,7 kHz
        warm[1] += 0.30 * (warm[0] - warm[1])    // zweite Stufe, steiler
        warm[2] += 0.004 * (warm[1] - warm[2])   // ganz tiefe Anteile (Brummen) entfernen
        let bed = (warm[1] - warm[2]) * 1.4 + (warm[0] - warm[1]) * 0.9

        // Dichtes, weiches Prasseln: viele leise, kurze Tropfen (etwa 180 pro Sekunde) statt einzelner Klicks.
        let level = state + Self.dropLevelBase + c
        let tone = state + Self.dropToneBase + c
        if random() > 1 - 2 * 180 / sampleRate {
            level.pointee = 0.15 + (random() + 1) * 0.12
        }
        level.pointee *= 0.993
        tone.pointee += 0.12 * (random() - tone.pointee)
        let drop = tone.pointee * level.pointee

        // Tiefes Grollen von weiter weg.
        let rumble = state + Self.rumbleBase + c
        rumble.pointee += 0.002 * (brownSample(c) - rumble.pointee)
        return bed + drop * 0.9 + rumble.pointee * 0.9
    }
}
