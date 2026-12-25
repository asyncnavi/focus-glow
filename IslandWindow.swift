import Combine
import SwiftUI

/// Buttons react to the first click, even while another app is active.
private final class IslandHost: NSHostingView<IslandView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Sits over the notch without taking over from the app you are in. It takes the keyboard only while the panel is open.
private final class IslandWindow: NSPanel {
    var wantsKeys = false
    var escape: () -> Void = {}
    override var canBecomeKey: Bool { wantsKeys }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
    override func cancelOperation(_ sender: Any?) { escape() }
}

final class IslandController {
    let model = IslandModel()
    private let store: Store
    private let window: IslandWindow
    private var monitors: [Any] = []
    private var watching: Set<AnyCancellable> = []
    private var hover: DispatchWorkItem?
    private var inside = false
    /// The card stays open until then without the pointer on it.
    private var holdUntil = Date.distantPast
    private var wasOver: Bool
    private var lastTask: String?
    /// The reminder that is ringing, when it last rang and how often.
    private var ring: (id: UUID, last: Date, count: Int)?

    init(store: Store) {
        self.store = store
        wasOver = store.session?.isOver(at: Date()) ?? false
        lastTask = store.session?.task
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
        window.escape = { [weak self] in self?.model.mode = .compact }
        let host = IslandHost(rootView: IslandView(store: store, island: model, refresh: { [weak self] in self?.tick() }))
        host.sizingOptions = []
        host.safeAreaRegions = []
        window.contentView = host

        place()
        tick()
        window.orderFrontRegardless()
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in self?.place() }
        model.$mode.removeDuplicates().dropFirst().receive(on: RunLoop.main).sink { [weak self] in self?.changed(to: $0) }.store(in: &watching)

        let events: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .leftMouseDown, .rightMouseDown]
        if let m = NSEvent.addGlobalMonitorForEvents(matching: events, handler: { [weak self] in self?.pointer(clicked: $0.type == .leftMouseDown || $0.type == .rightMouseDown) }) { monitors.append(m) }
        if let m = NSEvent.addLocalMonitorForEvents(matching: events, handler: { [weak self] in self?.pointer(clicked: false); return $0 }) { monitors.append(m) }
    }

    /// Uses the display with the notch, or the main one if there is none.
    private func place() {
        guard let screen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.screens.first else { return }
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

    // MARK: Every second

    func tick() {
        let now = Date()
        store.now = now
        let width = Glow.image(for: store.session, at: now, theme: store.theme, dark: true).size.width
        if abs(width - model.textWidth) > 0.5 { model.textWidth = width }

        let over = store.session?.isOver(at: now) ?? false
        if over && !wasOver {
            NSSound(named: "Glass")?.play()
            show(for: 15)
        } else if let task = store.session?.task, task != lastTask {
            show(for: 3)
        }
        wasOver = over
        lastTask = store.session?.task

        if let due = store.dueReminder(at: now) {
            remind(due, at: now)
        } else if model.mode == .alert {
            model.mode = .compact
        }
        pointer(clicked: false)
    }

    /// Opens the card by itself for a moment.
    private func show(for seconds: TimeInterval) {
        guard model.mode == .compact || model.mode == .card else { return }
        holdUntil = Date().addingTimeInterval(seconds)
        model.mode = .card
    }

    /// Rings when due, then once a minute, five times in all. The reminder stays on screen until you answer it.
    private func remind(_ due: Reminder, at now: Date) {
        if ring?.id != due.id { ring = (due.id, .distantPast, 0) }
        if let current = ring, current.count < 5, now.timeIntervalSince(current.last) >= 60 {
            NSSound(named: "Hero")?.play()
            ring = (due.id, now, current.count + 1)
        }
        // An open panel shows it at the top instead, so what you are typing is not lost.
        if model.mode != .panel { model.mode = .alert }
    }

    // MARK: Pointer

    /// Clicks outside the island go to whatever is behind it.
    private func pointer(clicked: Bool) {
        let point = NSEvent.mouseLocation
        let island = model.rect
        let frame = NSRect(x: window.frame.minX + island.minX, y: window.frame.maxY - island.maxY, width: island.width, height: island.height + 1)
        let isInside = frame.contains(point)
        window.ignoresMouseEvents = !isInside

        let onMenus = point.y >= window.frame.maxY - model.notch.height && point.x < frame.minX && window.screen?.frame.contains(NSPoint(x: point.x, y: point.y - 1)) == true
        if model.mode == .compact, onMenus != model.tucked, onMenus || !isInside && point.y < window.frame.maxY - model.notch.height { model.tucked = onMenus }

        if clicked && !isInside && model.mode == .panel { model.mode = .compact }
        if isInside != inside {
            inside = isInside
            hover?.cancel()
            let work = DispatchWorkItem { [weak self] in self?.settle() }
            hover = work
            DispatchQueue.main.asyncAfter(deadline: .now() + (isInside ? 0.25 : 0.35), execute: work)
        } else if !isInside && model.mode == .card && Date() > holdUntil && hover?.isCancelled != false {
            model.mode = .compact
        }
    }

    private func settle() {
        hover = nil
        if inside, model.mode == .compact { model.mode = .card }
        if !inside, model.mode == .card, Date() > holdUntil { model.mode = .compact }
    }

    private func changed(to mode: IslandModel.Mode) {
        model.tucked = false
        window.wantsKeys = mode == .panel
        if mode == .panel {
            window.makeKey()
        } else if window.isKeyWindow {
            // Gives the keyboard back to the app you were in.
            window.orderOut(nil)
            window.orderFrontRegardless()
        }
        pointer(clicked: false)
    }
}
