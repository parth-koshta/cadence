import SwiftUI

struct MainWindow: View {
    @EnvironmentObject private var store: HabitStore

    var body: some View {
        NavigationSplitView {
            List(selection: $store.section) {
                ForEach(AppSection.allCases) { section in
                    Label(section.title, systemImage: section.icon)
                        .tag(section)
                }
            }
            .navigationSplitViewColumnWidth(min: 170, ideal: 190)
        } detail: {
            switch store.section ?? .today {
            case .today: TodayView()
            case .habits: HabitsView()
            case .settings: SettingsView()
            }
        }
        .frame(minWidth: 760, minHeight: 500)
        .sheet(item: $store.draft) { habit in
            HabitEditor(habit: habit, isNew: store.habit(habit.id) == nil)
                .environmentObject(store)
        }
    }
}

struct AddHabitButton: View {
    @EnvironmentObject private var store: HabitStore

    var body: some View {
        Button { store.draft = Habit() } label: {
            Label("Add habit", systemImage: "plus")
        }
        .help("Add a habit (⌘N)")
    }
}

// MARK: - Today

struct TodayView: View {
    @EnvironmentObject private var store: HabitStore

    var body: some View {
        let today = store.todayHabits
        let notToday = store.notTodayHabits

        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(store.now.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                        .font(.largeTitle.bold())
                    Text(store.todaySummary)
                        .font(.title3)
                        .foregroundColor(store.overdueCount > 0 ? .red : .secondary)
                }

                if store.habits.isEmpty {
                    StarterHabits { store.draft = $0 }
                        .frame(maxWidth: 420)
                } else {
                    if !today.isEmpty {
                        ProgressView(value: Double(store.doneTodayCount), total: Double(today.count))
                            .tint(store.remainingTodayCount == 0 ? .green : .accentColor)

                        VStack(spacing: 2) {
                            ForEach(today) { HabitRow(habit: $0, large: true) }
                        }
                        .padding(6)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.primary.opacity(0.04)))
                    }

                    if !notToday.isEmpty {
                        Text("Not scheduled today")
                            .font(.headline)
                            .foregroundColor(.secondary)
                            .padding(.top, 8)
                        VStack(spacing: 8) {
                            ForEach(notToday) { habit in
                                HStack {
                                    Text(habit.emoji)
                                    Text(habit.name)
                                    Spacer()
                                    Text(habit.scheduleText).font(.caption)
                                }
                                .foregroundColor(.secondary)
                            }
                        }
                        .padding(.horizontal, 14)
                    }
                }
            }
            .padding(28)
            .frame(maxWidth: 680, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle("Today")
        .toolbar { ToolbarItem(placement: .primaryAction) { AddHabitButton() } }
    }
}

// MARK: - Habits

struct HabitsView: View {
    @EnvironmentObject private var store: HabitStore
    @State private var selection: UUID?

    var body: some View {
        HStack(spacing: 0) {
            List(store.sortedHabits, selection: $selection) { habit in
                HStack(spacing: 10) {
                    Text(habit.emoji).font(.title3)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(habit.name).lineLimit(1)
                        Text("By \(habit.dueTimeText) · \(habit.scheduleText)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                }
                .padding(.vertical, 3)
            }
            .frame(width: 260)

            Divider()

            if let id = selection, let habit = store.habit(id) {
                HabitDetailView(habit: habit)
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "list.bullet.rectangle")
                        .font(.system(size: 36))
                        .foregroundColor(.secondary)
                    Text(store.habits.isEmpty ? "No habits yet" : "Select a habit")
                        .foregroundColor(.secondary)
                    if store.habits.isEmpty {
                        Button("Add habit") { store.draft = Habit() }
                            .buttonStyle(.borderedProminent)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationTitle("Habits")
        .toolbar { ToolbarItem(placement: .primaryAction) { AddHabitButton() } }
        .onAppear {
            if selection == nil { selection = store.sortedHabits.first?.id }
        }
        .onChange(of: store.habits.count) { _ in
            if let id = selection, store.habit(id) == nil {
                selection = store.sortedHabits.first?.id
            } else if selection == nil {
                selection = store.sortedHabits.first?.id
            }
        }
    }
}
