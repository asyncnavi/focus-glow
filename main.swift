// Focus Glow: shows what you are working on, with a timer, as glowing text in the menu bar.
import AppKit
import ServiceManagement
import SwiftUI

// MARK: - Session

/// One piece of work. All times are computed from dates, so sleep and restarts do not break the timer.
struct Session: Codable, Equatable {
    var task: String
    /// Planned length in seconds, or nil to count up with no limit.
    var length: TimeInterval?
    /// Time worked before the current run started.
    var banked: TimeInterval = 0
    /// Start of the current run, or nil while paused.
    var runningSince: Date?

    var isPaused: Bool { runningSince == nil }

    func worked(at now: Date) -> TimeInterval {
        banked + (runningSince.map { max(0, now.timeIntervalSince($0)) } ?? 0)
    }

    /// Seconds left. Negative when over time, nil when there is no limit.
    func left(at now: Date) -> TimeInterval? { length.map { $0 - worked(at: now) } }

    func isOver(at now: Date) -> Bool { (left(at: now) ?? 1) <= 0 }

    mutating func pause(at now: Date) {
        banked = worked(at: now)
        runningSince = nil
    }

    mutating func resume(at now: Date) {
        if isPaused { runningSince = now }
    }

    /// Adds time from now when the session is already over, otherwise to what is left.
    mutating func extend(by seconds: TimeInterval, at now: Date) {
        guard let length else { return }
        self.length = max(length, worked(at: now)) + seconds
    }

    func clock(at now: Date) -> String {
        guard let left = left(at: now) else { return Self.format(worked(at: now)) }
        return left > 0 ? Self.format(left.rounded(.up)) : "+" + Self.format(-left)
    }

    static func format(_ seconds: TimeInterval) -> String {
        let s = Int(seconds)
        return s >= 3600
            ? String(format: "%d:%02d:%02d", s / 3600, s % 3600 / 60, s % 60)
            : String(format: "%02d:%02d", s / 60, s % 60)
    }
}

// MARK: - Themes

enum Theme: String, CaseIterable, Identifiable {
    case aurora, ocean, mint, gold, mono

    var id: String { rawValue }
    var name: String { rawValue.capitalized }

    /// Bright colors for a dark menu bar, deep ones for a light menu bar. The middle color also makes the glow.
    /// The first and last colors match, so the gradient can slide without a seam.
    func colors(dark: Bool) -> [UInt32] {
        switch self {
        case .aurora: dark ? [0x7DE2FC, 0xB9A5FF, 0xFF9AD5, 0x7DE2FC] : [0x0B5CB8, 0x6A32C9, 0xB01E69, 0x0B5CB8]
        case .ocean: dark ? [0x6FE7F5, 0x5CB8FF, 0x9CC2FF, 0x6FE7F5] : [0x00667A, 0x0A58B5, 0x3547B8, 0x00667A]
        case .mint: dark ? [0xB8F28A, 0x4FE3A5, 0x6FEBD8, 0xB8F28A] : [0x3F6B00, 0x006B45, 0x006663, 0x3F6B00]
        case .gold: dark ? [0xFFF0B3, 0xFFD54A, 0xFFE58A, 0xFFF0B3] : [0x7A5600, 0x855000, 0x6B5A00, 0x7A5600]
        case .mono: dark ? [0xFFFFFF, 0xC9D1D9, 0xFFFFFF] : [0x1F2328, 0x4B535D, 0x1F2328]
        }
    }

    /// Shown in every theme once the time is up.
    static func overtime(dark: Bool) -> [UInt32] {
        dark ? [0xFF8A5C, 0xFF6B7A, 0xFF8A5C] : [0xB3261E, 0xA81543, 0xB3261E]
    }
}

// MARK: - Store

final class Store: ObservableObject {
    @Published var session: Session? { didSet { save() } }
    @Published var theme = Theme.aurora { didSet { if saves { UserDefaults.standard.set(theme.rawValue, forKey: "theme") } } }
    @Published var now = Date()
    private let key = "session"
    private let saves: Bool

    init() {
        saves = true
        if let data = UserDefaults.standard.data(forKey: key) {
            session = try? JSONDecoder().decode(Session.self, from: data)
        }
        if let saved = UserDefaults.standard.string(forKey: "theme").flatMap(Theme.init) { theme = saved }
    }

    /// For checks: never touches the saved session.
    init(preview: Session?) {
        saves = false
        session = preview
    }

