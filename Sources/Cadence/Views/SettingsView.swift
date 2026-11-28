import AppKit
import ServiceManagement
import SwiftUI
import UserNotifications

struct SettingsView: View {
    @EnvironmentObject private var store: HabitStore

    var body: some View {
        SettingsForm(scheduler: store.scheduler, updates: store.updates, dataFile: store.fileURL)
            .navigationTitle("Settings")
    }
}

private struct SettingsForm: View {
    @ObservedObject var scheduler: ReminderScheduler
    @ObservedObject var updates: UpdateChecker
    let dataFile: URL

    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        Form {
            Section("General") {
                Toggle("Open Cadence when I log in", isOn: Binding(
                    get: { launchAtLogin },
                    set: { setLaunchAtLogin($0) }
                ))
                if let loginError {
                    Text(loginError).font(.caption).foregroundColor(.red)
                }
                Text("Reminders are scheduled with macOS a few days ahead, so they still arrive if Cadence is closed. Keeping it open keeps the menu bar count current.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Section("Notifications") {
                LabeledContent("Status") {
                    switch scheduler.authorization {
                    case .authorized, .provisional:
                        Label("Allowed", systemImage: "checkmark.circle.fill").foregroundColor(.green)
                    case .denied:
                        Label("Turned off", systemImage: "xmark.circle.fill").foregroundColor(.red)
                    default:
                        Label("Not set up yet", systemImage: "questionmark.circle").foregroundColor(.secondary)
                    }
                }

                if scheduler.authorization == .denied {
                    Text("Cadence can't remind you until notifications are allowed.")
                        .font(.caption)
                        .foregroundColor(.red)
                    Button("Open Notification Settings") { openNotificationSettings() }
                } else if scheduler.authorization == .notDetermined {
                    Button("Allow notifications") { scheduler.requestPermission() }
                }

                Button("Send a test reminder") { scheduler.sendTest() }

                Text("Tip: in System Settings → Notifications → Cadence, set the alert style to “Persistent” so reminders stay on screen until you act on them.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Button("Open Notification Settings") { openNotificationSettings() }
                    .buttonStyle(.link)
            }

            Section("Your data") {
                LabeledContent("Saved at") {
                    Text(dataFile.path)
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                        .lineLimit(2)
                }
                Button("Show in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([dataFile])
                }
            }

            Section("Updates") {
                LabeledContent("Version") {
                    Text(AppBuild.version).textSelection(.enabled)
                }
                Toggle("Check for new versions once a day", isOn: $updates.enabled)
                if updates.enabled {
                    updateStatus
                }
                Text("Cadence asks GitHub whether a newer release is out, the same way updating by hand does. GitHub sees your Mac’s IP address and nothing about your habits. Installing is always up to you.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .formStyle(.grouped)
        .onAppear {
            scheduler.refreshAuthorization()
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            scheduler.refreshAuthorization()
        }
    }

    @ViewBuilder
    private var updateStatus: some View {
        switch updates.state {
        case .available(let release):
            LabeledContent {
                Button("Install…") { updates.install() }
                    .buttonStyle(.borderedProminent)
            } label: {
                Label("Cadence \(release.version) is out", systemImage: "arrow.down.circle.fill")
                    .foregroundColor(.accentColor)
                Text("\(release.changes) change\(release.changes == 1 ? "" : "s"). Install opens Terminal, shows what’s new and asks before it changes anything. Your habits aren’t touched.")
            }
        case .checking:
            LabeledContent("Status") { ProgressView().controlSize(.small) }
        case .unavailable(let why):
            Text(why).font(.caption).foregroundColor(.secondary)
        case .failed(let why):
            checkRow(Text(why).foregroundColor(.orange))
        case .upToDate:
            checkRow(Label("Up to date", systemImage: "checkmark.circle.fill").foregroundColor(.green))
        case .idle:
            checkRow(Text("Not checked yet").foregroundColor(.secondary))
        }
    }

    private func checkRow(_ status: some View) -> some View {
        LabeledContent {
            Button("Check now") { updates.check() }
        } label: {
            status
            if let last = updates.lastChecked {
                Text("Last checked \(last.formatted(.relative(presentation: .named)))")
            }
        }
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            loginError = nil
        } catch {
            loginError = "Couldn't change this: \(error.localizedDescription). Move Cadence to your Applications folder and try again."
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    private func openNotificationSettings() {
        let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")
            ?? URL(fileURLWithPath: "/System/Applications/System Settings.app")
        NSWorkspace.shared.open(url)
    }
}
