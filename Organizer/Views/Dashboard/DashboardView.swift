import OrganizerCore
import SwiftUI

/// Startansicht: Termine heute und morgen, fällige Aufgaben, zuletzt bearbeitete Notizen,
/// nächste Meilensteine und eine Schnellerfassung.
struct DashboardView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.undoManager) private var undoManager

    private let columns = [GridItem(.adaptive(minimum: 340), spacing: 16, alignment: .top)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(greeting)
                        .font(.largeTitle.weight(.bold))
                    Text(Date.now, format: .dateTime.weekday(.wide).day().month(.wide).year())
                        .font(.title3)
                        .foregroundStyle(.secondary)
                    if model.settings.settings.prayer.isEnabled {
                        PrayerStrip()
                            .padding(.top, 6)
                    }
                }
                .padding(.bottom, 4)

                GroupBox {
                    QuickCaptureView(style: .inline, undoManager: undoManager)
                        .padding(4)
                }

                LazyVGrid(columns: columns, alignment: .leading, spacing: 16) {
                    EventsCard()
                    TasksCard()
                    RecentNotesCard()
                    if model.isVisible(.roadmap) {
                        MilestonesCard()
                    }
                }

                // Feedback ohne Umweg über das Hilfe-Menü.
                HStack(spacing: 10) {
                    Image(systemName: "bubble.left.and.text.bubble.right")
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                    Text("Idee, Fehler oder Lob? Sag Bescheid – das hilft, Organizer besser zu machen.")
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 8)
                    Button("Feedback senden …") { model.isShowingFeedback = true }
                }
                .font(.callout)
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.quaternary.opacity(0.4)))
            }
            .padding(24)
            .frame(maxWidth: 1200, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Dashboard")
        .toolbar {
            ToolbarItem {
                Button("Feedback senden …", systemImage: "bubble.left.and.text.bubble.right") { model.isShowingFeedback = true }
                    .help("Feedback senden")
            }
        }
    }

    private var greeting: String {
        switch Calendar.current.component(.hour, from: .now) {
        case 5..<11: L("Guten Morgen")
        case 11..<17: L("Guten Tag")
        case 17..<23: L("Guten Abend")
        default: L("Hallo")
        }
    }
}

/// Einheitliche Karte mit Titel, Symbol und optionalem „Alle anzeigen“.
/// Mit `isExpanded` lässt sich der Inhalt über den Titel ein- und ausklappen.
private struct DashboardCard<Content: View>: View {
    let title: String
    let systemImage: String
    var isExpanded: Binding<Bool>?
    var showAll: (() -> Void)?
    @ViewBuilder let content: Content

    private var showsContent: Bool { isExpanded?.wrappedValue ?? true }

    var body: some View {
        GroupBox {
            if showsContent {
                VStack(alignment: .leading, spacing: 8) {
                    content
                }
                .frame(maxWidth: .infinity, minHeight: 120, alignment: .topLeading)
                .padding(6)
            }
        } label: {
            HStack {
                if let isExpanded {
                    Button {
                        withAnimation(.smooth) { isExpanded.wrappedValue.toggle() }
                    } label: {
                        HStack(spacing: 6) {
                            // „forward“ zeigt bei Arabisch automatisch nach links.
                            Image(systemName: isExpanded.wrappedValue ? "chevron.down" : "chevron.forward")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .frame(width: 12)
                                .contentTransition(.symbolEffect(.replace))
                            Label(title, systemImage: systemImage)
                                .font(.headline)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(isExpanded.wrappedValue ? L("Einklappen") : L("Ausklappen"))
                    .accessibilityLabel(title)
                    .accessibilityValue(isExpanded.wrappedValue ? L("Ausgeklappt") : L("Eingeklappt"))
                    .accessibilityHint(isExpanded.wrappedValue ? L("Einklappen") : L("Ausklappen"))
                } else {
                    Label(title, systemImage: systemImage)
                        .font(.headline)
                }
                Spacer()
                if let showAll {
                    Button("Alle anzeigen", action: showAll)
                        .buttonStyle(.link)
                        .font(.callout)
                }
            }
        }
    }
}

private struct EmptyCardText: View {
    let text: String
    var body: some View {
        Text(text)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 8)
    }
}

// MARK: - Karten

/// Ein Gebet in der Zeile: Name und Uhrzeit; anklicken hakt es ab (sobald seine Zeit begonnen hat).
private struct PrayerChip: View {
    @Environment(AppModel.self) private var model
    let prayer: Prayer
    let time: Date?
    let isNext: Bool
    let isCurrent: Bool
    let now: Date
    /// Tag, zu dem der Haken zählt (Gebetstag von Fajr bis Fajr – nach Mitternacht noch der Vortag).
    let dayDate: Date

