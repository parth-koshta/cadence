import AppKit
import ServiceManagement
import SwiftUI
import UserNotifications

struct SettingsView: View {
    @EnvironmentObject private var store: HabitStore

    var body: some View {
        SettingsForm(scheduler: store.scheduler, dataFile: store.fileURL)
            .navigationTitle("Settings")
    }
}

private struct SettingsForm: View {
    @ObservedObject var scheduler: ReminderScheduler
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

            Section("About") {
                LabeledContent("Version") {
                    Text(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")
                }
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
