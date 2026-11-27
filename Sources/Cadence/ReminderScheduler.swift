import Foundation
import UserNotifications

/// Turns habits into macOS notifications.
///
/// Notifications are scheduled ahead of time with the system for today and the next two days,
/// so reminders still fire even if Cadence isn't running. Every change (adding a habit,
/// checking one off, a new day starting) rebuilds the schedule from scratch.
@MainActor
final class ReminderScheduler: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    @Published private(set) var authorization: UNAuthorizationStatus = .notDetermined

    var onMarkDone: ((UUID, String) -> Void)?
    var onOpen: (() -> Void)?

    static let categoryID = "HABIT_REMINDER"
    static let doneAction = "MARK_DONE"
    static let snoozeAction = "SNOOZE_15"

    /// macOS keeps at most 64 pending notifications per app; stay under that.
    private let maxPending = 60
    /// Extra reminders after the deadline, per habit per day.
    private let maxNags = 6

    private var lastHabits: [Habit] = []
    private var snoozes: [UUID: (dayKey: String, date: Date)] = [:]

    private var center: UNUserNotificationCenter { UNUserNotificationCenter.current() }

    func start() {
        center.delegate = self
        let done = UNNotificationAction(identifier: Self.doneAction, title: "Mark done", options: [])
        let snooze = UNNotificationAction(identifier: Self.snoozeAction, title: "Snooze 15 min", options: [])
        let category = UNNotificationCategory(identifier: Self.categoryID, actions: [done, snooze],
                                              intentIdentifiers: [], options: [])
        center.setNotificationCategories([category])
        requestPermission()
    }

    func requestPermission() {
        center.requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in
            Task { @MainActor in self.refreshAuthorization() }
        }
    }

    func refreshAuthorization() {
        center.getNotificationSettings { settings in
            let status = settings.authorizationStatus
            Task { @MainActor in self.authorization = status }
        }
    }

    func sendTest() {
        let content = UNMutableNotificationContent()
        content.title = "Cadence reminders are working"
        content.body = "This is what a reminder looks like. Real ones have Mark done and Snooze buttons."
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false)
        center.add(UNNotificationRequest(identifier: "test-\(UUID().uuidString)", content: content, trigger: trigger))
    }

    // MARK: Scheduling

    private struct Pending {
        let id: String
        let date: Date
        let title: String
        let body: String
        let habitID: UUID
        let dayKey: String
    }

    func reschedule(habits: [Habit], now: Date = Date()) {
        lastHabits = habits
        var items: [Pending] = []
        let today = Day.start(now)

        for offset in 0..<3 {
            let day = Day.adding(offset, to: today)
            let key = Day.key(day)
            let endOfDay = Day.adding(1, to: day)

            for habit in habits where habit.isScheduled(on: day) && !habit.isDone(on: day) {
                let due = habit.due(on: day)
                let dueText = due.formatted(date: .omitted, time: .shortened)
                let label = "\(habit.emoji) \(habit.name)"
                let base = "\(habit.id.uuidString)|\(key)"

                if habit.remindBeforeMinutes > 0 {
                    items.append(Pending(
                        id: "\(base)|before",
                        date: due.addingTimeInterval(-Double(habit.remindBeforeMinutes) * 60),
                        title: "Coming up: \(label)",
                        body: "Due by \(dueText). \(Habit.durationText(minutes: habit.remindBeforeMinutes)) to go.",
                        habitID: habit.id, dayKey: key))
                }

                items.append(Pending(
                    id: "\(base)|due",
                    date: due,
                    title: "\(label) isn't done yet",
                    body: "You planned to finish this by \(dueText). Do it now, then tap Mark done.",
                    habitID: habit.id, dayKey: key))

                if habit.nagEveryMinutes > 0 {
                    for n in 1...maxNags {
                        let date = due.addingTimeInterval(Double(n * habit.nagEveryMinutes) * 60)
                        if date >= endOfDay { break }
                        items.append(Pending(
                            id: "\(base)|nag\(n)",
                            date: date,
                            title: "Still waiting: \(label)",
                            body: "Overdue by \(shortDuration(date.timeIntervalSince(due))). It was due at \(dueText).",
                            habitID: habit.id, dayKey: key))
                    }
                }
            }
        }

        // Snoozed reminders survive rebuilds until they fire or the habit gets done.
        for (habitID, snooze) in snoozes {
            guard snooze.date > now,
                  let habit = habits.first(where: { $0.id == habitID }),
                  !habit.completions.contains(snooze.dayKey) else {
                snoozes[habitID] = nil
                continue
            }
            items.append(Pending(
                id: "\(habitID.uuidString)|\(snooze.dayKey)|snooze",
                date: snooze.date,
                title: "Snoozed: \(habit.emoji) \(habit.name)",
                body: "You asked to be reminded again. Ready to do it?",
                habitID: habitID, dayKey: snooze.dayKey))
        }

        let upcoming = items.filter { $0.date > now }.sorted { $0.date < $1.date }.prefix(maxPending)

        center.removeAllPendingNotificationRequests()
        for item in upcoming {
            let content = UNMutableNotificationContent()
            content.title = item.title
            content.body = item.body
            content.sound = .default
            content.categoryIdentifier = Self.categoryID
            content.threadIdentifier = item.habitID.uuidString
            content.userInfo = ["habitID": item.habitID.uuidString, "day": item.dayKey]
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: item.date)
            let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
            center.add(UNNotificationRequest(identifier: item.id, content: content, trigger: trigger))
        }

        clearDeliveredReminders(habits: habits)
    }

    /// Removes reminders already on screen for habits that are now done (or deleted).
    private func clearDeliveredReminders(habits: [Habit]) {
        let doneKeys = Set(habits.flatMap { habit in habit.completions.map { "\(habit.id.uuidString)|\($0)" } })
        let liveIDs = Set(habits.map { $0.id.uuidString })
        center.getDeliveredNotifications { delivered in
            let stale = delivered.compactMap { note -> String? in
                let info = note.request.content.userInfo
                guard let habitID = info["habitID"] as? String, let day = info["day"] as? String else { return nil }
                let isStale = doneKeys.contains("\(habitID)|\(day)") || !liveIDs.contains(habitID)
                return isStale ? note.request.identifier : nil
            }
            if !stale.isEmpty {
                UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: stale)
            }
        }
    }

    // MARK: UNUserNotificationCenterDelegate

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        let habitID = (info["habitID"] as? String).flatMap(UUID.init(uuidString:))
        let dayKey = info["day"] as? String
        let action = response.actionIdentifier
        await handle(action: action, habitID: habitID, dayKey: dayKey)
    }

    private func handle(action: String, habitID: UUID?, dayKey: String?) {
        switch action {
        case Self.doneAction:
            if let habitID, let dayKey { onMarkDone?(habitID, dayKey) }
        case Self.snoozeAction:
            if let habitID, let dayKey {
                snoozes[habitID] = (dayKey, Date().addingTimeInterval(15 * 60))
                reschedule(habits: lastHabits)
            }
        default:
            onOpen?()
        }
    }
}