    private func save() {
        guard saves else { return }
        if let session, let data = try? JSONEncoder().encode(session) {
            UserDefaults.standard.set(data, forKey: key)
        } else {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }
}

// MARK: - Glowing text

enum Glow {
    static let maxTaskLength = 28

    static func title(for session: Session?, at now: Date) -> String {
        guard let session else { return "✦ Set your focus" }
        var task = session.task
        if task.count > maxTaskLength { task = task.prefix(maxTaskLength - 1).trimmingCharacters(in: .whitespaces) + "…" }
        let mark = session.isPaused ? "⏸" : "✦"
        return "\(mark) \(task)  \(session.clock(at: now))"
    }

    static func color(_ hex: UInt32) -> CGColor {
        CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
    }

    static func image(for session: Session?, at now: Date, theme: Theme, dark: Bool) -> NSImage {
        let font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .semibold)
        let over = session?.isOver(at: now) ?? false
        let calm = session?.isPaused ?? true
        let colors = (over ? Theme.overtime(dark: dark) : theme.colors(dark: dark)).map(color)
        let text = title(for: session, at: now)
        func line(_ color: NSColor) -> CTLine {
            CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color]))
        }
        let width = ceil(CTLineGetTypographicBounds(line(.black), nil, nil, nil))
        let inset: CGFloat = 6
        let size = NSSize(width: width + inset * 2, height: 22)
        // One slow slide of the gradient every 40 seconds.
        let phase = CGFloat(now.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 40) / 40)

        let image = NSImage(size: size, flipped: false) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            let origin = CGPoint(x: inset, y: (rect.height - font.capHeight) / 2)
            if !calm {
                ctx.saveGState()
                ctx.setShadow(offset: .zero, blur: dark ? 7 : 4, color: colors[1].copy(alpha: dark ? 0.95 : 0.45))
                ctx.textPosition = origin
                CTLineDraw(line(NSColor(cgColor: colors[1]) ?? .white), ctx)
                ctx.restoreGState()
            }
            ctx.saveGState()
            ctx.setAlpha(calm && session != nil ? 0.65 : 1)
            ctx.beginTransparencyLayer(auxiliaryInfo: nil)
            ctx.textPosition = origin
            CTLineDraw(line(.black), ctx)
            ctx.setBlendMode(.sourceIn)
            let space = CGColorSpace(name: CGColorSpace.sRGB)
            if let gradient = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: nil) {
                for step in [-1, 0] as [CGFloat] {
                    let x = (step + phase) * rect.width
                    ctx.saveGState()
                    ctx.clip(to: CGRect(x: x, y: 0, width: rect.width, height: rect.height))
                    // sourceIn also clears what it does not cover, so each half is clipped to its own area.
                    ctx.drawLinearGradient(gradient, start: CGPoint(x: x, y: 0), end: CGPoint(x: x + rect.width, y: 0), options: [])
                    ctx.restoreGState()
                }
            }
            ctx.endTransparencyLayer()
            ctx.restoreGState()
            return true
        }
        image.isTemplate = false
        image.accessibilityDescription = text
        return image
    }
}

// MARK: - Panel

struct Panel: View {
    @ObservedObject var store: Store
    var refresh: () -> Void
    var close: () -> Void
    @Environment(\.colorScheme) private var scheme
    @State private var task = ""
    @State private var minutes = 25
    @State private var openAtLogin = SMAppService.mainApp.status == .enabled
    @FocusState private var typing: Bool

