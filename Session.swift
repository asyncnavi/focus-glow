import Foundation

/// One piece of work. All times are computed from dates, so sleep and restarts do not break the timer.
struct Session: Codable, Equatable {
    var task: String
    /// Planned length in seconds, or nil to count up with no limit.
    var length: TimeInterval?
    /// Time worked before the current run started.
    var banked: TimeInterval = 0
    /// Start of the current run, or nil while paused.
    var runningSince: Date?

    var isPaused: Bool { runningSince == nil }

    func worked(at now: Date) -> TimeInterval {
        banked + (runningSince.map { max(0, now.timeIntervalSince($0)) } ?? 0)
    }

    /// Seconds left. Negative when over time, nil when there is no limit.
    func left(at now: Date) -> TimeInterval? { length.map { $0 - worked(at: now) } }

    func isOver(at now: Date) -> Bool { (left(at: now) ?? 1) <= 0 }

    mutating func pause(at now: Date) {
        banked = worked(at: now)
        runningSince = nil
    }

    mutating func resume(at now: Date) {
        if isPaused { runningSince = now }
    }

    /// Adds time from now when the session is already over, otherwise to what is left.
    mutating func extend(by seconds: TimeInterval, at now: Date) {
        guard let length else { return }
        self.length = max(length, worked(at: now)) + seconds
    }

    func clock(at now: Date) -> String {
        guard let left = left(at: now) else { return Self.format(worked(at: now)) }
        return left > 0 ? Self.format(left.rounded(.up)) : "+" + Self.format(-left)
    }

    static func format(_ seconds: TimeInterval) -> String {
        let s = Int(seconds)
        return s >= 3600
            ? String(format: "%d:%02d:%02d", s / 3600, s % 3600 / 60, s % 60)
            : String(format: "%02d:%02d", s / 60, s % 60)
    }
}
