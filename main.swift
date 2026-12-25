// Focus Glow: shows what you are working on, with a timer, as glowing text in the menu bar.
import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let store = Store()
    private var item: NSStatusItem!
    private let popover = NSPopover()
    private var timer: Timer?
    private var wasOver = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        // With no window open, macOS may otherwise quit the app to save memory.
        ProcessInfo.processInfo.disableAutomaticTermination("Shows the current task in the menu bar")
        ProcessInfo.processInfo.disableSuddenTermination()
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
        guard let window = popover.contentViewController?.view.window else { return }
        pin()
        window.makeKey()
        // The panel changes height with the plan and the log, and macOS places it again each time.
        for name in [NSWindow.didResizeNotification, NSWindow.didMoveNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(pin), name: name, object: window)
        }
    }

    /// Keeps the panel right under the menu bar. When the text sits left of the notch, macOS can place it too low.
    @objc private func pin() {
        guard let window = popover.contentViewController?.view.window,
              let top = (window.screen ?? NSScreen.main)?.visibleFrame.maxY.advanced(by: -14),
              abs(window.frame.maxY - top) > 1 else { return }
        window.setFrameOrigin(NSPoint(x: window.frame.minX, y: top - window.frame.height))
    }

    func popoverDidClose(_ notification: Notification) {
        item.length = NSStatusItem.variableLength
        for name in [NSWindow.didResizeNotification, NSWindow.didMoveNotification] {
            NotificationCenter.default.removeObserver(self, name: name, object: nil)
        }
    }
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
