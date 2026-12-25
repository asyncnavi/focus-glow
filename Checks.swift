import AppKit
import SwiftUI

// `FocusGlow --check <folder>` tests the timer and saves pictures of the text and panel.

func runChecks(folder: String) {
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
    expect(long, "✦ Investigate the broken sear…  00:00", "long names are shortened")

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

    let host = NSHostingView(rootView: Panel(store: Store(preview: run), refresh: {}, close: {}).background(Color(nsColor: .windowBackgroundColor)))
    host.frame = NSRect(origin: .zero, size: host.fittingSize)
    let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
    window.contentView = host
    RunLoop.main.run(until: Date().addingTimeInterval(0.5))
    let panel = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
    host.cacheDisplay(in: host.bounds, to: panel)
    save(panel, "panel.png")
}
