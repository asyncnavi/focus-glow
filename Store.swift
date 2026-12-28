import Foundation

final class Store: ObservableObject {
    static let maxPlan = 7
    /// Shorter runs are treated as misclicks and left out of the log.
    static let shortestLogged: TimeInterval = 10

    @Published var session: Session? { didSet { save(session, "session") } }
    @Published private(set) var plan: [PlanItem] = [] { didSet { save(plan, "plan") } }
    /// Soonest first.
    @Published private(set) var reminders: [Reminder] = [] { didSet { save(reminders, "reminders") } }
    @Published private(set) var log: [LogEntry] = [] { didSet { saveLog() } }
    @Published var theme = Theme.aurora { didSet { if saves { UserDefaults.standard.set(theme.rawValue, forKey: "theme") } } }
    /// The id of the screen you chose for the island, or nil if you have not chosen one.
    @Published var screen: String? { didSet { if saves { UserDefaults.standard.set(screen, forKey: "screen") } } }
    /// The connected screens.
    @Published var displays: [Display] = []
    @Published var now = Date()

    private let saves: Bool
    private let logFile: URL?
    private var loading = true

    init() {
        saves = true
        let folder = URL.applicationSupportDirectory.appending(path: "Focus Glow")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        logFile = folder.appending(path: "log.json")
        session = Self.load("session")
        plan = Self.load("plan") ?? []
        reminders = Self.load("reminders") ?? []
        if let saved = UserDefaults.standard.string(forKey: "theme").flatMap(Theme.init) { theme = saved }
        screen = UserDefaults.standard.string(forKey: "screen")
        readLog()
        loading = false
    }

    /// For checks: never touches what you have saved.
    init(preview: Session?, logFile: URL? = nil) {
        saves = false
        self.logFile = logFile
        session = preview
        readLog()
        loading = false
    }

    // MARK: Plan

    func add(_ task: String, minutes: Int) {
        guard plan.count < Self.maxPlan else { return }
        plan.append(PlanItem(task: task, minutes: minutes))
    }

    func remove(_ item: PlanItem) { plan.removeAll { $0.id == item.id } }

    /// Five minutes at a time. Going up from "no limit" starts at 15.
    func change(_ item: PlanItem, by minutes: Int) {
        guard let i = plan.firstIndex(where: { $0.id == item.id }) else { return }
        plan[i].minutes = plan[i].minutes == 0 ? 15 : max(5, plan[i].minutes + minutes)
    }

    /// When the plan and the current task will be done, or nil if something has no limit.
    func planEnd(at now: Date) -> Date? {
        guard !plan.contains(where: { $0.minutes == 0 }), session == nil || session?.length != nil else { return nil }
        return now.addingTimeInterval(Double(plan.map(\.minutes).reduce(0, +)) * 60 + max(0, session?.left(at: now) ?? 0))
    }

    // MARK: Working

    func start(_ item: PlanItem, at now: Date) {
        remove(item)
        start(item.task, minutes: item.minutes, at: now)
    }

    /// Starts a task. An unfinished current task goes back to the top of the plan with the time it had left.
    func start(_ task: String, minutes: Int, at now: Date) {
        if let current = session {
            record(current, finished: false, at: now)
            let left = current.left(at: now).map { max(5, Int(($0 / 60).rounded(.up))) } ?? 0
            plan.insert(PlanItem(task: current.task, minutes: left), at: 0)
        }
        session = Session(task: task, length: minutes == 0 ? nil : Double(minutes) * 60, runningSince: now)
    }

    func finish(at now: Date) {
        guard let current = session else { return }
        record(current, finished: true, at: now)
        session = nil
    }

    // MARK: Reminders

    func remind(_ task: String, at due: Date) {
        reminders = (reminders + [Reminder(task: task, due: due)]).sorted { $0.due < $1.due }
    }

    func remove(_ reminder: Reminder) { reminders.removeAll { $0.id == reminder.id } }

    /// Also finds reminders that came due while the Mac was asleep or the app was closed.
    func dueReminder(at now: Date) -> Reminder? { reminders.first { $0.due <= now } }

    func snooze(_ reminder: Reminder, minutes: Int, at now: Date) {
        remove(reminder)
        remind(reminder.task, at: now.addingTimeInterval(Double(minutes) * 60))
    }

    func start(_ reminder: Reminder, at now: Date) {
        remove(reminder)
        start(reminder.task, minutes: 25, at: now)
    }

    func addToPlan(_ reminder: Reminder) {
        guard plan.count < Self.maxPlan else { return }
        remove(reminder)
        add(reminder.task, minutes: 25)
    }

    // MARK: Log

    private func record(_ session: Session, finished: Bool, at now: Date) {
        let worked = session.worked(at: now)
        guard worked >= Self.shortestLogged else { return }
        log.append(LogEntry(task: session.task, end: now, worked: worked, finished: finished))
    }

    /// Totals per task for one day, in the order you first worked on them. Today includes the current task.
    func lines(on day: Date, at now: Date) -> [LogLine] {
        let calendar = Calendar.current
        var entries = log.filter { calendar.isDate($0.end, inSameDayAs: day) }
        if let session, calendar.isDate(now, inSameDayAs: day) {
            entries.append(LogEntry(task: session.task, end: now, worked: session.worked(at: now), finished: false))
        }
        var lines: [LogLine] = []
        for entry in entries {
            if let i = lines.firstIndex(where: { $0.task == entry.task }) {
                lines[i].worked += entry.worked
                lines[i].finished = entry.finished
            } else {
                lines.append(LogLine(task: entry.task, worked: entry.worked, finished: entry.finished))
            }
        }
        return lines
    }

    // MARK: Saving

    private static func load<T: Decodable>(_ key: String) -> T? {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }

    private func save<T: Encodable>(_ value: T?, _ key: String) {
        guard saves, !loading else { return }
        if let value, let data = try? JSONEncoder().encode(value) {
            UserDefaults.standard.set(data, forKey: key)
        } else {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    private func readLog() {
        guard let logFile, let data = try? Data(contentsOf: logFile) else { return }
        do {
            log = try JSONDecoder().decode([LogEntry].self, from: data)
        } catch {
            // Keep an unreadable log instead of writing over it.
            let name = "log-unreadable-\(Int(Date().timeIntervalSince1970)).json"
            try? FileManager.default.moveItem(at: logFile, to: logFile.deletingLastPathComponent().appending(path: name))
        }
    }

    private func saveLog() {
        guard !loading, let logFile, let data = try? JSONEncoder().encode(log) else { return }
        try? data.write(to: logFile, options: .atomic)
    }
}
