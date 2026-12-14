import AppKit
import OrganizerCore
import SwiftUI

/// Zustand des Mini-Timers: klein (nur Restzeit) oder aufgeklappt (mit Aufgabe, Song und Knöpfen).
@MainActor @Observable
final class FocusMiniState {
    /// Gerade aufgeklappt (Maus darüber oder angeheftet).
    var isExpanded = false
    /// Per Klick angeheftet: bleibt aufgeklappt, auch wenn die Maus weggeht.
    var isPinned = false
}

/// Kleiner schwebender Tab mit der Restzeit, solange Fokus läuft und Organizer minimiert ist oder im
/// Hintergrund liegt. Mit der Maus darüber klappt er auf (Aufgabe, Song, Knöpfe), ein Klick heftet ihn
/// aufgeklappt an. Erscheint oben rechts, lässt sich verschieben (die Position bleibt gespeichert) und
/// nimmt der App, in der du gerade arbeitest, den Fokus nicht weg.
@MainActor
final class FocusMiniPanelController {
    static let compactSize = NSSize(width: 84, height: 32)
    static let expandedSize = NSSize(width: 270, height: 112)

    private unowned let model: AppModel
    private var panel: NSPanel?
    private var watcher: Task<Void, Never>?
    private let state = FocusMiniState()
    private var collapseTask: Task<Void, Never>?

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
            // Beim nächsten Erscheinen wieder klein (außer angeheftet).
            setExpanded(state.isPinned, animated: false)
        }
    }

    // MARK: - Auf- und Zuklappen

    /// Größe ändern. Der Tab klappt zur Bildschirmmitte hin auf: rechts stehend nach links, links stehend nach
    /// rechts, oben nach unten, unten nach oben. Die Ecke zum nächsten Bildschirmrand bleibt stehen, und der Tab
    /// bleibt immer ganz sichtbar.
    private func setExpanded(_ expanded: Bool, animated: Bool = true) {
        state.isExpanded = expanded
        guard let panel else { return }
        let size = expanded ? Self.expandedSize : Self.compactSize
        guard panel.frame.size != size else { return }
        let old = panel.frame
        let visible = (panel.screen ?? NSScreen.main)?.visibleFrame ?? old
        let anchorRight = old.midX >= visible.midX
        let anchorTop = old.midY >= visible.midY
        var frame = NSRect(x: anchorRight ? old.maxX - size.width : old.minX,
                           y: anchorTop ? old.maxY - size.height : old.minY,
                           width: size.width, height: size.height)
        frame.origin.x = min(max(frame.minX, visible.minX), visible.maxX - size.width)
        frame.origin.y = min(max(frame.minY, visible.minY), visible.maxY - size.height)
        if animated {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.15
                panel.animator().setFrame(frame, display: true)
            }
        } else {
            panel.setFrame(frame, display: true)
        }
    }

    private func hover(_ inside: Bool) {
        collapseTask?.cancel()
        if inside {
            setExpanded(true)
        } else if !state.isPinned {
            // Kurz warten, damit der Tab beim Verlassen nicht flackert.
            collapseTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(500))
                guard let self, !Task.isCancelled, !self.state.isPinned,
                      let panel = self.panel, !NSMouseInRect(NSEvent.mouseLocation, panel.frame, false) else { return }
                self.setExpanded(false)
            }
        }
    }

    /// Klick auf den Tab: anheften bzw. lösen.
    private func togglePinned() {
        state.isPinned.toggle()
        if state.isPinned {
            setExpanded(true)
        } else if let panel, !NSMouseInRect(NSEvent.mouseLocation, panel.frame, false) {
            setExpanded(false)
        }
    }

    private func makePanel() -> NSPanel {
        let size = Self.compactSize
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

        let hosting = HoverHostingView(rootView: AnyView(FocusMiniView(
            state: state,
            openApp: { [weak self] in self?.openMainWindow() },
            drag: { [weak self] ended in self?.drag(ended: ended) },
            togglePinned: { [weak self] in self?.togglePinned() }
        ).environment(model)))
        hosting.onHover = { [weak self] inside in self?.hover(inside) }
        hosting.frame = NSRect(origin: .zero, size: size)
        hosting.autoresizingMask = [.width, .height]
        panel.contentView = hosting

        // Oben rechts auf dem Bildschirm mit der Maus, unterhalb der Menüleiste – oder die gemerkte Position
        // (dort bleibt die obere rechte Ecke, auch wenn früher eine andere Größe gespeichert wurde).
        if panel.setFrameUsingName("OrganizerFocusMini") {
            let saved = panel.frame
            panel.setFrame(NSRect(x: saved.maxX - size.width, y: saved.maxY - size.height,
                                  width: size.width, height: size.height), display: false)
        } else {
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
        state.isPinned = false
        setExpanded(false, animated: false)
        NSApp.activate()
        if let window = mainWindow {
            if window.isMiniaturized { window.deminiaturize(nil) }
            window.makeKeyAndOrderFront(nil)
        }
        model.sidebarSelection = .focus
    }
}

