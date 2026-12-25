// Focus Glow: shows what you are working on, with a timer, in an island around the notch. A click opens a dialog.
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let store = Store()
    private var island: IslandController?
    private var timer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // With no window open, macOS may otherwise quit the app to save memory.
        ProcessInfo.processInfo.disableAutomaticTermination("Shows the current task")
        ProcessInfo.processInfo.disableSuddenTermination()
        let island = IslandController(store: store)
        self.island = island
        let timer = Timer(timeInterval: 1, repeats: true) { _ in island.tick() }
        timer.tolerance = 0.1
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
if let i = CommandLine.arguments.firstIndex(of: "--check"), CommandLine.arguments.count > i + 1 {
    MainActor.assumeIsolated { runChecks(folder: CommandLine.arguments[i + 1]) }
} else {
    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}
