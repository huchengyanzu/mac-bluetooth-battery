import Foundation
import AppKit

final class Preferences {
    static let shared = Preferences()
    private let defaults = UserDefaults.standard

    var interval: TimeInterval {
        get {
            let value = defaults.double(forKey: "refreshInterval")
            return value > 0 ? value : 60
        }
        set { defaults.set(newValue, forKey: "refreshInterval") }
    }

    var displayMode: String {
        get { defaults.string(forKey: "displayMode") ?? "compact" }
        set { defaults.set(newValue, forKey: "displayMode") }
    }

    var threshold: Int {
        get {
            let value = defaults.integer(forKey: "lowThreshold")
            return value > 0 ? value : 20
        }
        set { defaults.set(newValue, forKey: "lowThreshold") }
    }
}

enum LaunchAgent {
    static let label = "local.mac-bluetooth-battery.status"
    static var plistURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/\(label).plist")
    }

    static func isEnabled() -> Bool {
        FileManager.default.fileExists(atPath: plistURL.path)
    }

    static func setEnabled(_ enabled: Bool) {
        let uid = getuid()
        if enabled {
            let config: [String: Any] = [
                "Label": label,
                "ProgramArguments": ["/usr/bin/open", "-a", Bundle.main.bundlePath],
                "RunAtLoad": true
            ]
            if let data = try? PropertyListSerialization.data(fromPropertyList: config,
                                                              format: .xml, options: 0) {
                try? data.write(to: plistURL, options: .atomic)
            }
            run(["bootstrap", "gui/\(uid)", plistURL.path])
        } else {
            run(["bootout", "gui/\(uid)", plistURL.path])
            try? FileManager.default.removeItem(at: plistURL)
        }
    }

    private static func run(_ arguments: [String]) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        process.arguments = arguments
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        try? process.run()
    }
}

final class StatusBarController: NSObject {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let menu = NSMenu()
    private let provider = BatteryProvider()
    private var devices: [BatteryDevice] = []
    private var lastUpdate = Date()
    private let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()

