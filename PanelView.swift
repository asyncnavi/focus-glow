import ServiceManagement
import SwiftUI

struct Panel: View {
    enum Tab: String, CaseIterable { case focus = "Focus", reminders = "Reminders", log = "Log" }

    @ObservedObject var store: Store
    var refresh: () -> Void
    var close: () -> Void
    @State var tab = Tab.focus
    @Environment(\.colorScheme) private var scheme
    @State private var openAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let due = store.dueReminder(at: store.now) {
                DueReminder(store: store, reminder: due, colors: store.theme.colors(dark: true).map { Color(cgColor: Glow.color($0)) }, refresh: refresh)
                Divider()
            }
            Picker("View", selection: $tab) { ForEach(Tab.allCases, id: \.self) { Text($0.rawValue) } }
                .pickerStyle(.segmented).labelsHidden()
            switch tab {
            case .focus: FocusTab(store: store, refresh: refresh, close: close)
            case .reminders: RemindersTab(store: store)
            case .log: LogTab(store: store)
            }
            Divider()
            themes
            if store.displays.count > 1 { screens }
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
    }

    private var screens: some View {
        HStack {
            Text("Show on")
            Spacer()
            Picker("Show on", selection: Binding(get: { Display.pick(store.screen, from: store.displays)?.id }, set: { store.screen = $0; refresh() })) {
                ForEach(store.displays) { Text($0.name).tag(Optional($0.id)) }
            }
            .labelsHidden().fixedSize()
        }
        .font(.callout)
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
}

// MARK: - Focus

struct FocusTab: View {
    @ObservedObject var store: Store
    var refresh: () -> Void
    var close: () -> Void
    @State private var task = ""
    @State private var minutes = 25
    @FocusState private var typing: Bool

    private let choices = [15, 25, 50, 90, 0]
    private var trimmed: String { task.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var planFull: Bool { store.plan.count >= Store.maxPlan }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let session = store.session {
                current(session)
                Divider()
            } else if let next = store.plan.first {
                Button { store.start(next, at: Date()); done() } label: {
                    Label("Start next: \(next.task)", systemImage: "play.fill").lineLimit(1).frame(maxWidth: .infinity)
                }
                .controlSize(.large).buttonStyle(.borderedProminent)
            }
            if !store.plan.isEmpty { plan }
            newTask
        }
        .onAppear { typing = store.session == nil && store.plan.isEmpty }
    }

    private func current(_ session: Session) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(session.task).font(.title3.weight(.semibold)).lineLimit(2)
            // Stay open when there is a next task to start.
            SessionControls(store: store, session: session, refresh: refresh) { if store.plan.isEmpty { done() } }
        }
    }

    private var plan: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Plan").font(.headline)
                Spacer()
                Text(summary).font(.callout).foregroundStyle(.secondary).monospacedDigit()
            }
            ForEach(store.plan) { item in
                HStack(spacing: 8) {
                    icon("play.circle.fill", "Start \(item.task)") { store.start(item, at: Date()); done() }.font(.title3)
                    Text(item.task).lineLimit(1).truncationMode(.tail).help(item.task)
                    Spacer(minLength: 4)
                    icon("minus.circle", "5 minutes less") { store.change(item, by: -5) }.disabled(item.minutes <= 5)
                    Text(item.minutes == 0 ? "No limit" : spell(Double(item.minutes) * 60))
                        .monospacedDigit().frame(width: 56)
                    icon("plus.circle", "5 minutes more") { store.change(item, by: 5) }
                    icon("xmark", "Remove \(item.task)") { store.remove(item) }.font(.caption)
                }
            }
        }
    }

    private var newTask: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(store.session == nil && store.plan.isEmpty ? "What will you work on?" : "Add a task").font(.headline)
            TextField("Fix the login screen", text: $task)
                .textFieldStyle(.roundedBorder).font(.title3).focused($typing).onSubmit(add)
            Picker("Time", selection: $minutes) {
                ForEach(choices, id: \.self) { Text($0 == 0 ? "No limit" : "\($0) min").tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden()
            HStack {
                Button(action: add) { Text(planFull ? "Plan is full" : "Add to plan").frame(maxWidth: .infinity) }
                    .disabled(trimmed.isEmpty || planFull)
                Button { store.start(trimmed, minutes: minutes, at: Date()); done() } label: { Text("Start now").frame(maxWidth: .infinity) }
                    .keyboardShortcut(.return, modifiers: .command).disabled(trimmed.isEmpty)
            }
            .controlSize(.large)
        }
    }

    private var summary: String {
        let total = spell(Double(store.plan.map(\.minutes).reduce(0, +)) * 60)
        guard let end = store.planEnd(at: store.now) else { return "\(store.plan.count) to do" }
        return "\(total), done by \(end.formatted(date: .omitted, time: .shortened))"
    }

    private func icon(_ name: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: name).contentShape(Rectangle()) }
            .buttonStyle(.plain).help(label).accessibilityLabel(label)
    }

    private func add() {
        guard !trimmed.isEmpty, !planFull else { return }
        store.add(trimmed, minutes: minutes)
        task = ""
        typing = true
    }

    private func done() {
        task = ""
        close()
    }
}