    var body: some View {
        let tracks = model.settings.settings.prayer.tracksPrayers && prayer.isPrayer
        let isDone = tracks && model.prayerLog.isDone(prayer, on: dayDate)
        let hasStarted = time.map { $0 <= now } ?? false
        let label = HStack(spacing: 4) {
            if tracks {
                Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isDone ? AnyShapeStyle(.green) : AnyShapeStyle(.tertiary))
                    .contentTransition(.symbolEffect(.replace))
            }
            Text(prayer.localizedTitle)
                .foregroundStyle(isNext ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
            Text(time.map { $0.formatted(date: .omitted, time: .shortened) } ?? "–")
                .monospacedDigit()
                .foregroundStyle(isNext ? AnyShapeStyle(.tint) : prayer.isPrayer ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
        }
        .fontWeight(isNext || isCurrent ? .semibold : .regular)
        .padding(.horizontal, isNext ? 6 : 0)
        .padding(.vertical, isNext ? 2 : 0)
        .background {
            if isNext { Capsule().fill(.tint.opacity(0.15)) }
        }

        if tracks {
            Button {
                withAnimation(.snappy) { model.prayerLog.toggle(prayer, on: dayDate) }
            } label: {
                label.contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!hasStarted && !isDone)
            .help(isDone ? L("\(prayer.localizedTitle) als nicht verrichtet markieren")
                  : hasStarted ? L("\(prayer.localizedTitle) abhaken") : L("Die Zeit für \(prayer.localizedTitle) hat noch nicht begonnen"))
            .accessibilityLabel(L("\(prayer.localizedTitle), \(time?.formatted(date: .omitted, time: .shortened) ?? "")"))
            .accessibilityValue(isDone ? L("verrichtet") : L("offen"))
        } else {
            label.accessibilityElement(children: .combine)
        }
    }
}

/// Gebetszeiten von heute klein in einer Zeile unter dem Datum; das nächste Gebet hervorgehoben, mit Countdown.
private struct PrayerStrip: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        // Gebetstag von Fajr bis Fajr: zwischen Mitternacht und Fajr bleibt der Vortag stehen (Isha lässt sich noch abhaken).
        if model.currentPrayerDay() != nil {
            TimelineView(.everyMinute) { context in
                if let day = model.currentPrayerDay(at: context.date) {
                    let next = model.nextPrayer(after: context.date)
                    let nextToday = next.flatMap { day.time($0.prayer) == $0.time ? $0.prayer : nil }
                    let current = day.current(at: context.date)
                    ViewThatFits(in: .horizontal) {
                        strip(day, next: next, nextToday: nextToday, current: current, now: context.date, showsCountdown: true)
                        strip(day, next: next, nextToday: nextToday, current: current, now: context.date, showsCountdown: false)
                        ScrollView(.horizontal, showsIndicators: false) {
                            strip(day, next: next, nextToday: nextToday, current: current, now: context.date, showsCountdown: false)
                        }
                    }
                }
            }
        } else {
            HStack(spacing: 6) {
                Image(systemName: "moon.stars")
                SettingsLink { Text("Ort für die Gebetszeiten wählen …") }
                    .buttonStyle(.link)
            }
            .font(.callout)
            .foregroundStyle(.secondary)
        }
    }

