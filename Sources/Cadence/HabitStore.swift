import AppKit
import Combine
import Foundation

enum AppSection: String, CaseIterable, Identifiable {
    case today, habits, settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .today: return "Today"
        case .habits: return "Habits"
        case .settings: return "Settings"
        }
    }

    var icon: String {
        switch self {
        case .today: return "sun.max"
        case .habits: return "list.bullet.rectangle"
        case .settings: return "gearshape"
        }
    }
}

enum HabitStatus {
    case done
    case upcoming(Date)
    case overdue(Date)

    var isDone: Bool { if case .done = self { return true } else { return false } }
    var isOverdue: Bool { if case .overdue = self { return true } else { return false } }
}

/// Holds all habits, saves them to disk, and keeps reminders in sync.
@MainActor
final class HabitStore: ObservableObject {
    static let shared = HabitStore()

    @Published private(set) var habits: [Habit] = []
    /// Ticks every 20 seconds so "due in…" and "overdue by…" stay current.
    @Published private(set) var now = Date()
    /// The habit being added or edited in the editor sheet.
    @Published var draft: Habit?
    @Published var section: AppSection? = .today

    /// Fires when something outside SwiftUI (like a notification click) wants the main window.
    let openMainWindowRequest = PassthroughSubject<Void, Never>()
    let scheduler = ReminderScheduler()
    let updates = UpdateChecker()
    let fileURL: URL

    private var cancellables = Set<AnyCancellable>()
    private var lastDayKey = Day.key(Date())
    private var lastReschedule = Date.distantPast

    private init() {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        let folder = support.appendingPathComponent("Cadence", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        fileURL = folder.appendingPathComponent("habits.json")
        load()

        scheduler.onMarkDone = { [weak self] id, dayKey in self?.markDone(id: id, dayKey: dayKey) }
        scheduler.onOpen = { [weak self] in self?.requestMainWindow() }
        scheduler.start()
        reschedule()
        updates.start()

        Timer.publish(every: 20, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] date in self?.tick(date) }
            .store(in: &cancellables)

        NSWorkspace.shared.notificationCenter
            .publisher(for: NSWorkspace.didWakeNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.tick(Date(), force: true) }
            .store(in: &cancellables)
    }

    // MARK: Queries

    var sortedHabits: [Habit] { sorted(habits) }
    var todayHabits: [Habit] { sorted(habits.filter { $0.isScheduled(on: now) }) }
    var notTodayHabits: [Habit] { sorted(habits.filter { !$0.isScheduled(on: now) }) }
    var doneTodayCount: Int { todayHabits.filter { $0.isDone(on: now) }.count }
    var remainingTodayCount: Int { todayHabits.count - doneTodayCount }
    var overdueCount: Int { todayHabits.filter { status(of: $0).isOverdue }.count }

    func habit(_ id: UUID) -> Habit? { habits.first { $0.id == id } }

    func status(of habit: Habit) -> HabitStatus {
        if habit.isDone(on: now) { return .done }
        let due = habit.due(on: now)
        return now >= due ? .overdue(due) : .upcoming(due)
    }

    func caption(for habit: Habit) -> String {
        switch status(of: habit) {
        case .done:
            return "Done for today"
        case .upcoming(let due):
            return "Due by \(due.formatted(date: .omitted, time: .shortened)) · \(shortDuration(due.timeIntervalSince(now))) left"
        case .overdue(let due):
            return "Overdue by \(shortDuration(now.timeIntervalSince(due))) · was due \(due.formatted(date: .omitted, time: .shortened))"
        }
    }

    var todaySummary: String {
        let today = todayHabits
        if habits.isEmpty { return "Add a habit to get started." }
        if today.isEmpty { return "Nothing scheduled today. Enjoy the day off." }
        if remainingTodayCount == 0 { return "All \(today.count) done. Nice work." }
        if overdueCount > 0 { return "\(overdueCount) overdue · \(remainingTodayCount) left today" }
        if let next = today.first(where: { !$0.isDone(on: now) }) {
            return "Next: \(next.name) by \(next.dueTimeText)"
        }
        return "\(remainingTodayCount) left today"
    }

    private func sorted(_ list: [Habit]) -> [Habit] {
        list.sorted { ($0.dueHour, $0.dueMinute, $0.name) < ($1.dueHour, $1.dueMinute, $1.name) }
    }

    // MARK: Changes

    func upsert(_ habit: Habit) {
        if let i = habits.firstIndex(where: { $0.id == habit.id }) {
            habits[i] = habit
        } else {
            habits.append(habit)
        }
        changed()
    }

    func delete(_ id: UUID) {
        habits.removeAll { $0.id == id }
        changed()
    }

    func toggle(_ id: UUID, on date: Date) {
        guard let i = habits.firstIndex(where: { $0.id == id }) else { return }
        let key = Day.key(date)
        if habits[i].completions.contains(key) {
            habits[i].completions.remove(key)
        } else {
            habits[i].completions.insert(key)
        }
        changed()
    }

    func markDone(id: UUID, dayKey: String) {
        guard let i = habits.firstIndex(where: { $0.id == id }) else { return }
        habits[i].completions.insert(dayKey)
        changed()
    }

    func requestMainWindow() {
        NSApp.activate(ignoringOtherApps: true)
        openMainWindowRequest.send()
    }

    private func changed() {
        now = Date()
        save()
        reschedule()
        updateDockBadge()
    }

    private func tick(_ date: Date, force: Bool = false) {
        now = date
        let key = Day.key(date)
        if force || key != lastDayKey || date.timeIntervalSince(lastReschedule) > 30 * 60 {
            lastDayKey = key
            reschedule()
        }
        updateDockBadge()
    }

    private func reschedule() {
        lastReschedule = Date()
        scheduler.reschedule(habits: habits)
    }

    private func updateDockBadge() {
        let overdue = overdueCount
        NSApplication.shared.dockTile.badgeLabel = overdue > 0 ? "\(overdue)" : nil
    }

    // MARK: Saving

    private struct SaveFile: Codable {
        var version: Int
        var habits: [Habit]
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let file = try? decoder.decode(SaveFile.self, from: data) {
            habits = file.habits
        } else {
            // Never silently lose history: keep a copy of a file we couldn't read.
            let backup = fileURL.deletingLastPathComponent()
                .appendingPathComponent("habits-unreadable-\(Int(Date().timeIntervalSince1970)).json")
            try? data.write(to: backup)
        }
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        do {
            let data = try encoder.encode(SaveFile(version: 1, habits: habits))
            try data.write(to: fileURL, options: .atomic)
        } catch {
            NSLog("Cadence: could not save habits: \(error.localizedDescription)")
        }
    }
}
