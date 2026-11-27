import SwiftUI

/// One habit with a checkbox. Clicking anywhere on the row checks it off for today.
struct HabitRow: View {
    @EnvironmentObject private var store: HabitStore
    let habit: Habit
    var large = false
    @State private var hovering = false

    var body: some View {
        let status = store.status(of: habit)
        let streak = habit.currentStreak(asOf: store.now)

        Button {
            withAnimation(.easeOut(duration: 0.15)) { store.toggle(habit.id, on: store.now) }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: status.isDone ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: large ? 22 : 18))
                    .foregroundColor(status.isDone ? .green : (status.isOverdue ? .red : .secondary))

                Text(habit.emoji)
                    .font(.system(size: large ? 22 : 17))

                VStack(alignment: .leading, spacing: 2) {
                    Text(habit.name)
                        .font(large ? Font.body.weight(.medium) : Font.body)
                        .strikethrough(status.isDone)
                        .foregroundColor(status.isDone ? .secondary : .primary)
                        .lineLimit(1)
                    Text(store.caption(for: habit))
                        .font(.caption)
                        .foregroundColor(status.isDone ? .green : (status.isOverdue ? .red : .secondary))
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                if streak > 0 {
                    HStack(spacing: 2) {
                        Image(systemName: "flame.fill")
                        Text("\(streak)")
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.orange)
                    .help("\(streak)-day streak")
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, large ? 8 : 6)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(hovering ? Color.primary.opacity(0.06) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(store.status(of: habit).isDone ? "Click to undo" : "Click to mark done")
    }
}

/// Shown before any habits exist: a few one-click starters.
struct StarterHabits: View {
    var compact = false
    let onPick: (Habit) -> Void

    private var starters: [Habit] {
        [
            Habit(name: "Drink 8 glasses of water", emoji: "💧", dueHour: 20, dueMinute: 0),
            Habit(name: "Read 20 pages", emoji: "📖", dueHour: 22, dueMinute: 0),
            Habit(name: "Workout", emoji: "🏃", dueHour: 19, dueMinute: 0),
            Habit(name: "Meditate 10 minutes", emoji: "🧘", dueHour: 9, dueMinute: 0),
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Start with one small habit")
                .font(compact ? .headline : .title3.bold())
            Text("Give it a time it should be done by. If it isn't checked off by then, Cadence reminds you.")
                .font(.callout)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 6) {
                ForEach(starters, id: \.name) { starter in
                    Button { onPick(starter) } label: {
                        HStack {
                            Text(starter.emoji)
                            Text(starter.name)
                            Spacer()
                            Text("by \(starter.dueTimeText)").foregroundColor(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
            }

            Button("Create your own…") { onPick(Habit()) }
                .buttonStyle(.borderedProminent)
        }
    }
}

struct StatCard: View {
    let title: String
    let value: String
    let icon: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: icon)
                .font(.caption)
                .foregroundColor(.secondary)
            Text(value)
                .font(.system(size: 22, weight: .semibold, design: .rounded))
                .foregroundColor(tint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.05)))
    }
}

/// Seven round day toggles: S M T W T F S.
struct WeekdayPicker: View {
    @Binding var selection: Set<Int>

    var body: some View {
        let symbols = Calendar.current.veryShortWeekdaySymbols
        let names = Calendar.current.weekdaySymbols
        HStack(spacing: 6) {
            ForEach(Day.orderedWeekdays, id: \.self) { weekday in
                let on = selection.contains(weekday)
                Button {
                    if on { selection.remove(weekday) } else { selection.insert(weekday) }
                } label: {
                    Text(symbols[weekday - 1])
                        .font(.callout.weight(.semibold))
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(on ? Color.accentColor : Color.secondary.opacity(0.15)))
                        .foregroundColor(on ? .white : .primary)
                }
                .buttonStyle(.plain)
                .help(names[weekday - 1])
            }
        }
    }
}
