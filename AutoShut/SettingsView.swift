import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject private var config: ConfigStore
    @EnvironmentObject private var monitor: AppMonitor
    @State private var selectedTab: String = "rules"

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $selectedTab) {
                Text("规则").tag("rules")
                Text("例外").tag("exceptions")
                Text("运行日志").tag("log")
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(8)

            Divider()

            Group {
                switch selectedTab {
                case "rules": RulesTab()
                case "exceptions": ExceptionsTab()
                default: LogTab()
                }
            }
            .frame(minWidth: 480, minHeight: 360)
        }
        .frame(minWidth: 520, minHeight: 440)
    }
}

// MARK: - Rules Tab

private struct RulesTab: View {
    @EnvironmentObject private var config: ConfigStore
    @EnvironmentObject private var monitor: AppMonitor

    @State private var showAddSheet: Bool = false
    @State private var showNote: Bool = false
    @State private var candidates: [(bundleID: String, name: String)] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Toggle("启用自动关闭", isOn: Binding(
                    get: { config.config.isEnabled },
                    set: { newVal in config.mutate { $0.isEnabled = newVal } }
                ))
                .font(.headline)
                Spacer()
            }

            HStack(spacing: 8) {
                Text("默认空闲时间")
                Picker("", selection: Binding(
                    get: { config.config.defaultMinutes },
                    set: { newMin in config.mutate { $0.defaultMinutes = newMin } }
                )) {
                    ForEach([10, 15, 20, 30, 45, 60, 90, 120], id: \.self) { m in
                        Text("\(m) 分钟").tag(m)
                    }
                }
                .pickerStyle(.menu)
                Spacer()
            }
            .padding(.bottom, 4)

            Divider()

            HStack {
                Text("按 App 设置")
                    .font(.subheadline.bold())
                Spacer()
                Button("添加当前 App") {
                    prepareAddRulePicker()
                }
            }

            List {
                ForEach(config.config.rules) { rule in
                    RuleRow(rule: rule)
                }
                .onDelete { indexSet in
                    config.mutate { $0.rules.remove(atOffsets: indexSet) }
                }
            }
            .listStyle(.inset)

            Text("提示：若某 App 没有单独规则，则按「默认空闲时间」处理。")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding()
        .sheet(isPresented: $showAddSheet) {
            AddRuleSheet(candidates: candidates) { chosen in
                config.mutate {
                    $0.rules.append(AppRule(bundleID: chosen.bundleID,
                                            appName: chosen.name,
                                            enabled: true,
                                            customMinutes: $0.defaultMinutes))
                }
            }
        }
        .alert("提示", isPresented: $showNote) {
            Button("好") {}
        } message: {
            Text("当前没有可添加的新 App（都已存在于列表，或未运行）。")
        }
    }

    private func prepareAddRulePicker() {
        monitor.refreshRunningApps()
        let runningApps = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.bundleIdentifier != nil }
            .compactMap { app -> (bundleID: String, name: String)? in
                guard let b = app.bundleIdentifier else { return nil }
                return (b, app.localizedName ?? b)
            }
        let existing = Set(config.config.rules.map { $0.bundleID })
        candidates = runningApps.filter { !existing.contains($0.bundleID) }
        if candidates.isEmpty {
            showNote = true
        } else {
            showAddSheet = true
        }
    }
}

/// Non-blocking chooser for adding a per-app rule.
private struct AddRuleSheet: View {
    let candidates: [(bundleID: String, name: String)]
    let onPick: ((bundleID: String, name: String)) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var selected: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("选择要添加规则的 App")
                .font(.headline)
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(candidates, id: \.bundleID) { c in
                        Button {
                            selected = c.bundleID
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(c.name).font(.body)
                                    Text(c.bundleID).font(.caption).foregroundColor(.secondary)
                                }
                                Spacer()
                                if selected == c.bundleID {
                                    Image(systemName: "checkmark")
                                }
                            }
                            .padding(6)
                            .contentShape(Rectangle())
                            .background(selected == c.bundleID
                                ? Color.accentColor.opacity(0.15)
                                : Color.clear)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(width: 360, height: 300)
            HStack {
                Spacer()
                Button("取消") { dismiss() }
                Button("添加") {
                    if let s = selected, let c = candidates.first(where: { $0.bundleID == s }) {
                        onPick((c.bundleID, c.name))
                    }
                    dismiss()
                }
                .disabled(selected == nil)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding()
    }
}

