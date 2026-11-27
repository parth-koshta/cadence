import SwiftUI

struct HabitDetailView: View {
    @EnvironmentObject private var store: HabitStore
    let habit: Habit
    @State private var confirmingDelete = false

    var body: some View {
        let current = habit.currentStreak(asOf: store.now)
        let best = habit.bestStreak(asOf: store.now)
        let rate = habit.completionRate(asOf: store.now)

        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(alignment: .center, spacing: 14) {
                    Text(habit.emoji).font(.system(size: 44))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(habit.name).font(.title2.bold())
                        Text("Complete by \(habit.dueTimeText) · \(habit.scheduleText)")
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    Button("Edit") { store.draft = habit }
                    Button(role: .destructive) { confirmingDelete = true } label: {
                        Image(systemName: "trash")
                    }
                    .help("Delete habit")
                }

                HStack(spacing: 12) {
                    StatCard(title: "Current streak", value: dayCount(current), icon: "flame.fill", tint: current > 0 ? .orange : .secondary)
                    StatCard(title: "Best streak", value: dayCount(best), icon: "trophy.fill", tint: .primary)
                    StatCard(title: "Last 30 days", value: rate.map { "\(Int(($0 * 100).rounded()))%" } ?? "–",
                             icon: "chart.bar.fill", tint: .primary)
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("Last 12 weeks").font(.headline)
                    HistoryGrid(habit: habit)
                    Text("Click a past day to mark it done or not done.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Label("Reminders", systemImage: "bell.badge").font(.headline)
                    Text(habit.reminderSummary)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .confirmationDialog("Delete “\(habit.name)”?", isPresented: $confirmingDelete) {
            Button("Delete habit", role: .destructive) { store.delete(habit.id) }
        } message: {
            Text("This removes the habit, its reminders and its history.")
        }
    }

    private func dayCount(_ n: Int) -> String { n == 1 ? "1 day" : "\(n) days" }
}

/// A GitHub-style grid: one column per week, one row per weekday.
struct HistoryGrid: View {
    @EnvironmentObject private var store: HabitStore
    let habit: Habit
    var weeks = 12

    var body: some View {
        let cal = Calendar.current
        let today = Day.start(store.now)
        let offset = (cal.component(.weekday, from: today) - cal.firstWeekday + 7) % 7
        let firstColumn = Day.adding(-7 * (weeks - 1) - offset, to: today)
        let symbols = cal.veryShortWeekdaySymbols
        let tracking = habit.trackingStart

        HStack(alignment: .top, spacing: 4) {
            VStack(spacing: 4) {
                ForEach(Day.orderedWeekdays, id: \.self) { weekday in
                    Text(symbols[weekday - 1])
                        .font(.system(size: 9))
                        .foregroundColor(.secondary)
                        .frame(width: 14, height: 16)
                }
            }
            ForEach(0..<weeks, id: \.self) { column in
                VStack(spacing: 4) {
                    ForEach(0..<7, id: \.self) { row in
                        cell(Day.adding(column * 7 + row, to: firstColumn), today: today, tracking: tracking)
                    }
                }
            }
        }
    }

    private func cell(_ date: Date, today: Date, tracking: Date) -> some View {
        let future = date > today
        let scheduled = habit.isScheduled(on: date)
        let done = habit.isDone(on: date)
        let isToday = Calendar.current.isDate(date, inSameDayAs: today)
        let missed = scheduled && !done && !future && !isToday && date >= tracking
        let canToggle = scheduled && !future

        let fill: Color = done ? .green : (missed ? Color.red.opacity(0.25) : (scheduled && !future ? Color.secondary.opacity(0.18) : .clear))
        let state = done ? "done" : (missed ? "missed" : (scheduled ? "" : "not scheduled"))

        return RoundedRectangle(cornerRadius: 3)
            .fill(fill)
            .overlay(
                RoundedRectangle(cornerRadius: 3)
                    .strokeBorder(isToday ? Color.primary.opacity(0.7) : Color.secondary.opacity(0.18),
                                  lineWidth: isToday ? 1.5 : (fill == .clear ? 1 : 0))
            )
            .frame(width: 16, height: 16)
            .help(date.formatted(date: .abbreviated, time: .omitted) + (state.isEmpty ? "" : " · \(state)"))
            .onTapGesture {
                if canToggle { store.toggle(habit.id, on: date) }
            }
    }
}
