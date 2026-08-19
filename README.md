# AutoShut

> macOS 菜单栏小工具：**后台闲置超时的 App，自动帮你 ⌘Q 关掉。**

你有没有过这种经历——一堆 App 开了一个上午忘在后台，既占内存又费电？AutoShut 会盯着它们：**哪个 App 好一阵没切到前台、在后台闲置超过了设定的时间，就自动把它优雅退出**，并且支持给每个 App 单独设规则、加「永不关闭」例外。

英文名 AutoShut，图标是一个沙漏 ⏳ —— 闲置计时，到点自动关。

---

## 🎯 功能

- **自动关闭**：记录每个 App 最近一次切到前台的时间；若某 App 在后台持续闲置超过阈值，就相当于按下 Cmd+Q 优雅退出。
- **全局开关**：菜单栏一键启用 / 暂停（暂停时菜单栏图标会自动变为「下半沙漏」）。
- **全局默认阈值**：默认 `30` 分钟，可选 10～120 分钟。
- **按 App 单独规则**：每个 App 可单独设空闲分钟数，或停用自动关闭。
- **例外名单**：加入的 App 永远不会被自动关闭（默认含系统设置、Finder、AutoShut 自身）。
- **用 Finder 添加例外**：设置页里「从访达选择 App…」，用原生文件选择器点选要豁免的 App。
- **运行日志**：设置面板里查看每次前台切换与自动关闭的记录。
- **确认模式**（可选）：默认直接关；开起来后，关闭前会弹窗问「退出 / 保持开启 / 永不关」。
- **开机自启 + 后台常驻**：登录时自动启动，作为无 Dock 图标的辅助 App 常驻后台。

## 📦 安装

推荐直接下打包好的 **DMG**：双击 → 把 `AutoShut` 拖进「应用程序」。

> 也可自行构建（见下方「从源码构建」）。自动关闭**默认直接执行**；如果怕误关重要未保存的工作，建议在设置里打开 **确认模式**。

### 开机自启（可选）

工具自带 LaunchAgent；也可手动管理：

```sh
launchctl load ~/Library/LaunchAgents/com.tristan.AutoShut.plist    # 生效
launchctl unload ~/Library/LaunchAgents/com.tristan.AutoShut.plist  # 取消自启
```

## 🔧 从源码构建

需要 `XcodeGen`（若未装：`brew install xcodegen`）。

开箱即用的两个脚本：

```sh
# 生成发布版 .app（编译 → 清理 Finder 元数据 → ad-hoc 签名）
./build.sh Release
# 或打成可分发 DMG
./package_dmg.sh           # 产物 build/AutoShut.dmg
```

手动流程：

```sh
xcodegen generate
xcodebuild -project AutoShut.xcodeproj -scheme AutoShut -configuration Release -derivedDataPath build build
# 关键：构建目录若在 iCloud/Dropbox 里会给 app 打上 com.apple.FinderInfo 元数据，签名前务必清掉
xattr -cr build/Build/Products/Release/AutoShut.app
codesign --force --sign - --timestamp=none build/Build/Products/Release/AutoShut.app
open build/Build/Products/Release/AutoShut.app
```

> ⚠️ **遇到「Could not launch … LaunchServices」？** 多半是 app 包带了 `com.apple.FinderInfo` 之类的元数据（尤其在 iCloud / Dropbox 同步目录里构建时）。签名前先 `xattr -cr`，再用 `codesign --force --sign -` 做 ad-hoc 签名即可。`build.sh` 已自动处理这两步。

## 🗂 项目结构

```
project.yml              # XcodeGen 配置（生成 AutoShut.xcodeproj）
build.sh                 # 编译 + 清元数据 + ad-hoc 签名
package_dmg.sh           # 打成可分发 DMG
make_icon.swift          # 用沙漏 SF Symbol 渲染 App 图标（AppIcon.icns）
AutoShut/
├── AutoShutApp.swift    # 纯 AppKit 入口 + 菜单栏 NSStatusItem
├── AppMonitor.swift     # 前台跟踪 + 闲置自动关闭核心逻辑
├── AppConfig.swift      # 配置模型 + UserDefaults 持久化（含 mutate 发布）
├── SettingsView.swift   # 设置窗口（规则 / 例外 / 日志 三个 tab）
└── Assets.xcassets/     # App 图标
```

## 🔬 技术说明

- **纯 AppKit `NSStatusItem` 菜单栏**：比 SwiftUI `MenuBarExtra` 更稳，确保辅助 App 的图标一定出现在菜单栏。
- **前台跟踪**：监听 `NSWorkspace.didActivateApplicationNotification` 记录每个 App 最后一次前台时刻；后台定时器（每 10 秒）检查闲置超时的 App。
- **关闭 = 优雅退出**：用 `NSRunningApplication.terminate()`，等价 Cmd+Q；个别顽固 App 才降级 `forceTerminate()`。
- **不需要辅助功能（Accessibility）权限**：前台时间和退出都走系统公开 API。
- **配置持久化**：JSON 存 `UserDefaults`。通过 `ConfigStore.mutate { ... }` 统一变更，确保界面即时刷新（绕开「嵌套字段改动不触发 @Published」的老坑）。
- **安全起步**：启动那一刻所有已运行的 App 从「现在」起算，先给足一个完整阈值窗口，不会一上来就把后台的关掉。

## 🧰 环境

- macOS 13+
- Swift / XcodeGen / Xcode 构建

## 📄 License

[MIT](./LICENSE)
