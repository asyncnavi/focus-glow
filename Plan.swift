import Foundation

/// A task you intend to do. Zero minutes means no limit.
struct PlanItem: Codable, Equatable, Identifiable {
    var id = UUID()
    var task: String
    var minutes: Int
}

/// Time spent on a task in one go.
struct LogEntry: Codable, Equatable, Identifiable {
    var id = UUID()
    var task: String
    var end: Date
    var worked: TimeInterval
    /// False when you switched away before marking the task done.
    var finished: Bool
}

/// One task's total for a day.
struct LogLine: Equatable, Identifiable {
    var id: String { task }
    var task: String
    var worked: TimeInterval
    var finished: Bool
}

/// "1h 20m", "35m" or "<1m".
func spell(_ seconds: TimeInterval) -> String {
    let m = Int((seconds / 60).rounded())
    if m < 1 { return "<1m" }
    if m < 60 { return "\(m)m" }
    return m % 60 == 0 ? "\(m / 60)h" : "\(m / 60)h \(m % 60)m"
}