private struct RuleRow: View {
    @EnvironmentObject private var config: ConfigStore
    let rule: AppRule

    var body: some View {
        HStack {
            Toggle("", isOn: Binding(
                get: { rule.enabled },
                set: { newVal in
                    config.mutate { cfg in
                        if let i = cfg.rules.firstIndex(where: { $0.id == rule.id }) {
                            cfg.rules[i].enabled = newVal
                        }
                    }
                }
            ))
            .labelsHidden()

            VStack(alignment: .leading, spacing: 1) {
                Text(rule.appName)
                    .font(.body)
                Text(rule.bundleID)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            Spacer()

            Picker("", selection: Binding(
                get: { rule.customMinutes ?? config.config.defaultMinutes },
                set: { newMin in
                    config.mutate { cfg in
                        if let i = cfg.rules.firstIndex(where: { $0.id == rule.id }) {
                            cfg.rules[i].customMinutes = newMin
                        }
                    }
                }
            )) {
                ForEach([10, 15, 20, 30, 45, 60, 90, 120], id: \.self) { m in
                    Text("\(m) 分钟").tag(m)
                }
            }
            .pickerStyle(.menu)
            .frame(maxWidth: 110)
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Exceptions Tab

private struct ExceptionsTab: View {
    @EnvironmentObject private var config: ConfigStore

    @State private var showNote: Bool = false
    @State private var noteText: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("永不自动关闭的 App")
                .font(.subheadline.bold())
            HStack {
                Button {
                    pickFromFinder()
                } label: {
                    Label("从访达选择 App…", systemImage: "folder")
                }
                Text("选择后将以该 App 加入例外名单。")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Spacer()
            }

            List {
                ForEach(Array(config.config.excludedBundleIDs).sorted(), id: \.self) { bid in
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(displayName(for: bid))
                            Text(bid)
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                    }
                    .contextMenu {
                        Button("移除", role: .destructive) { remove(bid) }
                    }
                }
                .onDelete { indexSet in
                    let items = Array(config.config.excludedBundleIDs).sorted()
                    for i in indexSet where i < items.count {
                        remove(items[i])
                    }
                }
            }
            .listStyle(.inset)
        }
        .padding()
        .alert("提示", isPresented: $showNote) {
            Button("好") {}
        } message: {
            Text(noteText)
        }
    }

    private func displayName(for bid: String) -> String {
        if let app = NSWorkspace.shared.runningApplications
            .first(where: { $0.bundleIdentifier == bid }) {
            return app.localizedName ?? bid
        }
        return bid.components(separatedBy: ".").last.map { $0.capitalized } ?? bid
    }

    private func remove(_ bid: String) {
        config.mutate { $0.excludedBundleIDs.remove(bid) }
    }

    /// Open the native Finder picker so the user can tap an .app bundle.
    private func pickFromFinder() {
        let panel = NSOpenPanel()
        panel.title = "选择要加入例外的 App"
        panel.message = "点选一个应用程序（.app）加入「永不自动关闭」名单。"
        panel.prompt = "添加为例外"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        panel.treatsFilePackagesAsDirectories = false

        guard panel.runModal() == .OK else { return }

        let selected = panel.urls.compactMap { bundleID(for: $0) }
        guard !selected.isEmpty else {
            noteText = "所选文件不是有效的 App（缺少 Bundle ID）。"
            showNote = true
            return
        }
        config.mutate { cfg in
            for bid in selected { cfg.excludedBundleIDs.insert(bid) }
        }
    }

    /// Read CFBundleIdentifier from an .app bundle's Info.plist.
    private func bundleID(for appURL: URL) -> String? {
        let plistURL = appURL.appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: plistURL),
              let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              let dict = plist as? [String: Any],
              let bid = dict["CFBundleIdentifier"] as? String,
              !bid.isEmpty else { return nil }
        return bid
    }
}

// MARK: - Log Tab

private struct LogTab: View {
    @EnvironmentObject private var monitor: AppMonitor

    var body: some View {
        ScrollViewReader { _ in
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    if monitor.recentActivity.isEmpty {
                        Text("暂无记录")
                            .foregroundColor(.secondary)
                            .padding()
                    } else {
                        ForEach(Array(monitor.recentActivity.enumerated()), id: \.offset) { _, line in
                            Text(line)
                                .font(.system(.footnote, design: .monospaced))
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                .padding()
            }
        }
    }
}
