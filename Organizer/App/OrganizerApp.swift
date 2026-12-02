import SwiftUI

@main
struct OrganizerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = AppModel.shared

    var body: some Scene {
        Window("Organizer", id: "main") {
            RootView()
                .environment(model)
                // Erinnerungen neu planen, sobald sich Aufgaben oder Meilensteine ändern.
                .onChange(of: model.vault.version) {
                    model.notifications.scheduleUpdate()
                    model.publishWidgetSnapshot()
                    model.reminders.scheduleSync()
                }
                // Haken aus dem Widget übernehmen, sobald der Vault bereit ist.
                .onChange(of: model.vault.state) { if model.vault.state == .ready { model.processWidgetActions() } }
                .onChange(of: model.prayerLog.log) { model.publishWidgetSnapshot() }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                    model.reminders.scheduleSync()
                    model.notifications.scheduleUpdate()
                    model.location.refreshIfNeeded()
                    model.processWidgetActions()
                }
                .onChange(of: model.settings.settings.prayer) {
                    model.notifications.scheduleUpdate()
                    model.publishWidgetSnapshot()
                }
                .onChange(of: model.settings.settings.prayer.usesCurrentLocation) { model.location.refreshIfNeeded(force: true) }
                .onChange(of: model.settings.settings.prayer.isEnabled) { model.location.refreshIfNeeded(force: true) }
                .onChange(of: model.calendar.revision) { model.publishWidgetSnapshot() }
                .onOpenURL { model.handle($0) }

        }
        .defaultSize(width: 1180, height: 760)
        .commands {
            SidebarCommands()
            OrganizerCommands(model: model)
        }

        Settings {
            SettingsView()
                .environment(model)
        }

        MenuBarExtra(isInserted: Binding(
            get: { model.settings.settings.showsMenuBarIcon },
            set: { shown in model.settings.update { $0.showsMenuBarIcon = shown } }
        )) {
            MenuBarView()
                .environment(model)
        } label: {
            // Während einer Fokus-Sitzung steht die Restzeit neben dem Symbol.
            if model.focus.isRunning {
                HStack(spacing: 4) {
                    Image(systemName: model.focus.isPaused ? "pause.circle"
                          : model.focus.session?.phase.isBreak == true ? "cup.and.saucer" : "timer")
                    Text(FocusService.clock(model.focus.remaining))
                        .monospacedDigit()
                }
                .accessibilityLabel(L("Fokus, noch \(FocusService.clock(model.focus.remaining))"))
            } else {
                Image(L("MenuBarIcon"))
                    .accessibilityLabel("Organizer")
            }
        }
        .menuBarExtraStyle(.window)
    }
}
