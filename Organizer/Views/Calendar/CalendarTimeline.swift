import OrganizerCore
import SwiftUI

/// Zeitleiste für Tag und Woche: Stundenraster, Termine als Blöcke, rote Linie für „jetzt“.
struct CalendarTimeline: View {
    @Environment(AppModel.self) private var model
    @Environment(\.undoManager) private var undoManager
    let days: [Date]
    let events: [CalendarEventInfo]
    var tasks: [TaskItem] = []

    static let hourHeight: CGFloat = 48
    static let gutterWidth: CGFloat = 52
    private let calendar = Calendar.current

    var body: some View {
        VStack(spacing: 0) {
            header
            allDayRow
            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    HStack(alignment: .top, spacing: 0) {
                        hourLabels
                        ForEach(days, id: \.self) { day in
                            DayColumn(
                                day: day,
                                events: timedEvents(on: day),
                                isSelected: days.count > 1 && calendar.isDate(day, inSameDayAs: model.calendarState.selectedDay)
                            )
                        }
                    }
                    .frame(height: Self.hourHeight * 24)
                    .padding(.vertical, 8)
                }
                .onAppear {
                    let hour = max(calendar.component(.hour, from: .now) - 2, 7)
                    proxy.scrollTo(min(hour, 16), anchor: .top)
                }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: Self.gutterWidth, height: 1)
            ForEach(days, id: \.self) { day in
                let isToday = calendar.isDateInToday(day)
                let isSelected = days.count > 1 && calendar.isDate(day, inSameDayAs: model.calendarState.selectedDay)
                HStack(spacing: 6) {
                    Text(day, format: .dateTime.weekday(.abbreviated))
                        .foregroundStyle(.secondary)
                    Text(day, format: .dateTime.day())
                        .fontWeight(isToday ? .semibold : .regular)
                        .monospacedDigit()
                        .foregroundStyle(isToday ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                        .frame(minWidth: 24, minHeight: 24)
                        .background {
                            if isToday { Circle().fill(.red) }
                        }
                }
                .font(.title3)
                .padding(.vertical, 2)
                .frame(maxWidth: .infinity)
                .background {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 6, style: .continuous).fill(.tint.opacity(0.12))
                    }
                }
                .padding(.horizontal, 2)
                .contentShape(Rectangle())
                .onTapGesture(count: 2) { showDay(day) }
                .onTapGesture { model.calendarState.select(day) }
                .dropDestination(for: String.self) { items, _ in
                    model.dropTasks(items, on: day, undoManager: undoManager)
                }
                .help("Doppelklick zeigt den Tag. Aufgabe hierher ziehen setzt die Fälligkeit, in die Zeitleiste ziehen legt einen Zeitblock an.")
                .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            }
        }
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private var allDayRow: some View {
        let allDay = days.map { day in CalendarMath.events(events, on: day, calendar: calendar).filter(\.isAllDay) }
        let dueTasks = days.map { day in tasks.filter { $0.relevantDate.map { calendar.isDate($0, inSameDayAs: day) } ?? false } }
        if allDay.contains(where: { !$0.isEmpty }) || dueTasks.contains(where: { !$0.isEmpty }) {
            Divider()
            HStack(alignment: .top, spacing: 0) {
                Text("ganztägig")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(width: Self.gutterWidth - 6, alignment: .trailing)
                    .padding(.trailing, 6)
                ForEach(Array(days.enumerated()), id: \.offset) { index, _ in
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(allDay[index]) { event in
                            EventChip(event: event, style: .compact)
                        }
                        ForEach(dueTasks[index]) { task in
                            TaskChip(task: task)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .padding(.horizontal, 2)
                    .contentShape(Rectangle())
                    .dropDestination(for: String.self) { items, _ in
                        model.dropTasks(items, on: days[index], undoManager: undoManager)
                    }
                }
            }
            .padding(.vertical, 4)
        }
    }

    private var hourLabels: some View {
        VStack(spacing: 0) {
            ForEach(0..<24, id: \.self) { hour in
                Text(hour == 0 ? "" : String(format: "%02d:00", hour))
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: Self.gutterWidth - 8, height: Self.hourHeight, alignment: .topTrailing)
                    .padding(.trailing, 8)
                    .offset(y: -7)
                    .id(hour)
            }
        }
    }

    private func showDay(_ day: Date) {
        model.calendarState.select(day)
        model.calendarState.date = day
        model.settings.update { $0.calendarScope = .day }
    }

    private func timedEvents(on day: Date) -> [CalendarEventInfo] {
        CalendarMath.events(events, on: day, calendar: calendar).filter { !$0.isAllDay }
    }
}

