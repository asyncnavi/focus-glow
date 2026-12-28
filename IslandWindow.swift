import SwiftUI

/// Lets the island sit on top of the menu bar, where macOS would normally move it down.
private final class IslandWindow: NSPanel {
    override var canBecomeKey: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

final class IslandController {
    let model = IslandModel()
    let dialog: DialogController
    private let store: Store
    private let window: IslandWindow
    private var monitors: [Any] = []
    /// The "time's up" card closes by itself after this time, unless the pointer is on it.
    private var holdUntil = Date.distantPast
    private var wasOver: Bool
    /// Frame of the display the island is on.
    private var placedOn = NSRect.zero
    /// The reminder that is ringing, when it last rang and how often.
    private var ring: (id: UUID, last: Date, count: Int)?

    init(store: Store) {
        self.store = store
        dialog = DialogController(store: store)
        wasOver = store.session?.isOver(at: Date()) ?? false
        window = IslandWindow(contentRect: NSRect(origin: .zero, size: IslandModel.window), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.level = .statusBar
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = false
        window.hidesOnDeactivate = false
        window.isMovable = false
        window.ignoresMouseEvents = true
        window.appearance = NSAppearance(named: .darkAqua)
        let host = ClickThroughHost(rootView: IslandView(store: store, island: model, click: { [weak self] in self?.toggle() }))
        host.sizingOptions = []
        host.safeAreaRegions = []
        window.contentView = host
        dialog.refresh = { [weak self] in self?.tick() }

        place()
        tick()
        window.orderFrontRegardless()
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in self?.place() }

        let events: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
        if let m = NSEvent.addGlobalMonitorForEvents(matching: events, handler: { [weak self] _ in self?.pointerMoved() }) { monitors.append(m) }
        if let m = NSEvent.addLocalMonitorForEvents(matching: events, handler: { [weak self] in self?.pointerMoved(); return $0 }) { monitors.append(m) }
    }

    /// The display the pointer is on. Counts the very top row of pixels, where `contains` says no.
    static func display(at point: NSPoint, in frames: [NSRect]) -> Int? {
        frames.firstIndex { NSMouseInRect(point, $0, false) }
    }

    /// Moves the island to the display you are on. Between displays it stays where it is.
    private func follow() {
        let screens = NSScreen.screens
        guard let i = Self.display(at: NSEvent.mouseLocation, in: screens.map(\.frame)), screens[i].frame != placedOn else { return }
        place()
    }

    /// Puts the island at the top of the display the pointer is on.
    private func place() {
        let screens = NSScreen.screens
        guard let screen = Self.display(at: NSEvent.mouseLocation, in: screens.map(\.frame)).map({ screens[$0] }) ?? screens.first else { return }
        placedOn = screen.frame
        let bar = max(24, screen.frame.maxY - screen.visibleFrame.maxY)
        var middle = screen.frame.midX
        if let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            model.notch = CGSize(width: right.minX - left.maxX, height: max(bar, screen.safeAreaInsets.top))
            middle = (left.maxX + right.minX) / 2
        } else {
            model.notch = CGSize(width: 0, height: bar)
        }
        let size = IslandModel.window
        window.setFrame(NSRect(x: middle - size.width / 2, y: screen.frame.maxY - size.height, width: size.width, height: size.height), display: true)
    }

    private func toggle() {
        if dialog.page == .panel { dialog.close() } else { dialog.show(.panel) }
    }

    // MARK: Every second

    func tick() {
        let now = Date()
        store.now = now
        let width = Glow.image(for: store.session, at: now, theme: store.theme, dark: true).size.width
        if abs(width - model.textWidth) > 0.5 { model.textWidth = width }

        let over = store.session?.isOver(at: now) ?? false
        if over && !wasOver {
            NSSound(named: "Glass")?.play()
            if dialog.page == nil {
                holdUntil = now.addingTimeInterval(15)
                dialog.show(.card)
            }
        }
        wasOver = over

        if let due = store.dueReminder(at: now) {
            remind(due, at: now)
        } else if dialog.page == .alert {
            dialog.close()
        }
        if dialog.page == .card && now > holdUntil && !dialog.containsPointer { dialog.close() }
        // Once a second, so the island does not jump when the pointer only passes through.
        follow()
        pointerMoved()
    }

    /// Rings when due, then once a minute, five times in all. The reminder stays on screen until you answer it.
    private func remind(_ due: Reminder, at now: Date) {
        if ring?.id != due.id { ring = (due.id, .distantPast, 0) }
        if let current = ring, current.count < 5, now.timeIntervalSince(current.last) >= 60 {
            NSSound(named: "Hero")?.play()
            ring = (due.id, now, current.count + 1)
        }
        // An open panel shows it at the top instead, so what you are typing is not lost.
        if dialog.page != .panel { dialog.show(.alert) }
    }

    // MARK: Pointer

    /// Clicks beside the island go to whatever is behind it.
    private func pointerMoved() {
        let point = NSEvent.mouseLocation
        let island = model.rect
        let frame = NSRect(x: window.frame.minX + island.minX, y: window.frame.maxY - island.maxY, width: island.width, height: island.maxY + 1)
        let inside = frame.contains(point)
        if window.ignoresMouseEvents == inside { window.ignoresMouseEvents = !inside }

        let onBar = point.y >= window.frame.maxY - model.notch.height && window.screen?.frame.contains(NSPoint(x: point.x, y: point.y - 1)) == true
        if onBar && point.x < frame.minX {
            if !model.tucked { model.tucked = true }
        } else if !onBar && model.tucked {
            model.tucked = false
        }
    }
}
