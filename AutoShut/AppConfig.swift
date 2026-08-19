import Foundation

/// An app-level rule. A rule allows per-app control over whether auto-shutdown
/// applies and the inactivity threshold (if different from the global default).
struct AppRule: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var bundleID: String
    var appName: String
    /// Whether auto-shutdown is allowed for this app. Defaults to true.
    var enabled: Bool = true
    /// Nil means "use global default threshold".
    var customMinutes: Int? = nil
}

/// Whole-session configuration, persisted to UserDefaults as JSON.
struct AppConfig: Codable {
    /// Master switch.
    var isEnabled: Bool = true
    /// Default minutes of inactivity before an app is auto-quit.
    var defaultMinutes: Int = 30

    /// Per-app rules (overrides & toggles).
    var rules: [AppRule] = []

    /// Bundle IDs that must never be auto-quit.
    var excludedBundleIDs: Set<String> = []

    /// Whether a confirmation is required before quitting. When false,
    /// apps are quit immediately (the requested "auto close" behaviour).
    var requireConfirm: Bool = false
}

final class ConfigStore: ObservableObject {
    static let shared = ConfigStore()

    @Published var config: AppConfig {
        didSet { save() }
    }

    private static let key = "AutoShut.Config.v1"

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let decoded = try? JSONDecoder().decode(AppConfig.self, from: data) {
            config = decoded
        } else {
            // Defaults with some very-frequently-launched apps excluded by default.
            var c = AppConfig()
            c.excludedBundleIDs = [
                "com.apple.SystemSettings",
                "com.apple.finder",
                "com.apple.LoginWindow",
                "com.tristan.AutoShut",
            ]
            config = c
        }
    }

    func save() {
        if let data = try? JSONEncoder().encode(config) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }

    /// Apply a mutation to the in-memory config AND ensure SwiftUI is notified.
    ///
    /// Mutating a nested field directly (e.g. `config.config.excludedBundleIDs.insert`)
    /// does NOT publish, because `@Published` only fires when the *whole* `config`
    /// value is written. This assigns a fresh copy so observers always refresh.
    func mutate(_ change: (inout AppConfig) -> Void) {
        var c = config
        change(&c)
        config = c   // triggers @Published.objectWillChange + save()
    }

    // MARK: - Helpers

    func rule(for bundleID: String) -> AppRule? {
        config.rules.first { $0.bundleID == bundleID }
    }

    func effectiveMinutes(for bundleID: String) -> Int? {
        guard let r = rule(for: bundleID) else { return nil }
        guard r.enabled else { return nil }
        return r.customMinutes ?? config.defaultMinutes
    }

    func isExcluded(_ bundleID: String) -> Bool {
        config.excludedBundleIDs.contains(bundleID)
    }

    func shouldConsider(_ app: RunningAppInfo) -> Bool {
        guard !isExcluded(app.bundleID) else { return false }
        // If there's an explicit disabled rule -> never auto-quit.
        if let r = rule(for: app.bundleID), !r.enabled {
            return false
        }
        return true
    }

    func thresholdSeconds(for app: RunningAppInfo) -> TimeInterval? {
        let m = effectiveMinutes(for: app.bundleID) ?? config.defaultMinutes
        return TimeInterval(m) * 60
    }
}
