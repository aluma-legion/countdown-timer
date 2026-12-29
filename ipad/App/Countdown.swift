import Foundation

/// The countdown itself. While running it is only an end time, so being suspended can't cause drift.
struct Countdown: Codable, Equatable {
    static let hour: TimeInterval = 60 * 60

    var endAt: Date?
    var dialed: TimeInterval = 0    // what the dial shows while it isn't running
    var done = false
    var sound = true

    var running: Bool { endAt != nil }

    func left(at now: Date = .now) -> TimeInterval {
        endAt.map { min(Self.hour, max(0, $0.timeIntervalSince(now))) } ?? dialed
    }

    mutating func pause(at now: Date = .now) {
        guard running else { return }
        dialed = left(at: now)
        endAt = nil
    }

    mutating func resume(at now: Date = .now) {
        guard !running, dialed > 0 else { return }
        endAt = now + dialed
    }

    /// Ends the countdown if its time has come. Returns how late that is, or nil if it isn't time.
    mutating func finishIfDue(at now: Date = .now) -> TimeInterval? {
        guard let endAt, endAt <= now else { return nil }
        self.endAt = nil
        dialed = 0
        done = true
        return now.timeIntervalSince(endAt)
    }

    // MARK: Saving, as iPadOS may close a suspended app at any time

    static func load(from defaults: UserDefaults = .standard) -> Countdown {
        defaults.data(forKey: "countdown").flatMap { try? JSONDecoder().decode(Countdown.self, from: $0) } ?? Countdown()
    }

    func save(to defaults: UserDefaults = .standard) {
        defaults.set(try? JSONEncoder().encode(self), forKey: "countdown")
    }
}
