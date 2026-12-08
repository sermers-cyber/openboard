// The person's own names, icons, and colors for the four task types. Display only: the stored
// kinds, exports, and the agent command keep the original words.
import OpenBoardCore
import SwiftUI

enum KindColor: String, CaseIterable, Identifiable {
    case blue, indigo, purple, pink, red, orange, yellow, green, teal, gray

    var id: Self { self }

    var title: String {
        rawValue.prefix(1).uppercased() + rawValue.dropFirst()
    }

    var color: Color {
        switch self {
        case .blue: .blue
        case .indigo: .indigo
        case .purple: .purple
        case .pink: .pink
        case .red: .red
        case .orange: .orange
        case .yellow: .yellow
        case .green: .green
        case .teal: .teal
        case .gray: .gray
        }
    }
}

/// How one task type looks.
struct KindStyle: Equatable {
    var title: String
    var symbol: String
    var color: KindColor

    /// The icons offered in Settings.
    static let symbols = [
        "checkmark.square", "sparkles", "arrow.up.forward.square", "ant",
        "star", "flag", "bolt", "flame", "lightbulb", "hourglass", "clock", "calendar",
        "phone", "envelope", "bubble.left", "person", "person.2", "cart", "creditcard",
        "doc.text", "folder", "paintbrush", "photo", "video", "megaphone", "chart.bar",
        "wrench.and.screwdriver", "magnifyingglass", "exclamationmark.triangle", "questionmark.circle",
    ]

    static func original(of kind: TaskKind) -> KindStyle {
        switch kind {
        case .task: KindStyle(title: "Task", symbol: "checkmark.square", color: .blue)
        case .feature: KindStyle(title: "Feature", symbol: "sparkles", color: .indigo)
        case .improvement: KindStyle(title: "Improvement", symbol: "arrow.up.forward.square", color: .green)
        case .bug: KindStyle(title: "Bug", symbol: "ant", color: .red)
        }
    }
}

/// The settings behind `TaskKind.title`, `symbol`, and `color`. Observable, so a change in Settings
/// redraws every view that shows a type.
@Observable
final class KindStyles {
    static let shared = KindStyles(defaults: Launch.defaults)

    private struct Own: Equatable {
        var name: String?
        var symbol: String?
        var color: String?
    }

    @ObservationIgnored private let defaults: UserDefaults
    private var own: [TaskKind: Own] = [:]

    init(defaults: UserDefaults) {
        self.defaults = defaults
        for kind in TaskKind.all {
            own[kind] = Own(
                name: defaults.string(forKey: Self.key("kindName", kind)),
                symbol: defaults.string(forKey: Self.key("kindSymbol", kind)),
                color: defaults.string(forKey: Self.key("kindColor", kind))
            )
        }
    }

    func style(_ kind: TaskKind) -> KindStyle {
        var style = KindStyle.original(of: kind)
        let name = typedName(of: kind).trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty { style.title = name }
        if let symbol = own[kind]?.symbol, KindStyle.symbols.contains(symbol) { style.symbol = symbol }
        if let color = own[kind]?.color.flatMap(KindColor.init) { style.color = color }
        return style
    }

    /// The name as typed in Settings, empty while the original one is used.
    func typedName(of kind: TaskKind) -> String {
        own[kind]?.name ?? ""
    }

    func setName(_ name: String, of kind: TaskKind) {
        own[kind, default: Own()].name = name.isEmpty ? nil : name
        defaults.set(own[kind]?.name, forKey: Self.key("kindName", kind))
    }

    func setSymbol(_ symbol: String, of kind: TaskKind) {
        own[kind, default: Own()].symbol = symbol
        defaults.set(symbol, forKey: Self.key("kindSymbol", kind))
    }

    func setColor(_ color: KindColor, of kind: TaskKind) {
        own[kind, default: Own()].color = color.rawValue
        defaults.set(color.rawValue, forKey: Self.key("kindColor", kind))
    }

    var isCustomized: Bool {
        TaskKind.all.contains { style($0) != KindStyle.original(of: $0) }
    }

    func reset() {
        for kind in TaskKind.all {
            own[kind] = Own()
            for prefix in ["kindName", "kindSymbol", "kindColor"] { defaults.removeObject(forKey: Self.key(prefix, kind)) }
        }
    }

    /// A type as History stored it (the original word), under its current name.
    func history(_ stored: String) -> String {
        TaskKind.all.first { KindStyle.original(of: $0).title == stored }.map { style($0).title } ?? stored
    }

    private static func key(_ prefix: String, _ kind: TaskKind) -> String {
        "\(prefix).\(KindStyle.original(of: kind).title.lowercased())"
    }
}
