import SwiftUI

/// Buttons react to the first click, even while another app is active.
final class ClickThroughHost<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private final class DialogPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

/// Shows the dialog in the middle of the screen you are on. You can drag it.
final class DialogController {
    private let store: Store
    private let window: DialogPanel
    private(set) var page: DialogView.Page?
    var refresh: () -> Void = {}
    private var monitors: [Any] = []

    init(store: Store) {
        self.store = store
        window = DialogPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.level = .statusBar
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = true
        window.hidesOnDeactivate = false
        window.isMovableByWindowBackground = true
        window.becomesKeyOnlyIfNeeded = false
        window.appearance = NSAppearance(named: .darkAqua)
        window.animationBehavior = .none

        // A click in another app closes the panel. A due reminder stays until you answer it.
        if let m = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] _ in
            if self?.page == .panel { self?.close() }
        }) { monitors.append(m) }
        if let m = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { [weak self] event in
            guard let self, event.keyCode == 53, event.window === self.window, let page = self.page, page != .alert else { return event }
            self.close()
            return nil
        }) { monitors.append(m) }
    }

    var containsPointer: Bool { page != nil && window.frame.contains(NSEvent.mouseLocation) }

    /// Reminders and "time's up" leave the keyboard with the app you are typing in.
    func show(_ page: DialogView.Page) {
        guard self.page != page else { return }
        self.page = page
        let host = ClickThroughHost(rootView: DialogView(
            store: store, page: page,
            refresh: { [weak self] in self?.refresh() },
            openPanel: { [weak self] in self?.show(.panel) },
            close: { [weak self] in self?.close() },
            resized: { [weak self] in self?.resize(to: $0) }))
        host.safeAreaRegions = []
        // Measure first: without sizing options the view reports no height.
        let size = NSSize(width: DialogView.width, height: host.fittingSize.height)
        host.sizingOptions = []
        window.contentView = host
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        let area = screen?.visibleFrame ?? .zero
        window.setFrame(NSRect(x: (area.midX - size.width / 2).rounded(), y: (area.midY - size.height / 2).rounded(), width: size.width, height: size.height), display: true)
        window.alphaValue = 0
        if page == .panel { window.makeKeyAndOrderFront(nil) } else { window.orderFrontRegardless() }
        fade(to: 1)
    }

    func close() {
        guard page != nil else { return }
        page = nil
        fade(to: 0) { [weak self] in
            guard let self, self.page == nil else { return }
            self.window.orderOut(nil)
            self.window.contentView = nil
        }
    }

    private func fade(to alpha: CGFloat, then done: @escaping () -> Void = {}) {
        NSAnimationContext.runAnimationGroup({ $0.duration = 0.12; window.animator().alphaValue = alpha }, completionHandler: done)
    }

    /// The top edge stays in place while the content grows or shrinks.
    private func resize(to height: CGFloat) {
        guard page != nil, height > 0, abs(window.frame.height - height) > 0.5 else { return }
        var frame = window.frame
        frame.origin.y += frame.height - height
        frame.size.height = height
        window.setFrame(frame, display: true)
        window.invalidateShadow()
    }
}