    private func strip(_ day: PrayerDay, next: (prayer: Prayer, time: Date)?, nextToday: Prayer?, current: Prayer?,
                       now: Date, showsCountdown: Bool) -> some View {
        HStack(spacing: 14) {
            Image(systemName: "moon.stars")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            ForEach(Prayer.allCases) { prayer in
                PrayerChip(prayer: prayer, time: day.time(prayer), isNext: prayer == nextToday,
                           isCurrent: prayer == current, now: now, dayDate: day.date)
            }
            if model.settings.settings.prayer.tracksPrayers {
                let done = model.prayerLog.log.count(on: day.date)
                Text(L("\(done)/5"))
                    .monospacedDigit()
                    .foregroundStyle(done == 5 ? AnyShapeStyle(.green) : AnyShapeStyle(.secondary))
                    .help(L("Heute verrichtete Gebete"))
            }
            if showsCountdown, let next {
                Text(L("· \(next.prayer.localizedTitle) in \(WeeklyReview.durationText(max(Int((next.time.timeIntervalSince(now) / 60).rounded(.up)), 0)))"))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
        .font(.callout)
        .fixedSize()
    }
}

private struct EventsCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        DashboardCard(title: "Heute und morgen", systemImage: "calendar", showAll: { model.sidebarSelection = .calendar }) {
            if model.calendar.access != .fullAccess {
                EmptyCardText(text: L("Kein Zugriff auf den Kalender."))
                Button("Zugriff erlauben …") { Task { await model.calendar.requestAccess() } }
            } else {
                let calendar = Calendar.current
                let today = calendar.startOfDay(for: .now)
                let interval = DateInterval(start: today, end: calendar.date(byAdding: .day, value: 2, to: today)!)
                let events = model.calendar.events(in: interval, hiddenCalendarIDs: model.settings.settings.hiddenCalendarIDs)
                ForEach([today, calendar.date(byAdding: .day, value: 1, to: today)!], id: \.self) { day in
                    let dayEvents = CalendarMath.events(events, on: day, calendar: calendar)
                    Text(calendar.isDateInToday(day) ? L("Heute") : L("Morgen"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                    if dayEvents.isEmpty {
                        Text("Keine Termine").foregroundStyle(.tertiary)
                    }
                    ForEach(dayEvents) { event in
                        DashboardEventRow(event: event)
                    }
                }
            }
        }
    }
}

private struct DashboardEventRow: View {
    @Environment(AppModel.self) private var model
    let event: CalendarEventInfo
    @State private var showsDetails = false

    var body: some View {
        Button { showsDetails = true } label: {
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(model.calendar.color(for: event.calendarID))
                    .frame(width: 3, height: 18)
                Text(event.isAllDay ? L("ganztägig") : event.start.formatted(date: .omitted, time: .shortened))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: 70, alignment: .leading)
                Text(event.title).lineLimit(1)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .popover(isPresented: $showsDetails, arrowEdge: .trailing) {
            EventDetailView(event: event) {
                showsDetails = false
                model.createNote(for: event)
            }
        }
    }
}

private struct TasksCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let sections = model.tasks.sections(filter: .today, area: nil)
        let tasks = sections.flatMap(\.tasks)
        DashboardCard(title: "Fällige Aufgaben", systemImage: "checklist", showAll: {
            model.settings.update { $0.taskFilter = .today }
            model.sidebarSelection = .tasks
        }) {
            if tasks.isEmpty {
                EmptyCardText(text: L("Heute ist nichts fällig. 🎉"))
            }
            ForEach(tasks.prefix(8)) { task in
                TaskRow(task: task)
            }
            if tasks.count > 8 {
                Text("und \(tasks.count - 8) weitere")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct RecentNotesCard: View {
    @Environment(AppModel.self) private var model
    /// Eingeklappt, bis man sie aufklappt; der Zustand bleibt erhalten.
    @AppStorage("dashboard.recentNotesExpanded") private var isExpanded = false

    var body: some View {
        DashboardCard(title: "Zuletzt bearbeitet", systemImage: "clock", isExpanded: $isExpanded,
                      showAll: { model.sidebarSelection = .notes }) {
            let notes = model.vault.notes.filter { !RoadmapParser.isRoadmapNote($0) }.prefix(6)
            if notes.isEmpty {
                EmptyCardText(text: model.vault.state == .ready ? L("Noch keine Notizen.") : L("Kein Vault geöffnet."))
            }
            ForEach(notes) { note in
                Button {
                    model.openNote(atPath: note.relativePath)
                } label: {
                    HStack {
                        Image(systemName: "doc.text").foregroundStyle(.secondary)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(note.title).lineLimit(1)
                            Text(note.folderPath.isEmpty ? "Vault" : note.folderPath.replacingOccurrences(of: "/", with: " › "))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        Text(note.modified, format: .relative(presentation: .named))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

private struct MilestonesCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        DashboardCard(title: "Nächste Meilensteine", systemImage: "map", showAll: { model.sidebarSelection = .roadmap }) {
            let upcoming = model.roadmap.projects
                .flatMap { project in project.upcomingMilestones().map { (project, $0) } }
                .sorted { ($0.1.end ?? .distantFuture) < ($1.1.end ?? .distantFuture) }
                .prefix(5)
            if upcoming.isEmpty {
                EmptyCardText(text: L("Keine offenen Meilensteine."))
            }
            ForEach(Array(upcoming), id: \.1.id) { project, milestone in
                HStack(spacing: 8) {
                    Circle().fill(RoadmapService.color(named: project.color)).frame(width: 8, height: 8)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(milestone.title).lineLimit(1)
                        Text(project.title).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        if let end = milestone.end {
                            Text(TaskRow.relativeDay(end))
                                .font(.callout)
                                .foregroundStyle(milestone.isOverdue ? .red : .secondary)
                        }
                        ProgressView(value: milestone.progress)
                            .frame(width: 70)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture { model.sidebarSelection = .roadmap }
            }
        }
    }
}

#Preview("Hell") {
    NavigationStack { DashboardView() }
        .environment(PreviewData.model())
        .frame(width: 1000, height: 760)
}

#Preview("Dunkel") {
    NavigationStack { DashboardView() }
        .environment(PreviewData.model())
        .frame(width: 1000, height: 760)
        .preferredColorScheme(.dark)
}
