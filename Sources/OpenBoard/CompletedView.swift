import OpenBoardCore
import SwiftUI

/// The Completed page: finished work by the day it was done, for a day, a period, or a recent stretch.
struct CompletedView: View {
    @Bindable var model: AppModel

    static let symbol = "checkmark.circle"

    var body: some View {
        let groups = Completed.groups(model.tasks, filter: model.completedFilter)
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: Self.symbol)
                    .foregroundStyle(.secondary)
                Text("Completed")
                    .font(.system(size: 14, weight: .semibold))
                Spacer()
                Text(counted(UInt32(groups.reduce(0) { $0 + $1.tasks.count }), "task"))
                    .font(.system(size: 12).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            Divider()
            filters
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
            Divider()
            if groups.isEmpty {
                ContentUnavailableView("Nothing Finished Then", systemImage: Self.symbol,
                                       description: Text("Pick other days, or another project."))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                list(groups)
            }
        }
    }

    private var filters: some View {
        VStack(alignment: .leading, spacing: 8) {
            FlowLayout(spacing: 6) {
                ForEach(CompletedFilter.Span.allCases, id: \.self) { span in
                    SpanChip(title: span.title, isSelected: model.completedFilter.span == span) {
                        model.completedFilter.span = span
                    }
                }
            }
            // Wraps like the row above: with the task panel open there is little width to spare.
            FlowLayout(spacing: 14) {
                switch model.completedFilter.span {
                case .day:
                    DatePicker("Day", selection: $model.completedFilter.day, displayedComponents: .date)
                        .fixedSize()
                case .period:
                    DatePicker("From", selection: $model.completedFilter.from, displayedComponents: .date)
                        .fixedSize()
                    DatePicker("To", selection: $model.completedFilter.to, displayedComponents: .date)
                        .fixedSize()
                default:
                    EmptyView()
                }
                Picker("Project", selection: $model.completedFilter.projectID) {
                    Text("All projects").tag(String?.none)
                    ForEach(model.projects, id: \.id) { Text($0.name).tag(Optional($0.id)) }
                }
                .fixedSize()
                Picker("Order", selection: $model.completedFilter.newestFirst) {
                    Text("Newest first").tag(true)
                    Text("Oldest first").tag(false)
                }
                .fixedSize()
            }
            .datePickerStyle(.compact)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .controlSize(.small)
    }

    private func list(_ groups: [(day: Date, tasks: [TaskItem])]) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 4) {
                ForEach(groups, id: \.day) { group in
                    Text("\(group.day.formatted(.dateTime.day().month(.wide).year())) · \(group.tasks.count)")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.top, 12)
                        .padding(.horizontal, 10)
                    ForEach(group.tasks, id: \.id) { CompletedRow(model: model, task: $0) }
                }
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 16)
        }
    }
}

/// A stretch of days to pick. The chosen one is filled, so it reads as chosen in any window and theme.
private struct SpanChip: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background {
                    Capsule().fill(isSelected ? AnyShapeStyle(.primary.opacity(0.22)) : AnyShapeStyle(.quaternary.opacity(0.5)))
                }
                .overlay {
                    if isSelected { Capsule().strokeBorder(.primary.opacity(0.55), lineWidth: 1) }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct CompletedRow: View {
    let model: AppModel
    let task: TaskItem

    private static let created: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "dd.MM.yyyy"
        return formatter
    }()

    var body: some View {
        Button {
            model.selectedTaskID = task.id
        } label: {
            HStack(spacing: 10) {
                KindIcon(kind: task.kind)
                Text(model.identifier(of: task))
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
                Text(task.title)
                    .lineLimit(1)
                if task.archivedAt != nil {
                    Label("Archived", systemImage: "archivebox")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                if let project = model.project(of: task) {
                    ProjectTile(icon: project.icon, size: 14)
                    Text(project.name)
                        .lineLimit(1)
                        .foregroundStyle(.secondary)
                }
                Text("Created \(Self.created.string(from: date(task.createdAt)))")
                    .lineLimit(1)
                    .foregroundStyle(.tertiary)
                    .monospacedDigit()
                if let completedAt = task.completedAt {
                    Text(date(completedAt), format: .dateTime.hour().minute())
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                        .frame(minWidth: 40, alignment: .trailing)
                }
            }
            .font(.system(size: 13))
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(.quaternary.opacity(model.selectedTaskID == task.id ? 0.9 : 0.3))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func date(_ millis: Int64) -> Date {
        Date(timeIntervalSince1970: Double(millis) / 1000)
    }
}

/// The header button on a board that opens the Completed page.
struct CompletedButton: View {
    let model: AppModel
    let projectID: String?

    var body: some View {
        Button {
            model.openCompleted(project: projectID)
        } label: {
            Image(systemName: CompletedView.symbol)
        }
        .glassButton(circle: true)
        .help(projectID == nil ? "Completed work" : "Completed work in this project")
        .accessibilityLabel("Completed")
    }
}