/// Eine Tagesspalte mit Stundenlinien und positionierten Terminen.
private struct DayColumn: View {
    @Environment(AppModel.self) private var model
    @Environment(\.undoManager) private var undoManager
    let day: Date
    let events: [CalendarEventInfo]
    var isSelected = false
    @State private var isDropTarget = false

    private let calendar = Calendar.current
    private var hourHeight: CGFloat { CalendarTimeline.hourHeight }

    var body: some View {
        GeometryReader { geometry in
            let placements = TimelineLayout.placements(for: events)
            ZStack(alignment: .topLeading) {
                // Stundenlinien
                ForEach(0..<24, id: \.self) { hour in
                    Rectangle()
                        .fill(Color(nsColor: .separatorColor))
                        .frame(height: 0.5)
                        .offset(y: CGFloat(hour) * hourHeight)
                }

                ForEach(events) { event in
                    let placement = placements[event.id] ?? TimelinePlacement(column: 0, columnCount: 1)
                    let frame = frame(for: event, placement: placement, width: geometry.size.width)
                    MovableEventBlock(event: event, frame: frame, columnWidth: geometry.size.width)
                }

                // Gebetszeiten als feine Linien hinter den Terminen.
                ForEach(prayerMarkers, id: \.prayer) { marker in
                    PrayerMarker(prayer: marker.prayer, time: marker.time)
                        .offset(y: yPosition(for: marker.time) - 8)
                }

                if calendar.isDateInToday(day) {
                    TimelineView(.everyMinute) { context in
                        NowIndicator()
                            .offset(y: yPosition(for: context.date) - 4)
                    }
                }
            }
            .frame(width: geometry.size.width, height: hourHeight * 24, alignment: .topLeading)
            .background(isSelected ? AnyShapeStyle(.tint.opacity(0.05)) : AnyShapeStyle(.clear))
            .contentShape(Rectangle())
            .onTapGesture(count: 2, coordinateSpace: .local) { location in
                let hour = min(max(Int(location.y / hourHeight), 0), 23)
                model.calendarState.newEventStart = calendar.date(byAdding: .hour, value: hour, to: calendar.startOfDay(for: day))
            }
            .onTapGesture { model.calendarState.select(day) }
            // In die Zeitleiste gezogen: Zeitblock zur Uhrzeit. In die Kopfzeile gezogen: nur Fälligkeit (siehe oben).
            .dropDestination(for: String.self) { items, location in
                let start = CalendarMath.timeBlockStart(on: day, hours: location.y / hourHeight,
                                                        duration: model.timeBlockDuration, calendar: calendar)
                return model.dropTasksAsTimeBlocks(items, at: start, undoManager: undoManager)
            } isTargeted: { targeted in
                isDropTarget = targeted
            }
            .overlay {
                if isDropTarget {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .strokeBorder(.tint, lineWidth: 2)
                        .accessibilityHidden(true)
                }
            }
            .overlay(alignment: .leading) {
                Rectangle().fill(Color(nsColor: .separatorColor)).frame(width: 0.5)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: hourHeight * 24)
    }

    private var prayerMarkers: [(prayer: Prayer, time: Date)] {
        guard model.settings.settings.prayer.showsInDayPlan, let prayers = model.prayerDay(for: day) else { return [] }
        return Prayer.allCases.filter(\.isPrayer).compactMap { prayer in prayers.time(prayer).map { (prayer, $0) } }
    }

    private func yPosition(for date: Date) -> CGFloat {
        let start = calendar.startOfDay(for: day)
        let seconds = min(max(date.timeIntervalSince(start), 0), 24 * 3600)
        return CGFloat(seconds / 3600) * hourHeight
    }

    private func frame(for event: CalendarEventInfo, placement: TimelinePlacement, width: CGFloat) -> CGRect {
        let top = yPosition(for: event.start)
        let bottom = max(yPosition(for: event.end), top + hourHeight / 4)
        let columnWidth = (width - 4) / CGFloat(placement.columnCount)
        return CGRect(x: 2 + CGFloat(placement.column) * columnWidth, y: top + 1, width: columnWidth - 2, height: bottom - top - 2)
    }
}

/// Termin in der Zeitleiste: Ziehen verschiebt ihn (auch auf einen anderen Tag der Woche),
/// Ziehen am unteren Rand ändert die Länge. Raster: 15 Minuten. Klick öffnet weiterhin die Details.
private struct MovableEventBlock: View {
    @Environment(AppModel.self) private var model
    @Environment(\.undoManager) private var undoManager
    let event: CalendarEventInfo
    let frame: CGRect
    let columnWidth: CGFloat

