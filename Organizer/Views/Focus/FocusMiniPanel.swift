import AppKit
import OrganizerCore
import SwiftUI

/// Kleines schwebendes Fenster mit Restzeit und Knöpfen, solange Fokus läuft und Organizer minimiert ist
/// oder im Hintergrund liegt. Erscheint oben rechts, lässt sich verschieben (die Position bleibt gespeichert)
/// und nimmt der App, in der du gerade arbeitest, den Fokus nicht weg.
@MainActor
final class FocusMiniPanelController {
    private unowned let model: AppModel
    private var panel: NSPanel?
    private var watcher: Task<Void, Never>?

    init(model: AppModel) {
        self.model = model
    }

    /// Prüft jede halbe Sekunde, ob das Fenster gezeigt werden soll.
    func start() {
        guard watcher == nil else { return }
        watcher = Task { [weak self] in
            while !Task.isCancelled {
                self?.update()
                try? await Task.sleep(for: .milliseconds(500))
            }
        }
    }

    private var mainWindow: NSWindow? {
        // SwiftUI vergibt für `Window(id: "main")` Kennungen wie „main-AppWindow-1“.
        NSApp.windows.first { ($0.identifier?.rawValue ?? "").hasPrefix("main") }
            ?? NSApp.windows.first { $0.canBecomeMain && !($0 is NSPanel) }
    }

    /// Sichtbar, wenn Fokus aktiv ist und das Hauptfenster nicht vorne zu sehen ist.
    private var shouldShow: Bool {
        guard model.settings.settings.showsFocusMiniTimer, model.focus.isActive, model.isVisible(.focus) else { return false }
        guard NSApp.isActive, let window = mainWindow else { return true }
        return window.isMiniaturized || !window.isVisible
    }

    private func update() {
        if shouldShow {
            if panel == nil { panel = makePanel() }
            if panel?.isVisible == false { panel?.orderFrontRegardless() }
        } else if panel?.isVisible == true {
            panel?.orderOut(nil)
        }
    }

    private func makePanel() -> NSPanel {
        let size = NSSize(width: 270, height: 112)
        let panel = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                            styleMask: [.nonactivatingPanel, .borderless, .fullSizeContentView],
                            backing: .buffered, defer: false)
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.isMovableByWindowBackground = true
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isReleasedWhenClosed = false
        panel.title = L("Fokus")

        let hosting = NSHostingView(rootView: FocusMiniView(
            openApp: { [weak self] in self?.openMainWindow() },
            drag: { [weak self] ended in self?.drag(ended: ended) }
        ).environment(model))
        hosting.frame = NSRect(origin: .zero, size: size)
        panel.contentView = hosting

        // Oben rechts auf dem Bildschirm mit der Maus, unterhalb der Menüleiste – oder die gemerkte Position.
        if !panel.setFrameUsingName("OrganizerFocusMini") {
            let screen = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main
            if let visible = screen?.visibleFrame {
                panel.setFrameOrigin(NSPoint(x: visible.maxX - size.width - 16, y: visible.maxY - size.height - 12))
            }
        }
        panel.setFrameAutosaveName("OrganizerFocusMini")
        return panel
    }

    /// Verschieben: Das Fenster folgt dem Mauszeiger, solange gezogen wird. macOS merkt sich die Position.
    private var dragStart: (mouse: NSPoint, origin: NSPoint)?

    private func drag(ended: Bool) {
        guard let panel else { return }
        let mouse = NSEvent.mouseLocation
        if ended {
            dragStart = nil
            panel.saveFrame(usingName: "OrganizerFocusMini")
            return
        }
        let start = dragStart ?? (mouse, panel.frame.origin)
        dragStart = start
        var origin = NSPoint(x: start.origin.x + mouse.x - start.mouse.x, y: start.origin.y + mouse.y - start.mouse.y)
        // Nicht ganz aus dem Bildschirm schieben.
        if let visible = (NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? panel.screen)?.visibleFrame {
            origin.x = min(max(origin.x, visible.minX - panel.frame.width + 40), visible.maxX - 40)
            origin.y = min(max(origin.y, visible.minY), visible.maxY - panel.frame.height)
        }
        panel.setFrameOrigin(origin)
    }

    private func openMainWindow() {
        panel?.orderOut(nil)
        NSApp.activate()
        if let window = mainWindow {
            if window.isMiniaturized { window.deminiaturize(nil) }
            window.makeKeyAndOrderFront(nil)
        }
        model.sidebarSelection = .focus
    }
}

