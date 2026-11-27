import SwiftUI

struct HabitEditor: View {
    @EnvironmentObject private var store: HabitStore
    @Environment(\.dismiss) private var dismiss

    @State private var habit: Habit
    @State private var dueTime: Date
    let isNew: Bool

    private let emojiChoices = ["💧", "📖", "🏃", "🧘", "💊", "🥗", "✍️", "🛏️", "🦷", "💻", "🎸", "🌿"]

    init(habit: Habit, isNew: Bool) {
        _habit = State(initialValue: habit)
        _dueTime = State(initialValue: habit.due(on: Date()))
        self.isNew = isNew
    }

    private var trimmedName: String { habit.name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    TextField("Habit", text: $habit.name, prompt: Text("e.g. Read 20 pages"))
                    HStack {
                        TextField("Emoji", text: $habit.emoji)
                            .frame(width: 110)
                        ForEach(emojiChoices, id: \.self) { emoji in
                            Button(emoji) { habit.emoji = emoji }
                                .buttonStyle(.plain)
                                .font(.title3)
                        }
                    }
                    DatePicker("Complete by", selection: $dueTime, displayedComponents: .hourAndMinute)
                } header: {
                    Text(isNew ? "New habit" : "Edit habit")
                }

                Section("Repeat on") {
                    WeekdayPicker(selection: $habit.weekdays)
                    HStack(spacing: 14) {
                        Button("Every day") { habit.weekdays = Set(1...7) }
                        Button("Weekdays") { habit.weekdays = Set(2...6) }
                        Button("Weekends") { habit.weekdays = [1, 7] }
                    }
                    .buttonStyle(.link)
                }

                Section {
                    Picker("Heads-up before", selection: $habit.remindBeforeMinutes) {
                        Text("Off").tag(0)
                        Text("10 minutes").tag(10)
                        Text("15 minutes").tag(15)
                        Text("30 minutes").tag(30)
                        Text("1 hour").tag(60)
                    }
                    Picker("If not done, remind again", selection: $habit.nagEveryMinutes) {
                        Text("No, just once").tag(0)
                        Text("Every 15 minutes").tag(15)
                        Text("Every 30 minutes").tag(30)
                        Text("Every hour").tag(60)
                    }
                } header: {
                    Text("Reminders")
                } footer: {
                    Text(previewSummary)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .formStyle(.grouped)

            Divider()

            HStack {
                if habit.weekdays.isEmpty {
                    Text("Pick at least one day.").font(.caption).foregroundColor(.red)
                }
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(isNew ? "Add habit" : "Save") { save() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(trimmedName.isEmpty || habit.weekdays.isEmpty)
            }
            .padding(16)
        }
        .frame(width: 500, height: 560)
        .onChange(of: habit.emoji) { value in
            // Keep just one emoji.
            if value.count > 1 { habit.emoji = String(value.suffix(1)) }
        }
    }

    private var previewSummary: String {
        var preview = habit
        let parts = Calendar.current.dateComponents([.hour, .minute], from: dueTime)
        preview.dueHour = parts.hour ?? habit.dueHour
        preview.dueMinute = parts.minute ?? habit.dueMinute
        return preview.reminderSummary
    }

    private func save() {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: dueTime)
        habit.dueHour = parts.hour ?? 21
        habit.dueMinute = parts.minute ?? 0
        habit.name = trimmedName
        if habit.emoji.trimmingCharacters(in: .whitespaces).isEmpty { habit.emoji = "✅" }
        store.upsert(habit)
        dismiss()
    }
}
