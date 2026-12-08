import OpenBoardCore
import SwiftUI

/// Home's calendar of finished work: one to four months of days side by side, as many as the window has
/// room for, brighter the more was done, with a day's tasks on a click, earlier months a step away, and
/// how many days in a row something got finished.
struct ActivityCard: View {
    let model: AppModel
    /// How many months the row is stepped back from now. Counted from today, not kept as a date, so
    /// the current month moves on by itself.
    @ViewState private var stepsBack = 0
    @ViewState private var today = Date.now
    @ViewState private var openDay: Date?
    /// Months that fit side by side.
    @ViewState private var shown = 1
    @AppStorage(SettingKey.activityPalette) private var palette: ActivityPalette = .blueYellow
    @AppStorage(SettingKey.activityLowColor) private var low = ActivityPalette.defaultLow
    @AppStorage(SettingKey.activityHighColor) private var high = ActivityPalette.defaultHigh

    private static let cell: CGFloat = 28
    private static let gap: CGFloat = 3
    private static let monthSpacing: CGFloat = 20
    private static let monthWidth = cell * 7 + gap * 6
    private var calendar: Calendar { .current }

    var body: some View {
        let days = Activity.days(model.finished)
        let streaks = Activity.streaks(Set(days.keys))
        let colors = ActivityPalette.colors(palette, low: low, high: high)
        let month = calendar.date(byAdding: .month, value: -stepsBack, to: today) ?? today
        // The latest on the right.
        let months = (0..<shown).reversed().compactMap { calendar.date(byAdding: .month, value: -$0, to: month) }
        Card(title: "Completed", symbol: "square.grid.3x3.fill") {
            VStack(alignment: .leading, spacing: 12) {
                header(streaks)
                HStack(alignment: .top, spacing: Self.monthSpacing) {
                    ForEach(months, id: \.self) { monthView($0, days: days, colors: colors) }
                }
                // Takes the card's width, whatever is in it, so that the count can go down as well as up.
                .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
                    shown = Activity.monthsThatFit(width, monthWidth: Self.monthWidth, spacing: Self.monthSpacing)
                }
                legend(colors)
            }
        }
        // Left open over midnight: today, and maybe the month, have changed.
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: DispatchQueue.main)) { _ in
            today = .now
        }
    }

    private func header(_ streaks: (current: Int, best: Int)) -> some View {
        HStack(spacing: 10) {
            Button { step(-1) } label: { Image(systemName: "chevron.left") }
                .glassButton(circle: true)
                .help("Earlier months")
                .accessibilityLabel("Previous month")
            Button { step(1) } label: { Image(systemName: "chevron.right") }
                .glassButton(circle: true)
                .disabled(stepsBack == 0)
                .help("Later months")
                .accessibilityLabel("Next month")
            Spacer()
            Label("Streak \(streaks.current) · best \(streaks.best)", systemImage: "flame")
                .foregroundStyle(.secondary)
                .help("Days in a row with something finished. An empty weekend does not break it.")
        }
        .font(.system(size: 12).monospacedDigit())
        .controlSize(.small)
    }

    private func monthView(_ month: Date, days: [Date: [TaskItem]], colors: [String]) -> some View {
        let grid = Activity.grid(month: month)
        let total = grid.compactMap { $0 }.reduce(0) { $0 + (days[$1]?.count ?? 0) }
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(month.formatted(.dateTime.month(.wide).year()))
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text(counted(UInt32(total), "task"))
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(Self.cell), spacing: Self.gap), count: 7),
                      alignment: .leading, spacing: Self.gap) {
                ForEach(Array(weekdays.enumerated()), id: \.offset) { _, name in
                    Text(name)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                ForEach(Array(grid.enumerated()), id: \.offset) { _, day in
                    if let day {
                        cell(day, tasks: days[day] ?? [], colors: colors)
                    } else {
                        Color.clear.frame(width: Self.cell, height: Self.cell)
                    }
                }
            }
        }
        .frame(width: Self.monthWidth)
    }

    private func cell(_ day: Date, tasks: [TaskItem], colors: [String]) -> some View {
        let level = Activity.level(tasks.count)
        let isFuture = day > .now
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        return Button {
            openDay = day
        } label: {
            Text("\(calendar.component(.day, from: day))")
                .font(.system(size: 11, weight: level > 0 ? .semibold : .regular).monospacedDigit())
                .foregroundStyle(level > 0 ? AnyShapeStyle(text(on: colors[level - 1])) : AnyShapeStyle(.secondary))
                .frame(width: Self.cell, height: Self.cell)
                .background {
                    if level > 0 {
                        shape.fill(HSB(hex: colors[level - 1])?.color ?? .blue)
                    } else {
                        shape.fill(.quaternary.opacity(isFuture ? 0.2 : 0.55))
                    }
                }
                .overlay {
                    if calendar.isDateInToday(day) { shape.strokeBorder(.primary.opacity(0.8), lineWidth: 1.5) }
                }
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .disabled(isFuture)
        .opacity(isFuture ? 0.5 : 1)
        .help("\(day.formatted(.dateTime.day().month(.wide))): \(counted(UInt32(tasks.count), "task"))")
        .popover(isPresented: Binding(get: { openDay == day }, set: { if !$0 && openDay == day { openDay = nil } }),
                 arrowEdge: .trailing) {
            DayTasks(model: model, day: day, tasks: tasks) { openDay = nil }
        }
    }

    private func legend(_ colors: [String]) -> some View {
        HStack(spacing: 4) {
            Text("Less")
            RoundedRectangle(cornerRadius: 3, style: .continuous).fill(.quaternary.opacity(0.55))
                .frame(width: 12, height: 12)
            ForEach(Array(colors.enumerated()), id: \.offset) { _, hex in
                RoundedRectangle(cornerRadius: 3, style: .continuous).fill(HSB(hex: hex)?.color ?? .blue)
                    .frame(width: 12, height: 12)
            }
            Text("More")
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
        .help("1–2, 3–4, 5–6, 7 or more tasks a day")
    }

    /// Dark text on a light cell, light on a dark one.
    private func text(on hex: String) -> Color {
        guard let rgb = ActivityPalette.rgb(hex) else { return .white }
        return 0.299 * rgb[0] + 0.587 * rgb[1] + 0.114 * rgb[2] > 150 ? .black : .white
    }

    /// Short weekday names from Monday.
    private var weekdays: [String] {
        let names = calendar.shortStandaloneWeekdaySymbols
        return Array(names[1...]) + [names[0]]
    }

    private func step(_ months: Int) {
        openDay = nil
        stepsBack = max(0, stepsBack - months)
    }
}

/// What was finished on one day.
private struct DayTasks: View {
    let model: AppModel
    let day: Date
    let tasks: [TaskItem]
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(day.formatted(.dateTime.day().month(.wide).year())) · \(counted(UInt32(tasks.count), "task"))")
                .font(.system(size: 12, weight: .semibold))
            if tasks.isEmpty {
                Text("Nothing finished this day.")
                    .foregroundStyle(.secondary)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(tasks, id: \.id) { task in
                            Button {
                                close()
                                model.openCompleted(day: day, task: task.id)
                            } label: {
                                HStack(spacing: 8) {
                                    KindIcon(kind: task.kind)
                                    Text(model.identifier(of: task))
                                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                                        .foregroundStyle(.secondary)
                                    Text(task.title).lineLimit(1)
                                    Spacer(minLength: 8)
                                    if task.archivedAt != nil {
                                        Image(systemName: "archivebox")
                                            .foregroundStyle(.secondary)
                                            .help("Archived")
                                    }
                                    if let project = model.project(of: task) {
                                        ProjectTile(icon: project.icon, size: 14)
                                            .help(project.name)
                                    }
                                }
                                .padding(.horizontal, 6)
                                .padding(.vertical, 5)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(RowButtonStyle())
                        }
                    }
                }
                .frame(height: min(CGFloat(tasks.count) * 29, 290))
            }
        }
        .padding(12)
        .frame(width: 340, alignment: .leading)
    }
}
