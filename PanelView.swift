import ServiceManagement
import SwiftUI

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
