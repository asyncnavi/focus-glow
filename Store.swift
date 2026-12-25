import Foundation

final class Store: ObservableObject {
    @Published var session: Session? { didSet { save() } }
    @Published var theme = Theme.aurora { didSet { if saves { UserDefaults.standard.set(theme.rawValue, forKey: "theme") } } }
    @Published var now = Date()
    private let key = "session"
    private let saves: Bool

    init() {
        saves = true
        if let data = UserDefaults.standard.data(forKey: key) {
            session = try? JSONDecoder().decode(Session.self, from: data)
        }
        if let saved = UserDefaults.standard.string(forKey: "theme").flatMap(Theme.init) { theme = saved }
    }

    /// For checks: never touches the saved session.
    init(preview: Session?) {
        saves = false
        session = preview
    }

    private func save() {
        guard saves else { return }
        if let session, let data = try? JSONEncoder().encode(session) {
            UserDefaults.standard.set(data, forKey: key)
        } else {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }
}
