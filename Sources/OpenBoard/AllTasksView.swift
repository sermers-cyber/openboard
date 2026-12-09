import OpenBoardCore
import SwiftUI

/// The All Tasks page: a header and the board.
struct AllTasksView: View {
    let model: AppModel

    var body: some View {
        if model.projects.isEmpty {
            ContentUnavailableView {
                Label("No Projects Yet", systemImage: "square.stack.3d.up")
            } description: {
                Text("Create a project to start planning.")
            } actions: {
                Button("New Project") { model.beginNewProject() }
                    .glassButton(prominent: true)
            }
        } else {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: Self.symbol)
                        .foregroundStyle(.secondary)
                    Text("All Tasks")
                        .font(.system(size: 14, weight: .semibold))
                    Spacer()
                    CompletedButton(model: model, projectID: nil)
                    FilterMenu(model: model)
                    SortMenu(model: model)
                    Button("Add work item") { model.beginNewTask() }
                        .glassButton()
                        .help("New work item (⌘N)")
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                Divider()
                BoardView(model: model)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    static let symbol = "rectangle.3.group"
}
