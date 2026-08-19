import AppKit
import Foundation

/// Lightweight snapshot of a running GUI app we care about.
struct RunningAppInfo {
    let pid: pid_t
    let bundleID: String
    let name: String
    init?(app: NSRunningApplication) {
        guard let bid = app.bundleIdentifier else { return nil }
        pid = app.processIdentifier
        bundleID = bid
        name = app.localizedName ?? bid
    }
}

/// Tracks when each app was last frontmost and terminates idle background
/// apps according to `ConfigStore` rules.
final class AppMonitor: NSObject, ObservableObject {
    static let shared = AppMonitor(config: ConfigStore.shared)

    private let config: ConfigStore
    private var lastFrontmost: [pid_t: Date] = [:]
    private var knownApps: [pid_t: RunningAppInfo] = [:]
    private var ticker: Timer?
    private var started = false

    /// Last activity log entries (most recent first), for the UI / notifier.
    @Published var recentActivity: [String] = []

    var activeIconName: String {
        config.config.isEnabled ? "sleepmode" : "power"
    }

    init(config: ConfigStore) {
        self.config = config
        super.init()
    }

    func start() {
        guard !started else { return }
        started = true
        lastFrontmost.removeAll()
        knownApps.removeAll()

        // Seed with all currently running apps so launch doesn't close them
        // immediately (start the clock now).
        let now = Date()
        let apps = NSWorkspace.shared.runningApplications
        for app in apps where app.activationPolicy == .regular {
            if let info = RunningAppInfo(app: app) {
                knownApps[app.processIdentifier] = info
                lastFrontmost[app.processIdentifier] = now
            }
        }

        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(self, selector: #selector(appActivated(_:)),
                       name: NSWorkspace.didActivateApplicationNotification, object: nil)
        ws.addObserver(self, selector: #selector(appLaunched(_:)),
                       name: NSWorkspace.didLaunchApplicationNotification, object: nil)
        ws.addObserver(self, selector: #selector(appTerminated(_:)),
                       name: NSWorkspace.didTerminateApplicationNotification, object: nil)

        let ticker = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in
            self?.tick()
        }
        self.ticker = ticker
        RunLoop.main.add(ticker, forMode: .common)
        log("AutoShut 已启动 ⟨开启⟩")
    }

    func stop() {
        ticker?.invalidate()
        ticker = nil
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        lastFrontmost.removeAll()
        knownApps.removeAll()
    }

    func refreshRunningApps() {
        // Re-sync known app set from the system (for UI display and rules mgmt).
        let now = Date()
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
            let pid = app.processIdentifier
            if let info = RunningAppInfo(app: app) {
                if knownApps[pid] == nil {
                    knownApps[pid] = info
                    // Unknown app encountered mid-run: treat as "just launched".
                    lastFrontmost[pid] = now
                }
            }
        }
    }

    // MARK: - Notifications

    @objc private func appActivated(_ note: Notification) {
        guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
        let now = Date()
        if let info = RunningAppInfo(app: app) {
            lastFrontmost[app.processIdentifier] = now
            knownApps[app.processIdentifier] = info
            log("前台 → \(info.name)")
        }
    }

    @objc private func appLaunched(_ note: Notification) {
        guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
        if let info = RunningAppInfo(app: app) {
            lastFrontmost[app.processIdentifier] = Date()
            knownApps[app.processIdentifier] = info
        }
    }

    @objc private func appTerminated(_ note: Notification) {
        guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
        lastFrontmost.removeValue(forKey: app.processIdentifier)
        knownApps.removeValue(forKey: app.processIdentifier)
    }

    // MARK: - Quit logic

    /// Called on a timer. Quit apps that are background and idle past their threshold.
    func tick() {
        guard config.config.isEnabled else { return }

        let now = Date()
        refreshRunningApps()

        for (pid, info) in knownApps {
            // Skip the currently active app and AutoShut itself.
            guard let deadline = lastFrontmost[pid] else { continue }
            guard pid != ProcessInfo.processInfo.processIdentifier else { continue }

            let app = NSRunningApplication(processIdentifier: pid)
            guard let app, app.activationPolicy == .regular else {
                // Either no longer running or not a proper GUI app: clean stale records.
                lastFrontmost.removeValue(forKey: pid)
                knownApps.removeValue(forKey: pid)
                continue
            }
            if app.isActive { continue }

            guard config.shouldConsider(info) else { continue }
            guard let threshold = config.thresholdSeconds(for: info) else { continue }

            let idle = now.timeIntervalSince(deadline)
            if idle >= threshold {
                quit(app: app, info: info, idleMinutes: Int(idle / 60))
            }
        }
    }

    private func quit(app: NSRunningApplication, info: RunningAppInfo, idleMinutes: Int) {
        if config.config.requireConfirm {
            queryUser(app: app, info: info, idleMinutes: idleMinutes)
        } else {
            performQuit(app: app, info: info, idleMinutes: idleMinutes)
        }
    }

    private func performQuit(app: NSRunningApplication, info: RunningAppInfo, idleMinutes: Int) {
        guard app.terminate() else {
            log("⚠︎ 无法退出 \(info.name)（尝试强制退出）")
            app.forceTerminate()
            return
        }
        log("⌘Q 已关闭 \(info.name)（后台 \(idleMinutes) 分钟）")
    }

    private func queryUser(app: NSRunningApplication, info: RunningAppInfo, idleMinutes: Int) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "关闭「\(info.name)」？"
        alert.informativeText = "它已在后台闲置 \(idleMinutes) 分钟，是否退出？"
        alert.addButton(withTitle: "退出")
        alert.addButton(withTitle: "保持开启")
        alert.addButton(withTitle: "记住，永不关")
        alert.alertStyle = .warning

        let resp = alert.runModal()
        switch resp {
        case .alertFirstButtonReturn: // 退出
            performQuit(app: app, info: info, idleMinutes: idleMinutes)
        case .alertThirdButtonReturn: // 永不关 -> add exception
            config.mutate { $0.excludedBundleIDs.insert(info.bundleID) }
            log("例外已添加：永不关闭 \(info.name)")
        default: // 保持开启 -> refresh timer
            lastFrontmost[info.pid] = Date()
        }
    }

    private func log(_ s: String) {
        let line = "\(Self.ts())  \(s)"
        recentActivity.insert(line, at: 0)
        if recentActivity.count > 200 { recentActivity.removeLast(recentActivity.count - 200) }
    }

    private static func ts() -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f.string(from: Date())
    }
}
