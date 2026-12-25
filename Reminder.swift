import Foundation

/// Something to pick up at a set time.
struct Reminder: Codable, Equatable, Identifiable {
    var id = UUID()
    var task: String
    var due: Date

    /// The next time the clock shows this hour and minute: later today, or tomorrow if it has passed.
    static func next(_ time: Date, after now: Date) -> Date {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: time)
        return Calendar.current.nextDate(after: now, matching: parts, matchingPolicy: .nextTime) ?? now
    }

    /// "4:30 PM", "tomorrow, 9:00 AM" or "yesterday, 5:00 PM".
    static func label(_ date: Date, at now: Date) -> String {
        let time = date.formatted(date: .omitted, time: .shortened)
        let calendar = Calendar.current
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? 0
        switch days {
        case 0: return time
        case 1: return "tomorrow, \(time)"
        case -1: return "yesterday, \(time)"
        default: return "\(date.formatted(.dateTime.day().month())), \(time)"
        }
    }
}
