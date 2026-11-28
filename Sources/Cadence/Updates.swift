import AppKit
import Foundation

/// What build.sh stamped into this copy of the app: its version, the commit it was built from, and the folder it was
/// built in (the git checkout that update.sh updates).
enum AppBuild {
    private static func info(_ key: String) -> String? {
        (Bundle.main.object(forInfoDictionaryKey: key) as? String).flatMap { $0.isEmpty ? nil : $0 }
    }

    /// "v0.2.0", "v0.2.0 + 3 changes" after it, or the commit when there's no release yet.
    static var version: String { info("CadenceVersion") ?? info("CFBundleShortVersionString") ?? "unknown" }
    static var commit: String? { info("CadenceCommit") }
    static var sourceFolder: URL? {
        guard let path = info("CadenceSourceDir") else { return nil }
        let url = URL(fileURLWithPath: path, isDirectory: true)
        return FileManager.default.fileExists(atPath: url.appendingPathComponent(".git").path) ? url : nil
    }
    static var updateScript: URL? {
        guard let script = sourceFolder?.appendingPathComponent("update.sh"),
              FileManager.default.isExecutableFile(atPath: script.path) else { return nil }
        return script
    }
}

/// A newer release of Cadence: a tag vX.Y.Z on GitHub's main, ahead of the commit this copy was built from.
struct Release: Codable, Equatable {
    var version: String
    var changes: Int
}

/// Once a day, asks GitHub whether a newer release of Cadence is out. The check is `git fetch` in the folder Cadence
/// was built from, the same as updating by hand: GitHub sees this Mac's IP address and nothing about your habits.
/// Cadence never installs anything by itself: Install opens update.sh in Terminal, which shows what's new and asks.
@MainActor
final class UpdateChecker: ObservableObject {
    enum State: Equatable {
        case idle
        case checking
        case upToDate
        case available(Release)
        case failed(String)
        case unavailable(String)
    }

    @Published private(set) var state: State = .idle
    @Published private(set) var lastChecked: Date?
    @Published var enabled: Bool {
        didSet {
            UserDefaults.standard.set(enabled, forKey: Keys.enabled)
            if enabled { checkIfDue() } else { forget() }
        }
    }

    var available: Release? { if case .available(let r) = state { return r } else { return nil } }

    private enum Keys {
        static let enabled = "checkForUpdates"
        static let lastChecked = "updateLastChecked"
        static let found = "updateFound"          // {"version", "changes", "from"}: from = the commit it was found for
    }
    private static let interval: TimeInterval = 24 * 60 * 60
    private var timer: Timer?

    init() {
        let defaults = UserDefaults.standard
        enabled = defaults.object(forKey: Keys.enabled) as? Bool ?? true
        lastChecked = defaults.object(forKey: Keys.lastChecked) as? Date
        state = restored()
    }

    /// Checks shortly after launch if a day has passed, then looks again every hour.
    func start() {
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 20_000_000_000)
            self.checkIfDue()
        }
        timer = Timer.scheduledTimer(withTimeInterval: 60 * 60, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.checkIfDue() }
        }
    }

    func checkIfDue() {
        guard enabled else { return }
        if let last = lastChecked, Date().timeIntervalSince(last) < Self.interval { return }
        check()
    }

    func check() {
        guard state != .checking else { return }
        guard let folder = AppBuild.sourceFolder, let commit = AppBuild.commit else {
            state = .unavailable("This copy of Cadence wasn't built from a git checkout, so it can't look for new versions.")
            return
        }
        state = .checking
        Task.detached(priority: .utility) {
            let result = ReleaseCheck(folder: folder, built: commit).run()
            await MainActor.run { self.finish(result, commit: commit) }
        }
    }

    /// Opens update.sh in Terminal: it lists what's new and asks before it changes anything.
    func install() {
        guard let script = AppBuild.updateScript,
              let terminal = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal") else {
            state = .failed("Couldn't find update.sh. In Terminal, go to Cadence's folder and run ./update.sh.")
            return
        }
        NSWorkspace.shared.open([script], withApplicationAt: terminal, configuration: NSWorkspace.OpenConfiguration())
    }

    // MARK: -

    private func finish(_ result: Result<Release?, ReleaseCheck.Failure>, commit: String) {
        let defaults = UserDefaults.standard
        switch result {
        case .success(let found):
            lastChecked = Date()
            defaults.set(lastChecked, forKey: Keys.lastChecked)
            if let found {
                let saved = ["version": found.version, "changes": String(found.changes), "from": commit]
                defaults.set(saved, forKey: Keys.found)
                state = .available(found)
            } else {
                defaults.removeObject(forKey: Keys.found)
                state = .upToDate
            }
        case .failure(.offline):
            state = restored(fallback: .failed("Couldn't reach GitHub. Cadence will try again later."))
        case .failure(.noGit):
            state = .unavailable("Checking needs Apple's command line tools (xcode-select --install).")
        case .failure(.noUpstream):
            state = .unavailable("This copy of Cadence isn't connected to GitHub, so it can't look for new versions.")
        }
    }

    /// What the last check found, while this copy is still the one it was found for.
    private func restored(fallback: State = .idle) -> State {
        guard enabled,
              let saved = UserDefaults.standard.dictionary(forKey: Keys.found) as? [String: String],
              saved["from"] == AppBuild.commit, let version = saved["version"] else { return fallback }
        return .available(Release(version: version, changes: Int(saved["changes"] ?? "") ?? 0))
    }

    private func forget() {
        UserDefaults.standard.removeObject(forKey: Keys.found)
        state = .idle
    }
}