    @State private var moveOffset: CGSize = .zero
    @State private var resizeOffset: CGFloat = 0
    /// Änderung, die bei einer Serie noch auf „nur dieser / alle zukünftigen“ wartet.
    @State private var pending: (start: TimeInterval, end: TimeInterval)?

    private var hourHeight: CGFloat { CalendarTimeline.hourHeight }
    private var canModify: Bool { model.calendar.canModify(event) }

    var body: some View {
        let height = max(frame.height + resizeOffset, hourHeight / 4 - 2)
        EventChip(event: event, style: .block)
            .frame(width: frame.width, height: height)
            // Verschieben gehört zum Termin selbst, der Griff unten liegt darüber und hat seine eigene Geste.
            .highPriorityGesture(canModify ? moveGesture : nil)
            .overlay(alignment: .bottom) {
                if canModify { resizeHandle }
            }
            .overlay(alignment: .topTrailing) {
                if moveOffset != .zero || resizeOffset != 0 { timeHint }
            }
            .opacity(moveOffset != .zero ? 0.85 : 1)
            .shadow(color: .black.opacity(moveOffset != .zero ? 0.25 : 0), radius: 6, y: 2)
            .offset(x: frame.minX + moveOffset.width, y: frame.minY + moveOffset.height)
            .zIndex(moveOffset != .zero || resizeOffset != 0 ? 10 : 0)
            .confirmationDialog("Möchtest du nur diesen Termin oder alle zukünftigen Termine der Serie ändern?",
                                isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } })) {
                Button("Nur diesen Termin") { commit(futureEvents: false) }
                Button("Alle zukünftigen") { commit(futureEvents: true) }
                Button("Abbrechen", role: .cancel) { pending = nil }
            }
    }

    /// Griff am unteren Rand zum Verlängern oder Kürzen.
    private var resizeHandle: some View {
        Color.clear
            .frame(height: 8)
            .contentShape(Rectangle())
            .onHover { inside in
                if inside { NSCursor.resizeUpDown.push() } else { NSCursor.pop() }
            }
            .highPriorityGesture(
                DragGesture(minimumDistance: 2)
                    .onChanged { value in resizeOffset = snapped(value.translation.height) }
                    .onEnded { value in
                        let minutes = snappedMinutes(value.translation.height)
                        resizeOffset = 0
                        guard minutes != 0 else { return }
                        request(start: 0, end: TimeInterval(minutes * 60))
                    }
            )
            .help("Ziehen, um die Länge zu ändern")
    }

    private var moveGesture: some Gesture {
        DragGesture(minimumDistance: 6)
            .onChanged { value in
                moveOffset = CGSize(width: CGFloat(dayDelta(value.translation.width)) * columnWidth,
                                    height: snapped(value.translation.height))
            }
            .onEnded { value in
                let minutes = snappedMinutes(value.translation.height)
                let days = dayDelta(value.translation.width)
                moveOffset = .zero
                let delta = TimeInterval(minutes * 60) + shift(days: days)
                guard delta != 0 else { return }
                request(start: delta, end: delta)
            }
    }

    /// Neue Uhrzeit während des Ziehens.
    private var timeHint: some View {
        let minutes = snappedMinutes(moveOffset.height)
        let start = event.start.addingTimeInterval(TimeInterval(minutes * 60))
        let end = event.end.addingTimeInterval(TimeInterval(minutes * 60) + TimeInterval(snappedMinutes(resizeOffset) * 60))
        return Text("\(start.formatted(date: .omitted, time: .shortened))–\(end.formatted(date: .omitted, time: .shortened))")
            .font(.caption2.monospacedDigit().weight(.semibold))
            .padding(.horizontal, 4)
            .padding(.vertical, 1)
            .background(.regularMaterial, in: Capsule())
            .padding(3)
    }

    private func snappedMinutes(_ dy: CGFloat) -> Int {
        Int((dy / hourHeight * 60 / 15).rounded()) * 15
    }

    private func snapped(_ dy: CGFloat) -> CGFloat {
        CGFloat(snappedMinutes(dy)) / 60 * hourHeight
    }

    /// Ganze Tage nach links oder rechts (nur in der Wochenansicht sinnvoll; dort sind die Spalten gleich breit).
    private func dayDelta(_ dx: CGFloat) -> Int {
        columnWidth > 0 ? Int((dx / columnWidth).rounded()) : 0
    }

    /// Verschiebung um ganze Kalendertage (berücksichtigt Sommerzeit).
    private func shift(days: Int) -> TimeInterval {
        guard days != 0, let moved = Calendar.current.date(byAdding: .day, value: days, to: event.start) else { return 0 }
        return moved.timeIntervalSince(event.start)
    }

    private func request(start: TimeInterval, end: TimeInterval) {
        if event.isRecurring {
            pending = (start, end)
        } else {
            model.moveEvent(event, startBy: start, endBy: end, undoManager: undoManager)
        }
    }

    private func commit(futureEvents: Bool) {
        guard let pending else { return }
        self.pending = nil
        model.moveEvent(event, startBy: pending.start, endBy: pending.end, futureEvents: futureEvents, undoManager: undoManager)
    }
}

