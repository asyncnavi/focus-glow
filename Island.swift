import SwiftUI

/// What the island shows and how big it is.
final class IslandModel: ObservableObject {
    enum Mode: Equatable { case compact, card, alert, panel }

    @Published var mode = Mode.compact
    /// True while the pointer is on the app menus: the text shrinks to an icon so it does not cover them.
    @Published var tucked = false
    @Published var contentHeight: CGFloat = 120
    /// Width of the compact text, set on every tick.
    @Published var textWidth: CGFloat = 140
    /// Size of the camera notch. The width is 0 on a display without one.
    @Published var notch = CGSize(width: 185, height: 33)

    static let window = CGSize(width: 760, height: 900)
    static let ringWidth: CGFloat = 36
    static let width: CGFloat = 400
    /// Space above the island, so all four round corners show.
    static let gap: CGFloat = 4

    /// Reaches just below the notch.
    var barHeight: CGFloat { notch.height + 1 - Self.gap }
    var radius: CGFloat { mode == .compact ? barHeight / 2 : 34 }

    /// The island's place in its window, measured from the top left.
    var rect: CGRect {
        let middle = Self.window.width / 2
        if mode == .compact {
            let left = tucked ? 36 : textWidth + 16
            return CGRect(x: middle - notch.width / 2 - left, y: Self.gap, width: left + notch.width + Self.ringWidth, height: barHeight)
        }
        return CGRect(x: middle - Self.width / 2, y: Self.gap, width: Self.width, height: min(barHeight + contentHeight, Self.window.height - 40))
    }
}

struct IslandView: View {
    @ObservedObject var store: Store
    @ObservedObject var island: IslandModel
    var refresh: () -> Void
    var openPanel: () -> Void = {}
    var tab = Panel.Tab.focus
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var colors: [Color] {
        let over = store.session?.isOver(at: store.now) ?? false
        return (over ? Theme.overtime(dark: true) : store.theme.colors(dark: true)).map { Color(cgColor: Glow.color($0)) }
    }

    /// Smooth while open. A reminder nobody answers can stay for hours, so it calms down after 30 seconds.
    private var flowing: Bool {
        guard island.mode == .alert, let due = store.dueReminder(at: store.now) else { return island.mode != .compact }
        return store.now.timeIntervalSince(due.due) < 30
    }

    var body: some View {
        let rect = island.rect
        let open = island.mode != .compact
        let shape = RoundedRectangle(cornerRadius: island.radius, style: .continuous)
        ZStack(alignment: .top) {
            SiriGradient(shape: shape, flowing: flowing, now: store.now, still: reduceMotion)
            // The old content leaves at once. The new content appears while the shape is still growing.
            Group {
                if open {
                    expanded.transition(.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.2).delay(0.12)), removal: .opacity.animation(.easeOut(duration: 0.08))))
                } else {
                    compact.transition(.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.2).delay(0.15)), removal: .opacity.animation(.easeOut(duration: 0.08))))
                }
            }
        }
        .frame(width: rect.width, height: rect.height, alignment: .top)
        .clipShape(shape)
        .offset(x: rect.minX, y: rect.minY)
        .frame(width: IslandModel.window.width, height: IslandModel.window.height, alignment: .topLeading)
        .animation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.36, dampingFraction: 0.86), value: rect)
        .environment(\.colorScheme, .dark)
        .ignoresSafeArea()
    }

    // MARK: Compact

    private var compact: some View {
        HStack(spacing: 0) {
            Group {
                if island.tucked {
                    Text("✦").font(.system(size: 13, weight: .semibold)).foregroundStyle(colors[1])
                } else {
                    Image(nsImage: Glow.image(for: store.session, at: store.now, theme: store.theme, dark: true)).fixedSize()
                }
            }
            .frame(maxWidth: .infinity).padding(.leading, 4)
            Color.clear.frame(width: island.notch.width)
            ring.frame(width: IslandModel.ringWidth)
        }
        .frame(height: island.barHeight)
        .contentShape(Rectangle())
        .onTapGesture { openPanel() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Glow.title(for: store.session, at: store.now))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { openPanel() }
    }

    @ViewBuilder private var ring: some View {
        if let session = store.session, let length = session.length {
            let left = max(0, min(1, (session.left(at: store.now) ?? 0) / length))
            ZStack {
                Circle().stroke(.white.opacity(0.2), lineWidth: 2.5)
                Circle().trim(from: 0, to: left == 0 ? 1 : left).rotation(.degrees(-90))
                    .stroke(colors[1], style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
            }
            .frame(width: 14, height: 14)
        } else if !store.reminders.isEmpty {
            Image(systemName: "bell.fill").font(.system(size: 11)).foregroundStyle(colors[1])
        } else {
            Circle().fill(colors[1]).frame(width: 6, height: 6)
        }
    }

    // MARK: Expanded

    private var expanded: some View {
        VStack(spacing: 0) {
            // The strip beside the notch closes the island again.
            HStack {
                Spacer()
                if island.mode == .panel {
                    Image(systemName: "chevron.up").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary).padding(.trailing, 24)
                }
            }
            .frame(height: island.barHeight)
            .contentShape(Rectangle())
            .onTapGesture { if island.mode != .alert { island.mode = .compact } }
            .accessibilityElement(children: .ignore).accessibilityLabel("Close").accessibilityAddTraits(.isButton)
            .accessibilityAction { if island.mode != .alert { island.mode = .compact } }
            content(for: island.mode)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { if $0 > 0, abs($0 - island.contentHeight) > 0.5 { island.contentHeight = $0 } }
        }
    }

    /// What is below the notch. Also measured before the island opens, so it grows straight to the right size.
    func content(for mode: IslandModel.Mode) -> some View {
        Group {
            switch mode {
            case .panel: Panel(store: store, refresh: refresh, close: { island.mode = .compact }, tab: tab)
            case .alert:
                if let due = store.dueReminder(at: store.now) {
                    DueReminder(store: store, reminder: due, colors: colors, refresh: refresh).padding(18)
                }
            case .card, .compact: card.padding(18)
            }
        }
        .frame(width: IslandModel.width)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let session = store.session {
                GradientTitle(text: session.task, colors: colors)
                if let length = session.length {
                    ProgressView(value: max(0, min(1, session.worked(at: store.now) / length))).tint(colors[1])
                }
                SessionControls(store: store, session: session, refresh: refresh) { island.mode = store.plan.isEmpty ? .compact : .card }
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
        .contentShape(Rectangle())
        .onTapGesture { openPanel() }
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
