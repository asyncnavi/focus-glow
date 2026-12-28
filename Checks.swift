import AppKit
import SwiftUI

// `FocusGlow --check <folder>` tests the timer and saves pictures of the text and panel.

@MainActor func runChecks(folder: String) {
    let t0 = Date(timeIntervalSinceReferenceDate: 1000)
    func at(_ s: TimeInterval) -> Date { t0.addingTimeInterval(s) }
    func expect(_ got: String, _ want: String, _ name: String) {
        print(got == want ? "ok   \(name)" : "FAIL \(name): got \(got), want \(want)")
        if got != want { exit(1) }
    }
    var s = Session(task: "Fix the login screen", length: 1500, runningSince: t0)
    expect(s.clock(at: t0), "25:00", "starts full")
    expect(s.clock(at: at(61)), "23:59", "counts down")
    s.pause(at: at(60)); expect(s.clock(at: at(900)), "24:00", "pause holds the time")
    s.resume(at: at(1000)); expect(s.clock(at: at(1060)), "23:00", "resume continues")
    let saved = try! JSONDecoder().decode(Session.self, from: JSONEncoder().encode(s))
    expect(saved.clock(at: at(1060)), "23:00", "survives a restart")
    expect(s.clock(at: at(2440 + 130)), "+02:10", "shows overtime")
    s.extend(by: 300, at: at(2570)); expect(s.clock(at: at(2570)), "05:00", "+5 min after time is up")
    expect(Session(task: "x", length: nil, runningSince: t0).clock(at: at(3725)), "1:02:05", "no limit counts up")
    let long = Glow.title(for: Session(task: "Investigate the broken search results on the website", length: nil, runningSince: t0), at: t0)
    expect(long, "✦ Investigate the broke…  00:00", "long names are shortened")

    // Plan and log
    let file = URL(fileURLWithPath: folder).appendingPathComponent("log.json")
    for old in (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? [] where old == "log.json" || old.hasPrefix("log-unreadable") {
        try? FileManager.default.removeItem(atPath: folder + "/" + old)
    }
    let store = Store(preview: nil, logFile: file)
    let noon = Calendar.current.startOfDay(for: Date()).addingTimeInterval(43200)
    func after(_ m: Double) -> Date { noon.addingTimeInterval(m * 60) }
    func plan() -> String { store.plan.map { "\($0.task) \($0.minutes)" }.joined(separator: ", ") }
    func day(_ d: Date, _ now: Date) -> String { store.lines(on: d, at: now).map { "\($0.task) \(spell($0.worked))\($0.finished ? " done" : "")" }.joined(separator: ", ") }
    for (task, m) in [("A", 25), ("B", 50), ("C", 0)] { store.add(task, minutes: m) }
    expect(plan(), "A 25, B 50, C 0", "tasks line up in order")
    store.change(store.plan[0], by: 5); store.change(store.plan[1], by: -5); store.change(store.plan[2], by: 5)
    expect(plan(), "A 30, B 45, C 15", "minutes can go up and down")
    expect("\(store.planEnd(at: noon)!.timeIntervalSince(noon) / 60)", "90.0", "shows when the plan ends")
    store.start(store.plan[0], at: noon)
    expect(plan(), "B 45, C 15", "starting a task takes it off the plan")
    store.start(store.plan[1], at: after(10))
    expect(plan(), "A 20, B 45", "switching puts the unfinished task back with its time left")
    store.finish(at: after(25)); store.start(store.plan[0], at: after(30))
    expect(day(noon, after(35)), "A 15m, C 15m done", "log adds up each task and the current one")
    store.finish(at: after(70))
    expect(day(noon, after(80)), "A 50m done, C 15m done", "log marks finished tasks")
    store.start("Oops", minutes: 25, at: after(80)); store.finish(at: after(80.1))
    expect(day(noon, after(81)), "A 50m done, C 15m done", "misclicks are not logged")
    expect(day(noon.addingTimeInterval(-86400), after(81)), "", "other days are separate")
    expect("\(Store(preview: nil, logFile: file).log == store.log)", "true", "log survives a restart")
    for i in 0..<12 { store.add("T\(i)", minutes: 5) }
    expect("\(store.plan.count)", "\(Store.maxPlan)", "plan has a limit")
    try! Data("broken".utf8).write(to: file)
    _ = Store(preview: nil, logFile: file)
    expect("\(try! FileManager.default.contentsOfDirectory(atPath: folder).filter { $0.hasPrefix("log-unreadable") }.count)", "1", "a damaged log is kept, not overwritten")

    // Reminders
    let todo = Store(preview: nil)
    func names() -> String { todo.reminders.map(\.task).joined(separator: ", ") }
    expect("\(Reminder.next(after(90), after: noon) == after(90))", "true", "a later time means today")
    expect("\(Calendar.current.isDate(Reminder.next(after(-60), after: noon), inSameDayAs: noon.addingTimeInterval(86400)))", "true", "a time that has passed means tomorrow")
    todo.remind("Bug", at: after(60)); todo.remind("Data", at: after(30))
    expect(names(), "Data, Bug", "reminders are in time order")
    expect(todo.dueReminder(at: after(29))?.task ?? "none", "none", "a reminder waits for its time")
    expect(todo.dueReminder(at: after(30))?.task ?? "none", "Data", "a reminder comes due on time")
    expect(todo.dueReminder(at: after(3000))?.task ?? "none", "Data", "a missed reminder still shows later")
    todo.snooze(todo.reminders[0], minutes: 10, at: after(55))
    expect("\(names()) \(todo.dueReminder(at: after(59))?.task ?? "none")", "Bug, Data none", "snooze moves a reminder")
    todo.start("Other", minutes: 25, at: after(50)); todo.start(todo.reminders[0], at: after(60))
    expect("\(todo.session!.task) / \(todo.plan.map(\.task)) / \(names())", "Bug / [\"Other\"] / Data", "starting a reminder keeps the task you were on")
    todo.addToPlan(todo.reminders[0])
    expect("\(todo.plan.map(\.task)) \(todo.reminders.count)", "[\"Other\", \"Data\"] 0", "a reminder can join the plan")

    func light(_ hex: UInt32) -> Double {
        let c = [16, 8, 0].map { Double(hex >> $0 & 255) / 255 }.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
        return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]
    }
    for dark in [true, false] {
        let bar = light(dark ? 0x1F1F1F : 0xEDEDED)
        for (name, colors) in Theme.allCases.map({ ($0.name, $0.colors(dark: dark)) }) + [("Overtime", Theme.overtime(dark: dark))] {
            let worst = colors.map { (max(light($0), bar) + 0.05) / (min(light($0), bar) + 0.05) }.min()!
            expect(worst >= 4.5 ? "readable" : String(format: "%.1f:1", worst), "readable", "\(name) on a \(dark ? "dark" : "light") bar")
        }
    }

    let now = Date()
    let run = Session(task: "Fix the login screen", length: 1500, runningSince: now.addingTimeInterval(-272))
    var paused = run; paused.pause(at: now)
    let over = Session(task: "Fix the login screen", length: 60, runningSince: now.addingTimeInterval(-190))
    let rows = Theme.allCases.map { (run, $0) } + [(paused, .aurora), (over, .aurora)]
    let sheet = NSImage(size: NSSize(width: 560, height: 220), flipped: false) { _ in
        for (column, dark) in [true, false].enumerated() {
            (dark ? NSColor(white: 0.12, alpha: 1) : NSColor(white: 0.93, alpha: 1)).setFill()
            NSRect(x: column * 280, y: 0, width: 280, height: 220).fill()
            for (row, (state, theme)) in rows.enumerated() {
                Glow.image(for: state, at: now, theme: theme, dark: dark)
                    .draw(at: NSPoint(x: column * 280 + 12, y: 190 - row * 30), from: .zero, operation: .sourceOver, fraction: 1)
            }
        }
        return true
    }
    func save(_ rep: NSBitmapImageRep, _ name: String) {
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: folder).appendingPathComponent(name))
    }
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1680, pixelsHigh: 660, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = sheet.size
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    sheet.draw(in: NSRect(origin: .zero, size: sheet.size))
    save(rep, "text.png")

    let demo = Store(preview: nil)
    demo.start("Review the new search page", minutes: 25, at: now.addingTimeInterval(-1500)); demo.finish(at: now.addingTimeInterval(-300))
    demo.start("Fix the login screen", minutes: 25, at: now.addingTimeInterval(-272))
    for (task, m) in [("Reply to the comments on the draft article", 15), ("Write the meeting notes", 25), ("Test the photo gallery", 50), ("Plan tomorrow", 0)] { demo.add(task, minutes: m) }
    demo.remind("Send the monthly report", at: Reminder.next(now.addingTimeInterval(1800), after: now))
    demo.remind("Fix the typo on the contact page", at: Reminder.next(now.addingTimeInterval(-3600), after: now))
    let idle = Store(preview: nil)
    for item in demo.plan { idle.add(item.task, minutes: item.minutes) }
    // The color must stay dark behind the text. The faintest text is gray, so this is measured against gray.
    for (name, size, inset, open) in [("card", CGSize(width: 400, height: 183), 18.0, true), ("panel", CGSize(width: 400, height: 568), 18, true), ("small island", CGSize(width: 415, height: 33), 9, false)] {
        var worst = 21.0
        for second in stride(from: 0.0, to: 30, by: 3) {
            let shape = RoundedRectangle(cornerRadius: open ? 34 : 15, style: .continuous)
            let renderer = ImageRenderer(content: FlowingGradient(shape: shape, flowing: false, now: now, still: false, fixed: second).frame(width: size.width, height: size.height))
            let bitmap = NSBitmapImageRep(cgImage: renderer.cgImage!)
            for x in stride(from: Int(inset), to: Int(size.width - inset), by: 6) {
                for y in stride(from: Int(inset), to: Int(size.height - inset), by: 4) {
                    let c = bitmap.colorAt(x: x, y: y)!.usingColorSpace(.sRGB)!
                    let hex = UInt32(c.redComponent * 255) << 16 | UInt32(c.greenComponent * 255) << 8 | UInt32(c.blueComponent * 255)
                    worst = min(worst, (light(open ? 0x9A9A9E : 0xB9A5FF) + 0.05) / (light(hex) + 0.05))
                }
            }
        }
        print(String(format: "     lowest contrast on the %@: %.1f:1", name, worst))
        expect(worst >= 4.5 ? "readable" : "too bright", "readable", "text on the gradient, \(name)")
    }

    // The screen the island is on
    let displays = [Display(id: "A", name: "Monitor", hasNotch: false), Display(id: "B", name: "Built-in", hasNotch: true), Display(id: "C", name: "Monitor", hasNotch: false)]
    func shown(_ chosen: String?, _ list: [Display]) -> String { Display.pick(chosen, from: list)?.id ?? "none" }
    expect(shown("C", displays), "C", "uses the screen you chose")
    expect(shown(nil, displays), "B", "starts on the screen with the notch")
    expect(shown("C", Array(displays.prefix(2))), "B", "uses the notch while your screen is unplugged")
    expect(shown("C", [displays[0]]), "A", "uses the main screen without a notch")
    expect(Display.numbered(displays).map(\.name).joined(separator: ", "), "Monitor (1), Built-in, Monitor (2)", "tells equal screens apart")
    demo.displays = Display.numbered(displays)

    // The island stays inside the menu bar, off the window below
    let plain = IslandModel(); plain.notch = CGSize(width: 0, height: 30)
    expect("\(plain.rect.minY) \(plain.rect.maxY)", "3.0 27.0", "leaves space above and below without a notch")
    let notched = IslandModel(); notched.notch = CGSize(width: 185, height: 32)
    expect("\(notched.rect.maxY)", "32.0", "ends at the bottom of the notch")

    // The island and the dialog in each state, on a gray desktop
    func picture(_ view: some View, _ name: String) {
        let host = NSHostingView(rootView: view.padding(14).background(Color.gray))
        host.frame = NSRect(origin: .zero, size: host.fittingSize)
        let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = host
        RunLoop.main.run(until: Date().addingTimeInterval(0.4))
        let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
        host.cacheDisplay(in: host.bounds, to: bitmap)
        save(bitmap, name + ".png")
    }
    for (name, store, tucked) in [("working", demo, false), ("tucked", demo, true), ("idle", idle, false)] {
        let model = IslandModel()
        model.tucked = tucked
        model.textWidth = Glow.image(for: store.session, at: now, theme: store.theme, dark: true).size.width
        picture(IslandView(store: store, island: model, click: {}), "island-" + name)
    }
    plain.textWidth = Glow.image(for: demo.session, at: now, theme: demo.theme, dark: true).size.width
    picture(IslandView(store: demo, island: plain, click: {}), "island-no-notch")
    let late = Store(preview: nil); late.remind("Send the monthly report", at: now.addingTimeInterval(-5))
    let up = Store(preview: over)
    let pages: [(String, Store, DialogView.Page, Panel.Tab)] = [("focus", demo, .panel, .focus), ("reminders", demo, .panel, .reminders), ("log", demo, .panel, .log),
        ("next", idle, .panel, .focus), ("empty", Store(preview: nil), .panel, .focus), ("alert", late, .alert, .focus), ("time-up", up, .card, .focus)]
    for (name, store, page, tab) in pages {
        picture(DialogView(store: store, page: page, refresh: {}, openPanel: {}, close: {}, tab: tab), "dialog-" + name)
    }
}
