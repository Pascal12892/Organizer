import OrganizerCore
import SwiftUI

/// Wochenrückblick: Zahlen, Erledigtes, Liegengebliebenes, nächste Woche und eigene Gedanken.
/// „Rückblick speichern“ legt eine Notiz in `_Organizer/Rückblicke/` an – eine pro Woche, nie überschrieben.
struct WeeklyReviewView: View {
    @Environment(AppModel.self) private var model
    /// 0 = diese Woche, -1 = letzte Woche …
    @State private var offset = 0

    private let calendar = Calendar.current

    private var week: DateInterval {
        let current = calendar.dateInterval(of: .weekOfYear, for: .now)
            ?? DateInterval(start: calendar.startOfDay(for: .now), duration: 7 * 86_400)
        let start = calendar.date(byAdding: .weekOfYear, value: offset, to: current.start) ?? current.start
        return calendar.dateInterval(of: .weekOfYear, for: start) ?? current
    }

    var body: some View {
        let week = week
        // Neu berechnen, sobald sich der Vault ändert (auch die Fokus-Dateien liegen dort).
        let _ = model.vault.version
        let review = WeeklyReview.make(tasks: model.tasks.tasks, projects: model.isVisible(.roadmap) ? model.roadmap.projects : [],
                                       focus: model.focus.entries(in: week), week: week)
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header(week)
                stats(review, week: week)
                if review.focusMinutes > 0 {
                    FocusChart(review: review, week: week)
                }
                ReflectionBox(review: review)
                doneSection(review)
                taskSection(L("Liegen geblieben"), systemImage: "exclamationmark.circle", tasks: review.leftOpen,
                            empty: L("Nichts liegen geblieben."))
                if !review.stalledProjects.isEmpty {
                    stalledSection(review.stalledProjects)
                }
                taskSection(L("Nächste Woche"), systemImage: "arrow.forward.circle", tasks: review.nextWeek,
                            empty: L("Für nächste Woche ist noch nichts fällig."))
            }
            .padding(24)
            .frame(maxWidth: 900, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Wochenrückblick")
    }

    private func header(_ week: DateInterval) -> some View {
        let lastDay = calendar.date(byAdding: .day, value: -1, to: week.end) ?? week.end
        return HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L("Woche \(calendar.component(.weekOfYear, from: week.start))"))
                    .font(.largeTitle.weight(.bold))
                Text("\(week.start.formatted(.dateTime.day().month(.wide))) – \(lastDay.formatted(.dateTime.day().month(.wide).year()))")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            ControlGroup {
                Button("Vorherige Woche", systemImage: "chevron.backward") { offset -= 1 }
                Button("Diese Woche") { offset = 0 }
                    .disabled(offset == 0)
                Button("Nächste Woche", systemImage: "chevron.forward") { offset += 1 }
                    .disabled(offset >= 0)
            }
            .fixedSize()
        }
    }

    private func stats(_ review: WeeklyReview, week: DateInterval) -> some View {
        let events = model.calendar.access == .fullAccess
            ? model.calendar.events(in: week, hiddenCalendarIDs: model.settings.settings.hiddenCalendarIDs).filter { !$0.isAllDay }
            : []
        let eventMinutes = events.reduce(0) { $0 + Int($1.end.timeIntervalSince($1.start) / 60) }
        return HStack(spacing: 12) {
            StatTile(title: L("Erledigt"), value: "\(review.done.count)", systemImage: "checkmark.circle", tint: .green)
            StatTile(title: L("Liegen geblieben"), value: "\(review.leftOpen.count)", systemImage: "exclamationmark.circle",
                     tint: review.leftOpen.isEmpty ? .secondary : .red)
            StatTile(title: L("Fokuszeit"), value: WeeklyReview.durationText(review.focusMinutes), systemImage: "timer", tint: .accentColor)
            StatTile(title: L("Termine"), value: model.calendar.access == .fullAccess ? WeeklyReview.durationText(eventMinutes) : "–",
                     systemImage: "calendar", tint: .secondary)
        }
    }

    @ViewBuilder
    private func doneSection(_ review: WeeklyReview) -> some View {
        GroupBox {
            if review.done.isEmpty {
                Text("In dieser Woche wurde noch nichts abgehakt.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(6)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(review.doneByArea, id: \.area) { entry in
                        DisclosureGroup {
                            ForEach(review.done.filter { ($0.area ?? "") == entry.area }) { task in
                                TaskRow(task: task, showsArea: false)
                            }
                        } label: {
                            HStack {
                                Text(entry.area.isEmpty ? L("Ohne Bereich") : entry.area)
                                Spacer()
                                Text("\(entry.count)")
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .padding(6)
            }
        } label: {
            Label("Erledigt", systemImage: "checkmark.circle").font(.headline)
        }
    }

    private func taskSection(_ title: String, systemImage: String, tasks: [TaskItem], empty: String) -> some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 2) {
                if tasks.isEmpty {
                    Text(empty).foregroundStyle(.secondary)
                }
                ForEach(tasks.prefix(30)) { task in
                    TaskRow(task: task)
                }
                if tasks.count > 30 {
                    Text(L("und \(tasks.count - 30) weitere"))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(6)
        } label: {
            Label(title, systemImage: systemImage).font(.headline)
        }
    }

    private func stalledSection(_ projects: [RoadmapProject]) -> some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 6) {
                Text("Diese Projekte laufen, haben aber keine offene Aufgabe mehr. Was ist der nächste Schritt?")
                    .foregroundStyle(.secondary)
                ForEach(projects) { project in
                    Button {
                        model.sidebarSelection = .roadmap
                    } label: {
                        Label(project.title, systemImage: "map")
                    }
                    .buttonStyle(.link)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(6)
        } label: {
            Label("Projekte ohne nächsten Schritt", systemImage: "pause.circle").font(.headline)
        }
    }
}