/// Hosting-Ansicht, die meldet, wann die Maus über dem Tab ist – auch wenn Organizer nicht vorne ist.
private final class HoverHostingView: NSHostingView<AnyView> {
    var onHover: ((Bool) -> Void)?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas where area.userInfo?["hover"] != nil { removeTrackingArea(area) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: ["hover": true]))
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        onHover?(true)
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        onHover?(false)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Inhalt des Mini-Timers: klein nur die Restzeit, aufgeklappt mit Aufgabe, Song und Knöpfen.
private struct FocusMiniView: View {
    @Environment(AppModel.self) private var model
    let state: FocusMiniState
    let openApp: () -> Void
    let drag: (_ ended: Bool) -> Void
    let togglePinned: () -> Void

    var body: some View {
        let radius: CGFloat = state.isExpanded ? 14 : FocusMiniPanelController.compactSize.height / 2
        Group {
            if state.isExpanded { expanded } else { compact }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(.separator.opacity(0.6)))
        .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        // Klick heftet an bzw. löst; an einer freien Stelle ziehen verschiebt den Tab.
        .onTapGesture { togglePinned() }
        .gesture(DragGesture(minimumDistance: 2, coordinateSpace: .global)
            .onChanged { _ in drag(false) }
            .onEnded { _ in drag(true) })
        .help(state.isPinned
              ? L("Klicken zum Lösen · zum Verschieben ziehen")
              : L("Klicken zum Anheften · zum Verschieben ziehen"))
    }

    /// Klein: nur die Restzeit (in Pausen grün, angehalten ausgegraut).
    private var compact: some View {
        let focus = model.focus
        let phase = focus.session?.phase ?? focus.waiting ?? .focus
        return Group {
            if focus.session != nil {
                Text(FocusService.clock(focus.remaining))
                    .font(.system(size: 15, weight: .semibold, design: .rounded).monospacedDigit())
                    .contentTransition(.numericText(countsDown: true))
                    .foregroundStyle(focus.isPaused ? AnyShapeStyle(.secondary)
                                     : phase.isBreak ? AnyShapeStyle(.green) : AnyShapeStyle(.primary))
            } else {
                Label(FocusService.phaseTitle(phase), systemImage: "play.fill")
                    .labelStyle(.titleAndIcon)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .padding(.horizontal, 10)
        .accessibilityLabel(focus.session != nil ? L("Noch \(FocusService.clock(focus.remaining))") : FocusService.phaseTitle(phase))
    }

    private var expanded: some View {
        let focus = model.focus
        let phase = focus.session?.phase ?? focus.waiting ?? .focus
        return VStack(alignment: .leading, spacing: 6) {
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
                if state.isPinned {
                    Image(systemName: "pin.fill")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Angeheftet")
                }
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