    private let choices = [15, 25, 50, 90, 0]
    private var trimmed: String { task.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let session = store.session { current(session) ; Divider() }

            Text(store.session == nil ? "What are you working on?" : "Switch to something else").font(.headline)
            TextField("Fix the login screen", text: $task)
                .textFieldStyle(.roundedBorder).font(.title3).focused($typing).onSubmit(start)
            Picker("Time", selection: $minutes) {
                ForEach(choices, id: \.self) { Text($0 == 0 ? "No limit" : "\($0) min").tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden()
            Button(action: start) { Text("Start").frame(maxWidth: .infinity) }
                .controlSize(.large).buttonStyle(.borderedProminent).disabled(trimmed.isEmpty)

            Divider()
            themes
            HStack {
                Toggle("Open at login", isOn: $openAtLogin).toggleStyle(.checkbox)
                    .onChange(of: openAtLogin) { _, on in
                        try? on ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
                        openAtLogin = SMAppService.mainApp.status == .enabled
                    }
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
            }
            .font(.callout)
        }
        .padding(18).frame(width: 384)
        .onAppear { typing = store.session == nil }
    }

    private var themes: some View {
        HStack(spacing: 8) {
            Text("Theme")
            Spacer()
            Text(store.theme.name).foregroundStyle(.secondary)
            ForEach(Theme.allCases) { theme in
                Button { store.theme = theme; refresh() } label: {
                    Circle()
                        .fill(LinearGradient(colors: theme.colors(dark: scheme == .dark).map { Color(cgColor: Glow.color($0)) }.dropLast(),
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 20, height: 20)
                        .padding(3)
                        .overlay(Circle().strokeBorder(.primary, lineWidth: store.theme == theme ? 2 : 0))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain).help(theme.name)
                .accessibilityLabel("\(theme.name) theme").accessibilityAddTraits(store.theme == theme ? .isSelected : [])
            }
        }
        .font(.callout)
    }

    private func current(_ session: Session) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(session.task).font(.title3.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
            Text(status(session)).foregroundStyle(.secondary).monospacedDigit()
            HStack {
                Button(session.isPaused ? "Resume" : "Pause") {
                    if session.isPaused { store.session?.resume(at: Date()) } else { store.session?.pause(at: Date()) }
                }
                if session.length != nil { Button("+5 min") { store.session?.extend(by: 300, at: Date()) } }
                Spacer()
                Button("Done") { store.session = nil; close() }
            }
        }
    }

    private func status(_ session: Session) -> String {
        let clock = session.clock(at: store.now)
        if session.length == nil { return "\(clock) so far" + (session.isPaused ? ", paused" : "") }
        if session.isOver(at: store.now) { return "Time's up, \(clock) over" }
        return "\(clock) left" + (session.isPaused ? ", paused" : "")
    }

    private func start() {
        guard !trimmed.isEmpty else { return }
        store.session = Session(task: trimmed, length: minutes == 0 ? nil : Double(minutes) * 60, runningSince: Date())
        task = ""
        close()
    }
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let store = Store()
    private var item: NSStatusItem!
    private let popover = NSPopover()
    private var timer: Timer?
    private var wasOver = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.autosaveName = "FocusGlow"
        item.button?.target = self
        item.button?.action = #selector(toggle)
        popover.behavior = .transient
        popover.delegate = self
        wasOver = store.session?.isOver(at: Date()) ?? false
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
        timer.tolerance = 0.1
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        tick()
    }

    private func tick() {
        let now = Date()
        store.now = now
        let over = store.session?.isOver(at: now) ?? false
        if over && !wasOver { NSSound(named: "Glass")?.play() }
        wasOver = over
        guard let button = item.button else { return }
        let dark = button.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        button.image = Glow.image(for: store.session, at: now, theme: store.theme, dark: dark)
        button.toolTip = store.session?.task ?? "Click to set what you are working on"
    }

    @objc private func toggle() {
        guard let button = item.button else { return }
        if popover.isShown { popover.performClose(nil); return }
        let host = NSHostingController(rootView: Panel(store: store, refresh: { [weak self] in self?.tick() }) { [weak self] in
            self?.popover.performClose(nil)
            self?.tick()
        })
        // Without this, the popover shrinks its content to a default size whenever it lays out again.
        host.sizingOptions = .preferredContentSize
        popover.contentViewController = host
        // Keep the text's width while the panel is open, so pausing does not make macOS move the panel.
        item.length = button.image?.size.width ?? button.frame.width
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        if let window = popover.contentViewController?.view.window {
            // When the text sits left of the notch, macOS can place the panel too low. Move it up under the menu bar.
            if let top = (window.screen ?? NSScreen.main)?.visibleFrame.maxY, window.frame.maxY < top - 14 {
                window.setFrameOrigin(NSPoint(x: window.frame.minX, y: top - 14 - window.frame.height))
            }
            window.makeKey()
        }
    }

    func popoverDidClose(_ notification: Notification) {
        item.length = NSStatusItem.variableLength
    }
}

// MARK: - Checks: `FocusGlow --check <folder>` tests the timer and saves pictures of the text and panel.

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

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
if let i = CommandLine.arguments.firstIndex(of: "--check"), CommandLine.arguments.count > i + 1 {
    runChecks(folder: CommandLine.arguments[i + 1])
} else {
    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}
