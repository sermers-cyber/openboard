#if TEST_TOOLS
// Shift and a mouse wheel, or a side wheel, over the sidebar step between projects: up or right goes on.
import AppKit
import OpenBoardCore

enum WheelChecks {
    static func run(model: AppModel) async {
        let ids = model.projects.map(\.id)
        guard ids.count > 2 else { return ImprovementChecks.report("WHEEL", "setup", false, "needs three projects") }

        /// A wheel event as a mouse sends it: no gesture phase; line steps, or pixels with smooth scrolling.
        func wheel(_ y: Int32, x: Int32 = 0, shift: Bool = true, smooth: Bool = false, inside: Bool = true) -> Bool {
            guard let source = CGEvent(scrollWheelEvent2Source: nil, units: smooth ? .pixel : .line,
                                       wheelCount: 2, wheel1: y, wheel2: x, wheel3: 0)
            else { return false }
            source.flags = shift ? .maskShift : []
            source.timestamp = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
            guard let event = NSEvent(cgEvent: source) else { return false }
            return model.pager.handle(event, inside: inside, model: model)
        }
        func start(_ index: Int) async {
            model.destination = .project(ids[index])
            await ImprovementChecks.pause(900)
        }
        func expect(_ name: String, _ used: Bool, _ wasUsed: Bool, _ index: Int) async {
            await ImprovementChecks.pause(900)
            let now = ids.firstIndex { model.destination == .project($0) } ?? -1
            ImprovementChecks.report("WHEEL", name, used == wasUsed && now == index,
                                     "used \(used), project \(now), expected \(index)")
        }

        await start(1)
        await expect("down goes back", wheel(-1), true, 0)
        await expect("up goes to the next", wheel(1), true, 1)
        await expect("sideways, as macOS turns it with Shift", wheel(0, x: 1), true, 2)
        await expect("side wheel without Shift goes back", wheel(0, x: -1, shift: false), true, 1)
        await expect("side wheel without Shift goes on", wheel(0, x: 1, shift: false), true, 2)
        await expect("vertical wheel without Shift", wheel(-1, shift: false), false, 2)
        await expect("outside the sidebar", wheel(-1, inside: false), false, 2)
        await expect("side wheel outside the sidebar", wheel(0, x: -1, shift: false, inside: false), false, 2)
        await start(0)
        await expect("stops at the first", wheel(-1), true, 0)
        await start(ids.count - 1)
        await expect("stops at the last", wheel(1), true, ids.count - 1)
        await start(0)
        var used = true
        for _ in 0..<6 {
            used = wheel(8, smooth: true) && used
            await ImprovementChecks.pause(30)
        }
        await expect("one smooth-scroll burst is one step", used, true, 1)
        model.defaults.set(true, forKey: SettingKey.reverseProjectWheel)
        await start(1)
        await expect("reversed: up goes back", wheel(1), true, 0)
        await expect("reversed: down goes to the next", wheel(-1), true, 1)
        await expect("reversed: side wheel right goes back", wheel(0, x: 1, shift: false), true, 0)
        await expect("reversed: side wheel left goes on", wheel(0, x: -1, shift: false), true, 1)
        model.defaults.set(false, forKey: SettingKey.reverseProjectWheel)
        await start(0)
        let first = wheel(1)
        await ImprovementChecks.pause(250)
        let second = wheel(1)
        await expect("two notches are two steps", first && second, true, 2)
    }
}
#endif
