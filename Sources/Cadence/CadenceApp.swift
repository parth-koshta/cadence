import AppKit
import ServiceManagement
import SwiftUI

@main
struct CadenceApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var store = HabitStore.shared

    var body: some Scene {
        Window("Cadence", id: "main") {
            MainWindow()
                .environmentObject(store)
        }
        .defaultSize(width: 860, height: 580)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Habit…") { store.draft = Habit() }
                    .keyboardShortcut("n")
            }
        }

        MenuBarExtra {
            MenuBarView()
                .environmentObject(store)
        } label: {
            MenuBarLabel()
                .environmentObject(store)
        }
        .menuBarExtraStyle(.window)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var launchedAtLogin = false

    func applicationWillFinishLaunching(_ notification: Notification) {
        // When macOS starts Cadence at login, stay quietly in the menu bar instead of opening a window.
        if let event = NSAppleEventManager.shared().currentAppleEvent,
           event.eventID == AEEventID(kAEOpenApplication),
           event.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem) {
            launchedAtLogin = true
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Reminders work best when Cadence is running, so open it at login by default (once).
        // This can be turned off in Settings.
        let defaults = UserDefaults.standard
        if !defaults.bool(forKey: "didSetUpLoginItem"), Bundle.main.bundlePath.hasPrefix("/Applications") {
            defaults.set(true, forKey: "didSetUpLoginItem")
            try? SMAppService.mainApp.register()
        }

        if launchedAtLogin {
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 300_000_000)
                for window in NSApp.windows where window.isVisible && window.styleMask.contains(.titled) && !(window is NSPanel) {
                    window.close()
                }
            }
        }
    }

    /// Closing the window keeps Cadence running in the menu bar.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