    func start() {
        statusItem.button?.font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .medium)
        statusItem.menu = menu
        provider.onUpdate = { [weak self] devices in
            self?.devices = devices
            self?.lastUpdate = Date()
            self?.updateTitle()
            self?.rebuildMenu()
        }
        provider.interval = Preferences.shared.interval
        provider.start()
        updateTitle()
        rebuildMenu()
    }

    private func lowestConnected() -> BatteryDevice? {
        devices.filter { $0.connected && $0.effectiveLevel != nil }
            .min { ($0.effectiveLevel ?? 101) < ($1.effectiveLevel ?? 101) }
    }

    private func updateTitle() {
        guard let button = statusItem.button else { return }
        let lowest = lowestConnected()
        let level = lowest?.effectiveLevel
        button.image = DeviceIcon.image(for: lowest?.type ?? "other", size: 18)

        switch Preferences.shared.displayMode {
        case "icon":
            button.title = ""
        case "all":
            let values = devices.filter { $0.connected && $0.effectiveLevel != nil }
                .map { $0.statusText }
            button.title = values.isEmpty ? "" : " " + values.joined(separator: " ")
        default:
            button.title = lowest.map { " " + $0.statusText } ?? " —"
        }

        button.toolTip = lowest.map { "电量最低：\(DeviceIcon.label(for: $0.type)) \($0.name) \($0.detail)" } ?? "蓝牙设备电量"
        if let level = level, level <= Preferences.shared.threshold {
            button.contentTintColor = .systemRed
        } else {
            button.contentTintColor = nil
        }
        button.imagePosition = .imageLeading
    }

    private func deviceItem(_ device: BatteryDevice, active: Bool) -> NSMenuItem {
        let status = active ? "" : "  未连接"
        let sourceSuffix = active && device.effectiveLevel != nil ? "   \(device.sourceLabel)" : ""
        let text = "\(device.name)\(status)      \(device.detail)\(sourceSuffix)"
        let item = NSMenuItem(title: text, action: nil, keyEquivalent: "")
        item.image = DeviceIcon.image(for: device.type, size: 16)
        let color: NSColor
        if !active {
            color = .secondaryLabelColor
        } else if (device.effectiveLevel ?? 100) <= Preferences.shared.threshold {
            color = .systemRed
        } else {
            color = .labelColor
        }
        let attributed = NSMutableAttributedString(string: text, attributes: [
            .foregroundColor: color,
            .font: NSFont.systemFont(ofSize: 13)
        ])
        if !sourceSuffix.isEmpty {
            let nsText = text as NSString
            let range = NSRange(location: nsText.length - (sourceSuffix as NSString).length,
                                length: (sourceSuffix as NSString).length)
            attributed.addAttributes([
                .foregroundColor: NSColor.secondaryLabelColor,
                .font: NSFont.systemFont(ofSize: 11)
            ], range: range)
        }
        item.attributedTitle = attributed
        let note = device.source == "battery_service"
            ? "\n该数值由设备经 BLE 电池服务上报，可能与系统设置显示不同"
            : ""
        item.toolTip = "\(DeviceIcon.label(for: device.type)) · 数据来源：\(device.sourceLabel)\(note)"
        return item
    }

    private func actionItem(_ title: String, _ key: String, checked: Bool = false) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: #selector(changeSetting(_:)), keyEquivalent: "")
        item.target = self
        item.representedObject = key
        item.state = checked ? .on : .off
        return item
    }

    private func submenuItem(_ title: String, entries: [(String, String)], current: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let submenu = NSMenu()
        for (label, value) in entries {
            submenu.addItem(actionItem(label, value, checked: current == value))
        }
        item.submenu = submenu
        return item
    }

    private func rebuildMenu() {
        menu.removeAllItems()

        let header = NSMenuItem(title: "蓝牙设备电量", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        let updated = NSMenuItem(title: "更新于 \(formatter.string(from: lastUpdate))",
                                 action: nil, keyEquivalent: "")
        updated.isEnabled = false
        menu.addItem(updated)
        let sourceHint = NSMenuItem(title: "数值后标注来源；可能与系统设置不同", action: nil, keyEquivalent: "")
        sourceHint.isEnabled = false
        menu.addItem(sourceHint)
        menu.addItem(.separator())

        let connected = devices.filter { $0.connected }
        if connected.isEmpty {
            let empty = NSMenuItem(title: "暂无已连接的蓝牙设备", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            menu.addItem(empty)
        } else {
            for device in connected { menu.addItem(deviceItem(device, active: true)) }
        }

        menu.addItem(.separator())
        let others = devices.filter { !$0.connected }
        let othersHeader = NSMenuItem(title: "其他已配对设备 (\(others.count))",
                                      action: nil, keyEquivalent: "")
        othersHeader.isEnabled = false
        menu.addItem(othersHeader)
        for device in others { menu.addItem(deviceItem(device, active: false)) }

        menu.addItem(.separator())
        menu.addItem(actionItem("立即刷新", "refresh"))
        menu.addItem(submenuItem("状态栏显示", entries: [
            ("紧凑 · 只显示最低电量", "mode:compact"),
            ("展开 · 显示所有百分比", "mode:all"),
            ("仅图标", "mode:icon")
        ], current: "mode:" + Preferences.shared.displayMode))
        menu.addItem(submenuItem("刷新间隔", entries: [
            ("30 秒", "interval:30"),
            ("1 分钟", "interval:60"),
            ("2 分钟", "interval:120"),
            ("5 分钟", "interval:300")
        ], current: "interval:" + String(Int(Preferences.shared.interval))))
        menu.addItem(submenuItem("低电量阈值", entries: [
            ("10%", "threshold:10"),
            ("20%", "threshold:20"),
            ("30%", "threshold:30")
        ], current: "threshold:" + String(Preferences.shared.threshold)))
        menu.addItem(actionItem("开机自动启动", "login", checked: LaunchAgent.isEnabled()))
        menu.addItem(actionItem("打开蓝牙设置", "prefs"))
        menu.addItem(actionItem("退出", "quit"))
    }

    @objc private func changeSetting(_ sender: NSMenuItem) {
        guard let key = sender.representedObject as? String else { return }
        switch key {
        case "refresh":
            provider.refresh()
        case "login":
            LaunchAgent.setEnabled(!LaunchAgent.isEnabled())
        case "prefs":
            if let url = URL(string: "x-apple.systempreferences:com.apple.Bluetooth-Settings.extension") {
                NSWorkspace.shared.open(url)
            }
        case "quit":
            NSApp.terminate(nil)
        default:
            if key.hasPrefix("mode:") {
                Preferences.shared.displayMode = String(key.dropFirst("mode:".count))
            } else if key.hasPrefix("interval:") {
                let value = Double(String(key.dropFirst("interval:".count))) ?? 60
                Preferences.shared.interval = value
                provider.interval = value
            } else if key.hasPrefix("threshold:") {
                Preferences.shared.threshold = Int(String(key.dropFirst("threshold:".count))) ?? 20
            }
        }
        updateTitle()
        rebuildMenu()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let controller = StatusBarController()

    func applicationDidFinishLaunching(_ notification: Notification) {
        controller.start()
    }
}

let application = NSApplication.shared
let delegate = AppDelegate()
application.delegate = delegate
application.setActivationPolicy(.accessory)
application.run()
