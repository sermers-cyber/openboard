import AppKit
import OpenBoardCore
import SwiftUI

enum SettingsTab: String, CaseIterable {
    case general, appearance, sidebar, board, types, data, icon
}

struct SettingsView: View {
    let model: AppModel?
    @AppStorage(SettingKey.settingsTab) private var tab: SettingsTab = .general

    var body: some View {
        TabView(selection: $tab) {
            GeneralSettings()
                .tabItem { Label("General", systemImage: "gearshape") }
                .tag(SettingsTab.general)
            AppearanceSettings()
                .tabItem { Label("Appearance", systemImage: "paintpalette") }
                .tag(SettingsTab.appearance)
            SidebarSettings()
                .tabItem { Label("Sidebar", systemImage: "sidebar.left") }
                .tag(SettingsTab.sidebar)
            BoardSettings()
                .tabItem { Label("Board", systemImage: "rectangle.split.3x1") }
                .tag(SettingsTab.board)
            TypeSettings()
                .tabItem { Label("Types", systemImage: "square.grid.2x2") }
                .tag(SettingsTab.types)
            DataSettings(model: model)
                .tabItem { Label("Data", systemImage: "externaldrive") }
                .tag(SettingsTab.data)
            IconSettings()
                .tabItem { Label("Icon", systemImage: "app.dashed") }
                .tag(SettingsTab.icon)
        }
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct GeneralSettings: View {
    @AppStorage(SettingKey.launchPage) private var launchPage: LaunchPage = .lastProject
    @AppStorage(SettingKey.newTaskPosition) private var newTaskPosition: NewTaskPosition = .bottom
    @AppStorage(SettingKey.confirmDeletes) private var confirmDeletes = true

    var body: some View {
        Form {
            Picker("Open at launch", selection: $launchPage) {
                ForEach(LaunchPage.allCases) { Text($0.title).tag($0) }
            }
            Picker("Add new tasks to the", selection: $newTaskPosition) {
                ForEach(NewTaskPosition.allCases) { Text($0.title).tag($0) }
            }
            Toggle("Ask before deleting tasks", isOn: $confirmDeletes)
        }
        .formStyle(.grouped)
    }
}

private struct SidebarSettings: View {
    @AppStorage(SettingKey.themeTint) private var tint: ThemeTint = .window
    @AppStorage(SettingKey.swipeBetweenProjects) private var swipes = true
    @AppStorage(SettingKey.reverseProjectWheel) private var reversesWheel = false
    @AppStorage(SettingKey.sidebarShowsPlanning) private var showsPlanning = true
    @AppStorage(SettingKey.sidebarAutoHides) private var autoHides = true

    var body: some View {
        Form {
            Section {
                Toggle("Show the hidden sidebar when pointing at the left edge", isOn: $autoHides)
                Picker("Project theme", selection: $tint) {
                    ForEach(ThemeTint.allCases) { Text($0.title).tag($0) }
                }
                Toggle("Switch projects with a two-finger swipe", isOn: $swipes)
                Toggle("Reverse the mouse wheel between projects", isOn: $reversesWheel)
                    .help("Shift and the wheel over the sidebar, and a side wheel that moves in steps. Off: up or right shows the next project. On: down or left does.")
                Toggle("Show modules and labels", isOn: $showsPlanning)
            } footer: {
                Text("Each project has its own color, gradient, intensity, and grain in Project Settings. Pin tasks and modules to a project's page from their menus, and click a section title to fold it. Click a project's dot at the bottom of the sidebar, press ⌥⌘← or ⌥⌘→, or ⌃1 to ⌃9 to switch.")
                    .font(.caption)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

private struct AppearanceSettings: View {
    @AppStorage(SettingKey.appearance) private var appearance: AppAppearance = .system
    @AppStorage(SettingKey.accent) private var accent: AccentChoice = .blue
    @AppStorage(SettingKey.density) private var density: CardDensity = .comfortable

    var body: some View {
        Form {
            Picker("Theme", selection: $appearance) {
                ForEach(AppAppearance.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            LabeledContent("Accent color") {
                HStack(spacing: 8) {
                    ForEach(AccentChoice.allCases) { choice in
                        Button {
                            accent = choice
                        } label: {
                            Circle()
                                .fill(choice.color.map { AnyShapeStyle($0.gradient) } ?? AnyShapeStyle(.tint))
                                .overlay {
                                    if choice == .system {
                                        Circle().strokeBorder(.white.opacity(0.7), lineWidth: 1).padding(5)
                                    }
                                }
                                .frame(width: 18, height: 18)
                                .overlay {
                                    if accent == choice {
                                        Circle().strokeBorder(.primary.opacity(0.8), lineWidth: 2).padding(-3)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                        .help(choice == .system ? "Use the system accent color" : choice.title)
                    }
                }
            }
            Picker("Card density", selection: $density) {
                ForEach(CardDensity.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            PageFrameSection()
            ActivityColorsSection()
        }
        .formStyle(.grouped)
    }
}

/// The frame around the page: on or off, its width and corners, and full screen.
private struct PageFrameSection: View {
    @AppStorage(SettingKey.pageFrame) private var showsFrame = true
    @AppStorage(SettingKey.pageFrameWidth) private var frameWidth = PageFrame.defaultWidth
    @AppStorage(SettingKey.pageCornerRadius) private var cornerRadius = PageFrame.defaultCornerRadius
    @AppStorage(SettingKey.pageFrameInFullScreen) private var inFullScreen: FullScreenFrame = .keep

    var body: some View {
        Section {
            Toggle("Frame around the page", isOn: $showsFrame)
            LabeledContent("Frame width") {
                HStack {
                    Slider(value: $frameWidth, in: PageFrame.widths, step: 1)
                        .frame(width: 160)
                    Text("\(Int(frameWidth)) pt")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 40, alignment: .trailing)
                }
            }
            .disabled(!showsFrame)
            LabeledContent("Page corners") {
                HStack {
                    Slider(value: $cornerRadius, in: PageFrame.cornerRadii, step: 1)
                        .frame(width: 160)
                    Text("\(Int(cornerRadius)) pt")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 40, alignment: .trailing)
                }
            }
            .disabled(!showsFrame)
            Picker("In full screen", selection: $inFullScreen) {
                ForEach(FullScreenFrame.allCases) { Text($0.title).tag($0) }
            }
            .disabled(!showsFrame)
        } header: {
            Text("Page frame")
        } footer: {
            Text("The page sits on a rounded card with the project’s theme around it. ⌥⌘F turns the frame on or off.")
                .font(.caption)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .foregroundStyle(.secondary)
        }
    }
}

/// The colors of Home's calendar of finished work.
private struct ActivityColorsSection: View {
    @AppStorage(SettingKey.activityPalette) private var palette: ActivityPalette = .blueYellow
    @AppStorage(SettingKey.activityLowColor) private var low = ActivityPalette.defaultLow
    @AppStorage(SettingKey.activityHighColor) private var high = ActivityPalette.defaultHigh

    var body: some View {
        Section("Home calendar") {
            Picker("Colors", selection: $palette) {
                ForEach(ActivityPalette.allCases) { Text($0.title).tag($0) }
            }
            if palette == .custom {
                ColorPicker("A little done", selection: color($low), supportsOpacity: false)
                ColorPicker("A lot done", selection: color($high), supportsOpacity: false)
            }
            LabeledContent("Preview") {
                HStack(spacing: 4) {
                    ForEach(Array(ActivityPalette.colors(palette, low: low, high: high).enumerated()), id: \.offset) { _, hex in
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(HSB(hex: hex)?.color ?? .clear)
                            .frame(width: 18, height: 18)
                    }
                }
            }
        }
    }

    private func color(_ hex: Binding<String>) -> Binding<Color> {
        Binding(get: { HSB(hex: hex.wrappedValue)?.color ?? .blue }, set: { hex.wrappedValue = HSB($0).hex })
    }
}

private struct IconSettings: View {
    @AppStorage(SettingKey.appIconLook) private var look: AppIconLook = .light

    var body: some View {
        Form {
            Section {
                Picker("Look", selection: $look) {
                    ForEach(AppIconLook.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                AppIconPicker(look: look)
            } header: {
                Text("App icon")
            } footer: {
                Text("The Dock icon changes right away and keeps its look in light and dark mode. Finder picks it up on the next build.")
                    .font(.caption)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

private struct AppIconPicker: View {
    let look: AppIconLook
    @AppStorage(SettingKey.appIcon) private var appIcon: AppIconStyle = .standard

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 12) {
            ForEach(AppIconStyle.allCases) { style in
                Button {
                    appIcon = style
                } label: {
                    VStack(spacing: 6) {
                        AppIconTile(style: style, isDark: look.isDark)
                            .frame(width: 52, height: 52)
                            .shadow(color: .black.opacity(0.15), radius: 2, y: 1)
                            .padding(4)
                            .overlay {
                                if appIcon == style {
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .strokeBorder(.tint, lineWidth: 2.5)
                                }
                            }
                        Text(style.title)
                            .font(.caption)
                            .foregroundStyle(appIcon == style ? .primary : .secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(appIcon == style ? .isSelected : [])
            }
        }
        .padding(.vertical, 4)
    }
}

struct CardPropertyToggles: View {
    @AppStorage(SettingKey.showTaskID) private var showsID = true
    @AppStorage(SettingKey.showPriority) private var showsPriority = true
    @AppStorage(SettingKey.showLabels) private var showsLabels = true
    @AppStorage(SettingKey.showDueDate) private var showsDueDate = true
    @AppStorage(SettingKey.showModule) private var showsModule = true

    var body: some View {
        Toggle("Type and ID", isOn: $showsID)
        Toggle("Priority", isOn: $showsPriority)
        Toggle("Labels", isOn: $showsLabels)
        Toggle("Due date", isOn: $showsDueDate)
        Toggle("Module", isOn: $showsModule)
    }
}

private struct BoardSettings: View {
    @AppStorage(SettingKey.doneWindow) private var doneWindow: DoneWindow = .month
    @AppStorage(SettingKey.showBacklogColumn) private var showsBacklog = true
    @AppStorage(SettingKey.cardStyle) private var cardStyle: CardStyle = .glass
    @AppStorage(SettingKey.finishedGoOnTop) private var finishedGoOnTop = true

    var body: some View {
        Form {
            Section {
                Picker("Cards", selection: $cardStyle) {
                    ForEach(CardStyle.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
            } footer: {
                Text("Liquid Glass cards let the project's theme show through the board.")
                    .font(.caption)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .foregroundStyle(.secondary)
            }
            Section("Show on cards") {
                CardPropertyToggles()
            }
            Section {
                Toggle("Show the Backlog as the first Kanban column", isOn: $showsBacklog)
            }
            Section {
                Toggle("Move finished tasks to the top of Done", isOn: $finishedGoOnTop)
                Picker("Done lanes show", selection: $doneWindow) {
                    ForEach(DoneWindow.allCases) { Text($0.title).tag($0) }
                }
            } footer: {
                Text("Dragging a card into Done puts it at the top, wherever you drop it; the menus and shortcuts always do. Older finished tasks stay in your data and in exports; they are only hidden from the board.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

/// Own names, icons, and colors for the four task types.
private struct TypeSettings: View {
    private let styles = KindStyles.shared

    var body: some View {
        Form {
            Section {
                ForEach(TaskKind.all, id: \.self) { row($0) }
                HStack {
                    Spacer()
                    Button("Restore Defaults") { styles.reset() }
                        .disabled(!styles.isCustomized)
                }
            } header: {
                Text("Task types")
            } footer: {
                Text("Your tasks keep their type; only how it looks changes. Leave a name empty for the original one. Exports and the openboard command keep the original words.")
                    .font(.caption)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private func row(_ kind: TaskKind) -> some View {
        let original = KindStyle.original(of: kind).title
        return HStack(spacing: 10) {
            KindIcon(kind: kind, size: 22)
            TextField(original, text: Binding(get: { styles.typedName(of: kind) }, set: { styles.setName($0, of: kind) }),
                      prompt: Text(original))
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel("Name of \(original)")
            Picker("Icon of \(original)", selection: Binding(get: { kind.symbol }, set: { styles.setSymbol($0, of: kind) })) {
                ForEach(KindStyle.symbols, id: \.self) { Image(systemName: $0).tag($0) }
            }
            .labelsHidden()
            .fixedSize()
            .frame(width: 70, alignment: .trailing)
            Picker("Color of \(original)",
                   selection: Binding(get: { styles.style(kind).color }, set: { styles.setColor($0, of: kind) })) {
                ForEach(KindColor.allCases) { Text($0.title).tag($0) }
            }
            .labelsHidden()
            .fixedSize()
            // As wide as the widest color name, so the four rows line up.
            .frame(width: 100, alignment: .trailing)
        }
    }
}

private struct DataSettings: View {
    let model: AppModel?
    @AppStorage(SettingKey.automaticBackups) private var automaticBackups = true
    @AppStorage(SettingKey.lastBackupAt) private var lastBackupAt: Double = 0

    var body: some View {
        Form {
            if let model {
                Section {
                    LabeledContent("Data file") {
                        Text(model.storePath)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .textSelection(.enabled)
                            .foregroundStyle(.secondary)
                    }
                    HStack {
                        Spacer()
                        Button("Show in Finder") {
                            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: model.storePath)])
                        }
                    }
                }
                Section {
                    Toggle("Back up automatically every day", isOn: $automaticBackups)
                    LabeledContent("Last backup", value: lastBackupText)
                    HStack {
                        Spacer()
                        Button("Show Backups") {
                            let folder = Backups.folder(for: model.storePath)
                            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                            NSWorkspace.shared.open(folder)
                        }
                        Button("Back Up Now") { Backups.backUp(model: model) }
                    }
                } footer: {
                    Text("Backups are JSON exports kept next to your data. The newest \(Backups.kept) are kept.")
                        .foregroundStyle(.secondary)
                }
                Section {
                    HStack {
                        Text("Move your data to another Mac or keep a copy anywhere.")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Import…") { DataTransfer.importFile(into: model) }
                        Button("Export…") { DataTransfer.exportFile(from: model) }
                    }
                }
            } else {
                Text("Your data could not be opened.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private var lastBackupText: String {
        guard lastBackupAt > 0 else { return "Never" }
        return Date(timeIntervalSince1970: lastBackupAt).formatted(date: .abbreviated, time: .shortened)
    }
}

/// The gear beside the (i); opens the Settings window, as ⌘, does.
struct SettingsButton: View {
    var body: some View {
        SettingsLink {
            Image(systemName: "gearshape")
        }
        .glassButton(circle: true)
        .controlSize(.small)
        .focusEffectDisabled()
        .focusable(false)
        .help("Settings (⌘,)")
        .accessibilityLabel("Settings")
    }
}
