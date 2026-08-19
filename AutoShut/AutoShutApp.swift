import SwiftUI
import AppKit

/// Pure AppKit entry point (not SwiftUI's `App`), so we control the
/// activation policy and can guarantee a menu-bar status item.
@main
final class AutoShutApp: NSObject, NSApplicationDelegate, NSMenuDelegate {
    // Keep the SwiftUI stores alive for the whole app lifetime.
    private let config = ConfigStore.shared
    private let monitor = AppMonitor.shared

    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?

    static func main() {
        let app = NSApplication.shared
        let delegate = AutoShutApp()
        app.delegate = delegate
        // Accessory = menu-bar-only, no Dock icon, no standard menu bar.
        app.setActivationPolicy(.accessory)
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        _ = config
        _ = monitor

        // Start foreground tracking + auto-quit timer.
        monitor.start()

        // Build the menu bar status item.
        setupMenuBar()

        // Pop the settings window right away so the GUI is visible.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            self.openSettings()
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    // MARK: - Menu bar (classic NSStatusItem — dependable for background apps)

    private func setupMenuBar() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let btn = item.button {
            let img = NSImage(systemSymbolName: "hourglass", accessibilityDescription: "AutoShut")!
            img.isTemplate = true   // auto adapt to light/dark menu bar
            btn.image = img
        }
        let m = buildMenu()
        m.delegate = self
        item.menu = m
        self.statusItem = item
    }

    private func buildMenu() -> NSMenu {
        let menu = NSMenu()

        // Non-interactive status header (info only — no SwiftUI interactive
        // controls inside the popup, which macOS can render as grayed-out).
        let status = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        status.isEnabled = false          // prevents the "grayed-out" hit
        status.view = {
            let v = NSView(frame: NSRect(x: 0, y: 0, width: 240, height: 54))
            let label = NSTextField(labelWithString: "AutoShut — 自动关闭闲置 App")
            label.frame = NSRect(x: 14, y: 30, width: 212, height: 18)
            label.font = .boldSystemFont(ofSize: 13)
            v.addSubview(label)
            let sub = NSTextField(labelWithString: defaultInfoText())
            sub.frame = NSRect(x: 14, y: 8, width: 212, height: 16)
            sub.font = .systemFont(ofSize: 11)
            sub.textColor = .secondaryLabelColor
            sub.tag = 1001
            v.addSubview(sub)
            return v
        }()
        menu.addItem(status)

        // Reliable enable/disable checkbox (plain NSMenuItem, always clickable).
        let toggle = NSMenuItem(title: "启用自动关闭", action: #selector(toggleEnabledAction), keyEquivalent: "")
        toggle.target = self
        toggle.state = config.config.isEnabled ? .on : .off
        trackToggle = toggle
        menu.addItem(toggle)

        menu.addItem(NSMenuItem.separator())

        let settings = NSMenuItem(title: "规则与例外…", action: #selector(openSettingsAction), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)

        menu.addItem(NSMenuItem.separator())

        let quit = NSMenuItem(title: "退出 AutoShut", action: #selector(quitAction), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)

        return menu
    }

    @objc private func toggleEnabledAction() {
        config.mutate { $0.isEnabled.toggle() }
        refreshMenuControls()
    }

    @objc private func openSettingsAction() {
        openSettings()
    }

    @objc private func quitAction() {
        NSApp.terminate(nil)
    }

    // MARK: - Menu refresh

    private var trackToggle: NSMenuItem?

    private func defaultInfoText() -> String {
        let mins = config.config.defaultMinutes
        let state = config.config.isEnabled ? "开启" : "已暂停"
        return "空闲 \(mins) 分钟自动 ⌘Q · 状态：\(state)"
    }

    private func refreshMenuControls() {
        trackToggle?.state = config.config.isEnabled ? .on : .off
        let header = statusItem?.menu?.item(at: 0)?.view
        (header?.viewWithTag(1001) as? NSTextField)?.stringValue = defaultInfoText()
        // Toggle the menu-bar image between hourglass variants based on state.
        let symbol = config.config.isEnabled ? "hourglass" : "hourglass.bottomhalf.filled"
        statusItem?.button?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "AutoShut")
    }

    func menuWillOpen(_ menu: NSMenu) {
        guard menu == statusItem?.menu else { return }
        refreshMenuControls()
    }

    // MARK: - Settings window

    func openSettings() {
        if let w = settingsWindow {
            w.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let host = NSHostingController(rootView: SettingsView()
            .environmentObject(config)
            .environmentObject(monitor))

        let win = NSWindow(contentViewController: host)
        win.title = "AutoShut · 规则与例外"
        win.setContentSize(NSSize(width: 560, height: 500))
        win.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        win.isReleasedWhenClosed = false
        win.center()
        win.setFrameAutosaveName("AutoShut.Settings")
        win.level = .normal

        settingsWindow = win
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}