private struct StatTile: View {
    let title: String
    let value: String
    let systemImage: String
    let tint: Color

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 4) {
                Label(title, systemImage: systemImage)
                    .font(.callout)
                    .foregroundStyle(tint)
                Text(value)
                    .font(.title.weight(.semibold))
                    .monospacedDigit()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(4)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Fokusminuten pro Tag als einfache Balken.
private struct FocusChart: View {
    let review: WeeklyReview
    let week: DateInterval

    var body: some View {
        let calendar = Calendar.current
        let maximum = max(review.focusByDay.max() ?? 0, 1)
        GroupBox {
            HStack(alignment: .bottom, spacing: 12) {
                ForEach(Array(review.focusByDay.enumerated()), id: \.offset) { index, minutes in
                    let day = calendar.date(byAdding: .day, value: index, to: week.start) ?? week.start
                    VStack(spacing: 4) {
                        Text(minutes > 0 ? WeeklyReview.durationText(minutes) : "")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .fixedSize()
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(minutes > 0 ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary))
                            .frame(height: max(CGFloat(minutes) / CGFloat(maximum) * 80, 3))
                        Text(day, format: .dateTime.weekday(.abbreviated))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(day.formatted(.dateTime.weekday(.wide))): \(WeeklyReview.durationText(minutes))")
                }
            }
            .frame(height: 120, alignment: .bottom)
            .padding(6)
        } label: {
            Label("Fokuszeit pro Tag", systemImage: "timer").font(.headline)
        }
    }
}

/// Eigene Gedanken zur Woche und Speichern als Notiz.
private struct ReflectionBox: View {
    @Environment(AppModel.self) private var model
    let review: WeeklyReview

    private var path: String { WeeklyReview.path(for: review.week) }
    private var weekName: String { (path as NSString).lastPathComponent.replacingOccurrences(of: ".md", with: "") }
    private var savedNote: Note? { model.vault.notes.first { $0.relativePath == path } }

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 8) {
                if let note = savedNote {
                    HStack {
                        Label("Für diese Woche gibt es schon einen Rückblick.", systemImage: "checkmark.seal")
                        Spacer()
                        Button("Rückblick öffnen") { model.openNote(atPath: note.relativePath) }
                    }
                } else {
                    Text("Was lief gut? Was hat gebremst? Was nimmst du dir für nächste Woche vor?")
                        .foregroundStyle(.secondary)
                    TextEditor(text: draft)
                        .font(.body)
                        .frame(minHeight: 90)
                        .scrollContentBackground(.hidden)
                        .padding(6)
                        .background(RoundedRectangle(cornerRadius: 6).fill(.background))
                        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.separator))
                    HStack {
                        Text(L("Wird gespeichert als \(path)"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Rückblick speichern", action: save)
                            .buttonStyle(.borderedProminent)
                            .disabled(model.vault.state != .ready)
                    }
                }
            }
            .padding(6)
        } label: {
            Label("Gedanken zur Woche", systemImage: "text.bubble").font(.headline)
        }
    }

    private var draft: Binding<String> {
        Binding {
            model.reviewDrafts[weekName] ?? ""
        } set: {
            model.reviewDrafts[weekName] = $0
        }
    }

    private func save() {
        guard let writer = model.writer else { return }
        do {
            try writer.createFile(path, content: review.markdown(reflection: model.reviewDrafts[weekName] ?? ""))
            model.reviewDrafts[weekName] = nil
            Task { await model.vault.refresh(paths: [path]) }
        } catch {
            model.writeError = L("Rückblick konnte nicht gespeichert werden: \(localizedMessage(error))")
        }
    }
}
