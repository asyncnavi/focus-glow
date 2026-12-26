import SwiftUI

/// The dialog in the middle of the screen.
struct DialogView: View {
    enum Page: Equatable {
        /// Everything: tasks, reminders and the log.
        case panel
        /// The time is up.
        case card
        /// A reminder is due.
        case alert
    }

    static let width: CGFloat = 384

    @ObservedObject var store: Store
    var page: Page
    var refresh: () -> Void
    var openPanel: () -> Void
    var close: () -> Void
    var resized: (CGFloat) -> Void = { _ in }
    var tab = Panel.Tab.focus
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var colors: [Color] { store.colors }

    /// A reminder nobody answers can stay for hours, so its color calms down after 30 seconds.
    private var flowing: Bool {
        guard page == .alert, let due = store.dueReminder(at: store.now) else { return true }
        return store.now.timeIntervalSince(due.due) < 30
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        Group {
            switch page {
            case .panel: Panel(store: store, refresh: refresh, close: close, tab: tab)
            case .card: card.padding(20)
            case .alert:
                if let due = store.dueReminder(at: store.now) {
                    DueReminder(store: store, reminder: due, colors: colors, refresh: refresh).padding(20)
                }
            }
        }
        .frame(width: Self.width)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { resized($0) }
        // A due reminder has no close button: you answer it with one of its own.
        .overlay(alignment: .topTrailing) {
            if page != .alert && !(page == .panel && store.dueReminder(at: store.now) != nil) {
                Button(action: close) {
                    Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(.secondary)
                        .frame(width: 24, height: 24).background(.white.opacity(0.1), in: Circle()).contentShape(Circle())
                }
                .buttonStyle(.plain).accessibilityLabel("Close").padding(18)
            }
        }
        .background { FlowingGradient(shape: shape, flowing: flowing, now: store.now, still: reduceMotion) }
        .clipShape(shape)
        .environment(\.colorScheme, .dark)
        .ignoresSafeArea()
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let session = store.session {
                GradientTitle(text: session.task, colors: colors).padding(.trailing, 30)
                if let length = session.length {
                    ProgressView(value: max(0, min(1, session.worked(at: store.now) / length))).tint(colors[1])
                }
                SessionControls(store: store, session: session, refresh: refresh) { if store.plan.isEmpty { close() } }
            } else {
                GradientTitle(text: "What will you work on?", colors: colors)
                HStack {
                    if let next = store.plan.first {
                        Button { store.start(next, at: Date()); refresh() } label: { Label(next.task, systemImage: "play.fill").lineLimit(1) }
                    }
                    Button("Set a task") { openPanel() }
                }
            }
            if let next = store.reminders.first {
                Label("\(Reminder.label(next.due, at: store.now)): \(next.task)", systemImage: "bell")
                    .font(.callout).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Large text in the theme's colors.
struct GradientTitle: View {
    var text: String
    var colors: [Color]

    var body: some View {
        Text(text).font(.title2.weight(.semibold)).lineLimit(2)
            .foregroundStyle(LinearGradient(colors: colors.dropLast(), startPoint: .leading, endPoint: .trailing))
    }
}

/// A reminder whose time has come, with everything you can do about it.
struct DueReminder: View {
    @ObservedObject var store: Store
    var reminder: Reminder
    var colors: [Color]
    var refresh: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Reminder, \(Reminder.label(reminder.due, at: store.now))", systemImage: "bell.fill")
                .font(.callout).foregroundStyle(.secondary)
            GradientTitle(text: reminder.task, colors: colors)
            HStack {
                Button("Start now") { store.start(reminder, at: Date()); refresh() }.buttonStyle(.borderedProminent)
                Button("Add to plan") { store.addToPlan(reminder); refresh() }.disabled(store.plan.count >= Store.maxPlan)
                Spacer()
                Button("Done") { store.remove(reminder); refresh() }
            }
            HStack {
                Button("In 10 min") { store.snooze(reminder, minutes: 10, at: Date()); refresh() }
                Button("In 1 hour") { store.snooze(reminder, minutes: 60, at: Date()); refresh() }
                Spacer()
                Button("Copy to delegate") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString("Could you please take this one? \(reminder.task)", forType: .string)
                    store.remove(reminder)
                    refresh()
                }
                .help("Copies a message to paste to someone, and clears the reminder")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