/// Gestrichelte Linie mit Namen und Uhrzeit eines Gebets.
private struct PrayerMarker: View {
    let prayer: Prayer
    let time: Date

    var body: some View {
        HStack(spacing: 4) {
            Line()
                .stroke(.teal.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                .frame(height: 1)
            Label("\(prayer.localizedTitle) \(time.formatted(date: .omitted, time: .shortened))", systemImage: prayer.systemImage)
                .font(.caption2)
                .foregroundStyle(.teal)
                .labelStyle(.titleAndIcon)
                .fixedSize()
        }
        .frame(height: 16)
        .padding(.trailing, 4)
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(prayer.localizedTitle) \(time.formatted(date: .omitted, time: .shortened))")
    }

    nonisolated private struct Line: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.move(to: CGPoint(x: rect.minX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            return path
        }
    }
}

/// Rote Linie mit Punkt für die aktuelle Uhrzeit – wie in Apple Kalender.
private struct NowIndicator: View {
    var body: some View {
        HStack(spacing: 0) {
            Circle().fill(.red).frame(width: 8, height: 8)
            Rectangle().fill(.red).frame(height: 1.5)
        }
        .offset(x: -4)
        .accessibilityHidden(true)
    }
}

#Preview("Hell – Woche") {
    CalendarTimeline(
        days: CalendarMath.weekDays(containing: .now, calendar: .current),
        events: PreviewData.calendar.events(in: CalendarMath.interval(for: .week, containing: .now, calendar: .current), hiddenCalendarIDs: [])
    )
    .environment(PreviewData.model())
    .frame(width: 900, height: 600)
}

#Preview("Dunkel – Tag") {
    CalendarTimeline(
        days: [Calendar.current.startOfDay(for: .now)],
        events: PreviewData.calendar.events(in: CalendarMath.interval(for: .day, containing: .now, calendar: .current), hiddenCalendarIDs: [])
    )
    .environment(PreviewData.model())
    .frame(width: 600, height: 600)
    .preferredColorScheme(.dark)
}
