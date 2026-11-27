import Foundation

/// Helpers for working with calendar days. A day is stored as "yyyy-MM-dd" in the user's time zone.
enum Day {
    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func key(_ date: Date) -> String { formatter.string(from: date) }
    static func date(from key: String) -> Date? { formatter.date(from: key) }
    static func start(_ date: Date) -> Date { Calendar.current.startOfDay(for: date) }
    static func adding(_ days: Int, to date: Date) -> Date {
        Calendar.current.date(byAdding: .day, value: days, to: date) ?? date.addingTimeInterval(Double(days) * 86_400)
    }

    /// Weekday numbers (1 = Sunday … 7 = Saturday) in the order the user's locale shows a week.
    static var orderedWeekdays: [Int] {
        let cal = Calendar.current
        return (0..<7).map { (cal.firstWeekday - 1 + $0) % 7 + 1 }
    }
}

struct Habit: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String = ""
    var emoji: String = "✅"
    /// The time of day the habit should be done by.
    var dueHour: Int = 21
    var dueMinute: Int = 0
    /// Calendar weekdays the habit is scheduled on (1 = Sunday … 7 = Saturday).
    var weekdays: Set<Int> = Set(1...7)
    /// Minutes before the deadline to send a heads-up. 0 = off.
    var remindBeforeMinutes: Int = 0
    /// After the deadline, remind again every N minutes until done. 0 = only once.
    var nagEveryMinutes: Int = 30
    var createdAt: Date = Date()
    /// Days the habit was completed, as "yyyy-MM-dd".
    var completions: Set<String> = []

    // MARK: Schedule

    func isScheduled(on date: Date) -> Bool {
        weekdays.contains(Calendar.current.component(.weekday, from: date))
    }

    func isDone(on date: Date) -> Bool {
        completions.contains(Day.key(date))
    }

    func due(on date: Date) -> Date {
        Calendar.current.date(bySettingHour: dueHour, minute: dueMinute, second: 0, of: date) ?? date
    }

    var dueTimeText: String {
        due(on: Date()).formatted(date: .omitted, time: .shortened)
    }

    var scheduleText: String {
        if weekdays.count == 7 { return "Every day" }
        if weekdays == Set(2...6) { return "Weekdays" }
        if weekdays == [1, 7] { return "Weekends" }
        let symbols = Calendar.current.shortWeekdaySymbols
        return Day.orderedWeekdays.filter { weekdays.contains($0) }.map { symbols[$0 - 1] }.joined(separator: ", ")
    }

    var reminderSummary: String {
        var parts: [String] = []
        if remindBeforeMinutes > 0 {
            parts.append("a heads-up \(Habit.durationText(minutes: remindBeforeMinutes)) before")
        }
        parts.append("a reminder at \(dueTimeText) if it isn't done")
        if nagEveryMinutes > 0 {
            parts.append("then every \(Habit.durationText(minutes: nagEveryMinutes)) until you check it off")
        }
        return "You'll get " + parts.joined(separator: ", ") + "."
    }

    static func durationText(minutes m: Int) -> String {
        if m == 60 { return "1 hour" }
        if m % 60 == 0 { return "\(m / 60) hours" }
        return "\(m) minutes"
    }

    // MARK: Stats

    /// The first day we have any record for: the day it was created, or an earlier back-filled day.
    var trackingStart: Date {
        let created = Day.start(createdAt)
        if let earliest = completions.compactMap(Day.date(from:)).min(), earliest < created {
            return Day.start(earliest)
        }
        return created
    }

    /// Consecutive scheduled days completed. Today only breaks the streak once the day is over.
    func currentStreak(asOf now: Date) -> Int {
        let start = trackingStart
        var day = Day.start(now)
        if isScheduled(on: day) && !isDone(on: day) { day = Day.adding(-1, to: day) }
        var count = 0
        var steps = 0
        while day >= start && steps < 4000 {
            steps += 1
            if isScheduled(on: day) {
                if isDone(on: day) { count += 1 } else { break }
            }
            day = Day.adding(-1, to: day)
        }
        return count
    }

    func bestStreak(asOf now: Date) -> Int {
        let today = Day.start(now)
        var day = trackingStart
        var best = 0
        var run = 0
        var steps = 0
        while day <= today && steps < 4000 {
            steps += 1
            if isScheduled(on: day) {
                if isDone(on: day) {
                    run += 1
                    best = max(best, run)
                } else if day < today {
                    run = 0
                }
            }
            day = Day.adding(1, to: day)
        }
        return best
    }

    /// Share of scheduled days completed over the last `days` days (today counts only once it's done).
    func completionRate(days: Int = 30, asOf now: Date) -> Double? {
        let today = Day.start(now)
        let start = trackingStart
        var scheduled = 0
        var done = 0
        for i in 0..<days {
            let day = Day.adding(-i, to: today)
            if day < start { break }
            guard isScheduled(on: day) else { continue }
            if isDone(on: day) {
                done += 1
                scheduled += 1
            } else if i > 0 {
                scheduled += 1
            }
        }
        return scheduled == 0 ? nil : Double(done) / Double(scheduled)
    }
}

// Decoding that tolerates missing keys, so older save files keep loading as the app grows.
extension Habit {
    enum CodingKeys: String, CodingKey {
        case id, name, emoji, dueHour, dueMinute, weekdays, remindBeforeMinutes, nagEveryMinutes, createdAt, completions
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = Habit()
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? defaults.name
        emoji = try c.decodeIfPresent(String.self, forKey: .emoji) ?? defaults.emoji
        dueHour = try c.decodeIfPresent(Int.self, forKey: .dueHour) ?? defaults.dueHour
        dueMinute = try c.decodeIfPresent(Int.self, forKey: .dueMinute) ?? defaults.dueMinute
        weekdays = try c.decodeIfPresent(Set<Int>.self, forKey: .weekdays) ?? defaults.weekdays
        remindBeforeMinutes = try c.decodeIfPresent(Int.self, forKey: .remindBeforeMinutes) ?? defaults.remindBeforeMinutes
        nagEveryMinutes = try c.decodeIfPresent(Int.self, forKey: .nagEveryMinutes) ?? defaults.nagEveryMinutes
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        completions = try c.decodeIfPresent(Set<String>.self, forKey: .completions) ?? []
    }
}

/// "2h 10m", "25m", "1h"
func shortDuration(_ interval: TimeInterval) -> String {
    let minutes = max(1, Int((interval / 60).rounded(.up)))
    if minutes < 60 { return "\(minutes)m" }
    let h = minutes / 60
    let m = minutes % 60
    return m == 0 ? "\(h)h" : "\(h)h \(m)m"
}