/// The time left and the buttons for the current task.
struct SessionControls: View {
    @ObservedObject var store: Store
    var session: Session
    var refresh: () -> Void
    var finished: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(status(session)).foregroundStyle(.secondary).monospacedDigit()
            HStack {
                Button(session.isPaused ? "Resume" : "Pause") {
                    if session.isPaused { store.session?.resume(at: Date()) } else { store.session?.pause(at: Date()) }
                    refresh()
                }
                if session.length != nil {
                    Button("+5 min") { store.session?.extend(by: 300, at: Date()); refresh() }
                    Button("+15 min") { store.session?.extend(by: 900, at: Date()); refresh() }
                }
                Spacer()
                Button("Done") { store.finish(at: Date()); refresh(); finished() }
            }
        }
    }

    private func status(_ session: Session) -> String {
        let clock = session.clock(at: store.now)
        if session.length == nil { return "\(clock) so far" + (session.isPaused ? ", paused" : "") }
        if session.isOver(at: store.now) { return "Time's up, \(clock) over" }
        return "\(clock) left" + (session.isPaused ? ", paused" : "")
    }
}

// MARK: - Reminders

struct RemindersTab: View {
    @ObservedObject var store: Store
    @State private var task = ""
    @State private var time = Date().addingTimeInterval(3600)
    @FocusState private var typing: Bool

    private var trimmed: String { task.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var due: Date { Reminder.next(time, after: store.now) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Remind me to").font(.headline)
            TextField("Send the monthly report", text: $task)
                .textFieldStyle(.roundedBorder).font(.title3).focused($typing).onSubmit(add)
            HStack {
                DatePicker("Time", selection: $time, displayedComponents: .hourAndMinute).labelsHidden().fixedSize()
                Spacer()
                Button("In 30 min") { time = Date().addingTimeInterval(1800) }
                Button("In 1 hour") { time = Date().addingTimeInterval(3600) }
            }
            Button(action: add) { Text("Remind me \(Calendar.current.isDate(due, inSameDayAs: store.now) ? "at " : "")\(Reminder.label(due, at: store.now))").frame(maxWidth: .infinity) }
                .controlSize(.large).disabled(trimmed.isEmpty)
            if !store.reminders.isEmpty {
                let rows = VStack(spacing: 8) {
                    ForEach(store.reminders) { reminder in
                        HStack(spacing: 8) {
                            Image(systemName: "bell").foregroundStyle(.secondary)
                            Text(reminder.task).lineLimit(1).help(reminder.task)
                            Spacer(minLength: 4)
                            Text(Reminder.label(reminder.due, at: store.now)).foregroundStyle(.secondary).monospacedDigit().fixedSize()
                            Button { store.remove(reminder) } label: { Image(systemName: "xmark").font(.caption).contentShape(Rectangle()) }
                                .buttonStyle(.plain).accessibilityLabel("Remove \(reminder.task)")
                        }
                    }
                }
                Divider()
                if store.reminders.count > 8 { ScrollView { rows }.frame(height: 200) } else { rows }
            }
        }
        .onAppear { typing = true }
    }

    private func add() {
        guard !trimmed.isEmpty else { return }
        store.remind(trimmed, at: due)
        task = ""
        typing = true
    }
}

// MARK: - Log

struct LogTab: View {
    @ObservedObject var store: Store
    @State private var daysBack = 0
    @State private var copied = false

    private var day: Date { Calendar.current.date(byAdding: .day, value: -daysBack, to: store.now) ?? store.now }
    private var title: String {
        daysBack == 0 ? "Today" : daysBack == 1 ? "Yesterday" : day.formatted(.dateTime.weekday(.wide).day().month())
    }

    var body: some View {
        let lines = store.lines(on: day, at: store.now)
        let total = spell(lines.map(\.worked).reduce(0, +))
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button { daysBack += 1; copied = false } label: { Image(systemName: "chevron.left") }.accessibilityLabel("Previous day")
                Button { daysBack -= 1; copied = false } label: { Image(systemName: "chevron.right") }.accessibilityLabel("Next day").disabled(daysBack == 0)
                Text(title).font(.headline)
                Spacer()
                if !lines.isEmpty { Text(total).font(.headline).monospacedDigit() }
            }
            if lines.isEmpty {
                Text("Nothing logged. Tasks show up here once you start them.").foregroundStyle(.secondary)
            } else {
                let rows = VStack(spacing: 8) {
                    ForEach(lines) { line in
                        HStack {
                            Image(systemName: line.finished ? "checkmark.circle.fill" : "circle.dotted")
                                .foregroundStyle(line.finished ? .primary : .secondary)
                                .accessibilityLabel(line.finished ? "Done" : "Not finished")
                            Text(line.task).lineLimit(1).help(line.task)
                            Spacer()
                            Text(spell(line.worked)).monospacedDigit().foregroundStyle(.secondary)
                        }
                    }
                }
                if lines.count > 10 { ScrollView { rows }.frame(height: 250) } else { rows }
                Button(copied ? "Copied" : "Copy as text") {
                    let text = ["\(title): \(total)"] + lines.map { "- \($0.task): \(spell($0.worked))\($0.finished ? "" : " (not finished)")" }
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(text.joined(separator: "\n"), forType: .string)
                    copied = true
                }
            }
        }
    }
}
