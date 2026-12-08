#if TEST_TOOLS
// Own names, icons, and colors for the four task types.
import Foundation
import OpenBoardCore

enum KindChecks {
    static func run() {
        let suite = "com.igorsyrbu.openboard.kindchecks"
        guard let defaults = UserDefaults(suiteName: suite) else { return report("setup", false, "no suite") }
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }

        let styles = KindStyles(defaults: defaults)
        let plain = TaskKind.all.map { styles.style($0) }
        report("untouched types keep their names", plain.map(\.title) == ["Task", "Feature", "Improvement", "Bug"]
               && plain.map(\.symbol) == ["checkmark.square", "sparkles", "arrow.up.forward.square", "ant"]
               && plain.map(\.color) == [.blue, .indigo, .green, .red], "\(plain)")

        styles.setName("  Звонок ", of: .bug)
        styles.setSymbol("phone", of: .bug)
        styles.setColor(.orange, of: .bug)
        let own = KindStyle(title: "Звонок", symbol: "phone", color: .orange)
        report("own name, icon, and color", styles.style(.bug) == own, "\(styles.style(.bug))")
        report("the other types stay", styles.style(.task) == plain[0], "\(styles.style(.task))")
        report("kept for the next launch", KindStyles(defaults: defaults).style(.bug) == own,
               "\(KindStyles(defaults: defaults).style(.bug))")

        styles.setName("   ", of: .bug)
        report("an empty name means the original", styles.style(.bug).title == "Bug", styles.style(.bug).title)

        defaults.set("no.such.symbol.here", forKey: "kindSymbol.task")
        defaults.set("plaid", forKey: "kindColor.task")
        report("unknown stored values fall back", KindStyles(defaults: defaults).style(.task) == plain[0],
               "\(KindStyles(defaults: defaults).style(.task))")

        report("History shows today's name", styles.history("Feature") == "Feature" && styles.history("Bug") == "Bug", "")
        styles.setName("Дизайн", of: .feature)
        report("old History entries are renamed", styles.history("Feature") == "Дизайн" && styles.history("—") == "—",
               styles.history("Feature"))

        styles.reset()
        report("reset restores all four", TaskKind.all.map { styles.style($0) } == plain
               && !styles.isCustomized && KindStyles(defaults: defaults).style(.feature) == plain[1], "")
    }

    private static func report(_ name: String, _ passed: Bool, _ seen: @autoclosure () -> String = "") {
        ImprovementChecks.report("KINDS", name, passed, seen())
    }
}
#endif
