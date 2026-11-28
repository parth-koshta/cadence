import SwiftUI

/// The icon in the menu bar: how many habits are left today.
struct MenuBarLabel: View {
    @EnvironmentObject private var store: HabitStore
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let remaining = store.remainingTodayCount
        HStack(spacing: 3) {
            Image(systemName: iconName)
            if remaining > 0 {
                Text("\(remaining)")
            }
        }
        .onReceive(store.openMainWindowRequest) { _ in
            openWindow(id: "main")
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    private var iconName: String {
        if store.todayHabits.isEmpty { return "checkmark.circle" }
        if store.overdueCount > 0 { return "exclamationmark.circle" }
        if store.remainingTodayCount == 0 { return "checkmark.circle.fill" }
        return "circle.dotted"
    }
}

/// The panel that drops down from the menu bar.
struct MenuBarView: View {
    @EnvironmentObject private var store: HabitStore
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 12)

            Divider().padding(.horizontal, 16)

            content
                .padding(.horizontal, 8)
                .padding(.vertical, 8)

            UpdateBanner(updates: store.updates)

            Divider().padding(.horizontal, 16)

            footer
                .padding(12)
        }
        .frame(width: 340)
    }

    // MARK: Sections

    private var header: some View {
        let today = store.todayHabits
        let done = store.doneTodayCount
        let allDone = !today.isEmpty && done == today.count

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Cadence").font(.headline)
                Spacer()
                Text(store.now.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }

            if !today.isEmpty {
                Text("Done today").font(.subheadline).foregroundColor(.secondary)
                (Text("\(done)").font(.system(size: 30, weight: .bold, design: .rounded))
                    + Text(" of \(today.count)").font(.system(size: 18, weight: .semibold, design: .rounded)).foregroundColor(.secondary))

                ProgressView(value: Double(done), total: Double(today.count))
                    .tint(allDone ? .green : .accentColor)
            }

            Text(store.todaySummary)
                .font(.callout)
                .foregroundColor(store.overdueCount > 0 ? .red : (allDone ? .green : .secondary))
        }
    }

    @ViewBuilder
    private var content: some View {
        let today = store.todayHabits
        if store.habits.isEmpty {
            StarterHabits(compact: true) { habit in addHabit(habit) }
                .padding(8)
        } else if today.isEmpty {
            Label("Nothing scheduled today", systemImage: "moon.zzz")
                .foregroundColor(.secondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
        } else if today.count <= 8 {
            VStack(spacing: 0) {
                ForEach(today) { HabitRow(habit: $0) }
            }
        } else {
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(today) { HabitRow(habit: $0) }
                }
            }
            .frame(height: 380)
        }
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Menu {
                Button("Settings…") { open(.settings) }
                Button("Send a test reminder") { store.scheduler.sendTest() }
                Divider()
                Button("Quit Cadence") { NSApp.terminate(nil) }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()

            Button("Add habit") { addHabit(Habit()) }

            Spacer()

            Button("Open Cadence") { open(.today) }
        }
        .controlSize(.large)
    }

    // MARK: Actions

    private func open(_ section: AppSection) {
        store.section = section
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }

    private func addHabit(_ habit: Habit) {
        open(store.section ?? .today)
        // Give the window a moment to appear before presenting the editor sheet on it.
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 150_000_000)
            store.draft = habit
        }
    }
}

/// Shown in the menu bar panel when a newer release of Cadence is out. Install opens update.sh in Terminal.
private struct UpdateBanner: View {
    @ObservedObject var updates: UpdateChecker

    var body: some View {
        if let release = updates.available {
            HStack(spacing: 10) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.title3)
                    .foregroundColor(.accentColor)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Cadence \(release.version) is out").font(.callout.weight(.semibold))
                    Text("You have \(AppBuild.version)").font(.caption).foregroundColor(.secondary)
                }
                Spacer()
                Button("Install…") { updates.install() }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 9).fill(Color.accentColor.opacity(0.1)))
            .padding(.horizontal, 12)
            .padding(.bottom, 10)
        }
    }
}