/// The check itself, with git, off the main thread. Also run by `Cadence --check-updates` (it prints the result).
struct ReleaseCheck {
    enum Failure: Error { case noGit, offline, noUpstream }

    let folder: URL
    let built: String

    func run() -> Result<Release?, Failure> {
        guard let git = Self.gitPath() else { return .failure(.noGit) }
        let run = { (args: [String]) in Self.run(git, ["-C", folder.path] + args) }

        guard run(["fetch", "--quiet", "--tags", "--force"]).ok else { return .failure(.offline) }
        var upstream = run(["rev-parse", "--abbrev-ref", "--symbolic-full-name", "@{u}"]).out
        if upstream.isEmpty, run(["rev-parse", "--verify", "--quiet", "origin/main"]).ok { upstream = "origin/main" }
        guard !upstream.isEmpty else { return .failure(.noUpstream) }

        // The newest release on GitHub's main.
        let tags = run(["tag", "--list", "v*", "--merged", upstream]).out.split(separator: "\n").map(String.init)
        guard let newest = tags.compactMap({ tag in Self.semver(tag).map { (tag, $0) } }).max(by: { $0.1.lexicographicallyPrecedes($1.1) })?.0
        else { return .success(nil) }
        let commit = run(["rev-parse", "--verify", "--quiet", "\(newest)^{commit}"]).out
        guard !commit.isEmpty, commit != built else { return .success(nil) }
        // Only when this copy is behind it: not a developer's copy that's ahead, or has changes of its own.
        guard run(["merge-base", "--is-ancestor", built, commit]).ok else { return .success(nil) }
        let changes = Int(run(["rev-list", "--count", "\(built)..\(commit)"]).out) ?? 0
        return .success(Release(version: newest, changes: changes))
    }

    static func semver(_ tag: String) -> [Int]? {
        guard tag.hasPrefix("v") else { return nil }
        let parts = tag.dropFirst().split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
        guard parts.count == 3, parts.allSatisfy({ $0 != nil }) else { return nil }
        return parts.compactMap { $0 }
    }

    /// git from Apple's command line tools or Xcode. Never /usr/bin/git: without the tools it pops up an install prompt.
    static func gitPath() -> String? {
        let dev = run("/usr/bin/xcode-select", ["-p"])
        let candidates = (dev.ok ? [dev.out + "/usr/bin/git"] : []) + ["/Library/Developer/CommandLineTools/usr/bin/git"]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    private static func run(_ tool: String, _ args: [String]) -> (ok: Bool, out: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = args
        var env = ProcessInfo.processInfo.environment
        env["GIT_TERMINAL_PROMPT"] = "0"          // never wait for a password
        env["GIT_ASKPASS"] = "/usr/bin/true"
        process.environment = env
        let out = Pipe()
        process.standardOutput = out
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        do { try process.run() } catch { return (false, "") }
        let killer = DispatchWorkItem { if process.isRunning { process.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + 60, execute: killer)
        let data = out.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        killer.cancel()
        let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return (process.terminationStatus == 0, text)
    }
}
