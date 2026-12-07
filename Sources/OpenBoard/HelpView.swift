import SwiftUI

/// The help window: sections on the left, the chosen one's text on the right.
struct HelpView: View {
    static let windowID = "help"
    @ViewState private var selected: String? = HelpContent.sections.first?.id

    private var section: HelpSection? {
        HelpContent.sections.first { $0.id == selected } ?? HelpContent.sections.first
    }

    var body: some View {
        NavigationSplitView {
            List(HelpContent.sections, selection: $selected) { section in
                Label(section.title, systemImage: section.symbol)
            }
            // On screen the split view gave less than the column width asks for and cut the names off.
            .frame(minWidth: 220)
            .navigationSplitViewColumnWidth(min: 220, ideal: 220, max: 280)
            // Without the list there is no way between sections.
            .toolbar(removing: .sidebarToggle)
        } detail: {
            if let section {
                ScrollView {
                    text(of: section)
                        .padding(24)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .id(section.id)
            }
        }
        .frame(minWidth: 620, minHeight: 420)
    }

    private func text(of section: HelpSection) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Label(section.title, systemImage: section.symbol)
                .font(.title2.weight(.semibold))
            Text(section.summary)
            VStack(alignment: .leading, spacing: 8) {
                Text("Как пользоваться").font(.headline)
                ForEach(section.steps, id: \.self) { step in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("•").foregroundStyle(.secondary)
                        Text(step)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Пример").font(.headline)
                Text(section.example)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.quaternary.opacity(0.5)))
        }
        .textSelection(.enabled)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// The (i) beside the sidebar button; opens the help window, or brings the open one forward.
struct HelpButton: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button {
            openWindow(id: HelpView.windowID)
        } label: {
            Image(systemName: "info.circle")
        }
        .glassButton(circle: true)
        .controlSize(.small)
        .focusEffectDisabled()
        .focusable(false)
        .help("Справка (⌘?)")
        .accessibilityLabel("Справка")
    }
}