/// Inhalt des Mini-Timers.
private struct FocusMiniView: View {
    @Environment(AppModel.self) private var model
    let openApp: () -> Void
    let drag: (_ ended: Bool) -> Void

    var body: some View {
        let focus = model.focus
        let phase = focus.session?.phase ?? focus.waiting ?? .focus
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: phase.isBreak ? "cup.and.saucer.fill" : "timer")
                    .foregroundStyle(phase.isBreak ? AnyShapeStyle(.green) : AnyShapeStyle(.tint))
                if focus.session != nil {
                    Text(FocusService.clock(focus.remaining))
                        .font(.system(size: 26, weight: .semibold, design: .rounded).monospacedDigit())
                        .contentTransition(.numericText(countsDown: true))
                } else {
                    Text(L("Als Nächstes: \(FocusService.phaseTitle(phase))"))
                        .font(.headline)
                }
                Spacer(minLength: 0)
                Text(focus.isPaused ? L("Angehalten") : FocusService.phaseTitle(focus.session?.phase ?? phase))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(focus.cycleTask?.title ?? L("Fokus ohne Aufgabe"))
                .font(.caption)
                .lineLimit(1)
                .foregroundStyle(.secondary)
            HStack(spacing: 4) {
                nowPlaying
                Spacer(minLength: 6)
                controls
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(width: 270, height: 112)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.separator.opacity(0.6)))
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        // An einer freien Stelle anfassen und ziehen, um den Mini-Timer zu verschieben.
        .gesture(DragGesture(minimumDistance: 2, coordinateSpace: .global)
            .onChanged { _ in drag(false) }
            .onEnded { _ in drag(true) })
        .help("Zum Verschieben an einer freien Stelle ziehen")
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
    }

    /// Was gerade läuft: Songname bei eigener Musik, sonst der Klang (z. B. „Regen“).
    @ViewBuilder
    private var nowPlaying: some View {
        let player = model.focus.sound
        if let sound = player.playing, sound != .none {
            let isSong = sound == .music && player.currentTrack != nil
            Label(isSong ? player.currentTrack ?? "" : sound.title,
                  systemImage: isSong ? "music.note" : sound.systemImage)
                .labelStyle(.titleAndIcon)
                .font(.caption)
                .lineLimit(1)
                .truncationMode(.middle)
                .foregroundStyle(.secondary)
                .help(isSong ? player.currentTrack ?? "" : sound.title)
        }
    }

    @ViewBuilder
    private var controls: some View {
        let focus = model.focus
        if focus.session != nil {
            if focus.isPaused {
                Button("Weiter", systemImage: "play.fill") { focus.resume() }.help("Weiter")
            } else {
                Button("Anhalten", systemImage: "pause.fill") { focus.pause() }.help("Anhalten")
            }
            Button("+5 min", systemImage: "goforward.5") { focus.extend(byMinutes: 5) }.help("Um 5 Minuten verlängern")
            Button("Überspringen", systemImage: "forward.end.fill") { focus.skip() }.help("Zur nächsten Phase")
        } else if let next = focus.waiting {
            Button(next.isBreak ? L("Pause starten") : L("Nächste Runde starten"), systemImage: "play.fill") { focus.startWaiting() }
                .help(next.isBreak ? L("Pause starten") : L("Nächste Runde starten"))
        }
        Button("Beenden", systemImage: "stop.fill") { focus.stop() }.help("Beenden")
        Button("Organizer öffnen", systemImage: "arrow.up.forward.app") { openApp() }.help("Organizer öffnen")
    }
}
