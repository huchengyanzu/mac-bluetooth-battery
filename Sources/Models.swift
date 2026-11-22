import Foundation

struct BatteryDevice {
    let id: String
    let name: String
    var type: String
    var battery: Int?
    var left: Int?
    var right: Int?
    var caseLevel: Int?
    var connected: Bool
    var source: String
    var peripheralUUID: String?

    /// 参与菜单栏最低电量比较的代表值：优先主电量；
    /// 没有主电量的多电池设备用左右耳中较低的一侧；
    /// 连左右耳都缺失时退回充电盒电量。
    var effectiveLevel: Int? {
        guard connected else { return nil }
        if let battery = battery { return battery }
        let buds = [left, right].compactMap { $0 }
        if !buds.isEmpty { return buds.min() }
        return caseLevel
    }

    /// 状态栏显示文字：普通设备显示单个百分比；
    /// 没有主电量的多电池设备按左耳、右耳、充电盒顺序连写，中间用中点隔开。
    var statusText: String {
        guard connected else { return "—" }
        if battery != nil { return "\(effectiveLevel ?? 0)%" }
        let parts = [left, right, caseLevel]
            .compactMap { $0 }
            .map { "\($0)%" }
        return parts.isEmpty ? "—" : parts.joined(separator: "·")
    }

    var detail: String {
        guard connected else { return "—" }
        if let battery = battery { return "\(battery)%" }
        var parts: [String] = []
        if let left = left { parts.append("左 \(left)%") }
        if let right = right { parts.append("右 \(right)%") }
        if let caseLevel = caseLevel { parts.append("盒 \(caseLevel)%") }
        return parts.isEmpty ? "—" : parts.joined(separator: "  ")
    }

    /// 菜单中标注读数来源，便于区分系统公开接口与设备自报的电量。
    var sourceLabel: String {
        switch source {
        case "iobluetooth": return "蓝牙接口"
        case "system_profiler": return "系统信息"
        case "battery_service": return "BLE 电池服务"
        default: return source
        }
    }
}

enum DeviceMerger {
    static func normalizeAddress(_ raw: String) -> String {
        raw.uppercased().unicodeScalars
            .filter { CharacterSet.alphanumerics.contains($0) }
            .map { String($0) }
            .joined()
    }

    private static func level(_ value: Any?) -> Int? {
        if let number = value as? NSNumber {
            let v = number.intValue
            return (v > 0 && v <= 100) ? v : nil
        }
        if let text = value as? String {
            let digits = text.filter { $0.isNumber }
            guard let v = Int(digits), v > 0, v <= 100 else { return nil }
            return v
        }
        return nil
    }

    static func merge(io: [[String: Any]], profiler: [[String: Any]], ble: [String: Int]) -> [BatteryDevice] {
        var devices: [String: BatteryDevice] = [:]
        var nameIndex: [String: String] = [:]

        for item in io {
            let rawID = item["id"] as? String ?? item["name"] as? String ?? UUID().uuidString
            let id = normalizeAddress(rawID)
            let name = item["name"] as? String ?? "未知设备"
            let connected = item["connected"] as? Bool ?? false
            // 未连接设备可能带有陈旧 KVC 缓存，系统设置不展示这类电量。
            let device = BatteryDevice(
                id: id,
                name: name,
                type: item["type"] as? String ?? "other",
                battery: connected ? level(item["battery"]) : nil,
                left: connected ? level(item["left"]) : nil,
                right: connected ? level(item["right"]) : nil,
                caseLevel: connected ? level(item["case"]) : nil,
                connected: connected,
                source: "iobluetooth",
                peripheralUUID: (item["peripheralUUID"] as? String)?.uppercased()
            )
            devices[id] = device
            nameIndex[name.lowercased()] = id
        }

        for record in profiler {
            let address = normalizeAddress(record["address"] as? String ?? "")
            let name = record["name"] as? String ?? ""
            let matched: String? = devices[address] != nil
                ? address
                : nameIndex[name.lowercased()]
            guard let id = matched, var device = devices[id] else { continue }
            if let type = record["type"] as? String, type != "other" { device.type = type }
            // IOBluetooth 的已连接 KVC 是当前主数据；system_profiler 只在缺失时补位。
            if device.connected, device.battery == nil, let battery = level(record["battery"]) {
                device.battery = battery
                device.source = "system_profiler"
            }
            devices[id] = device
        }

        for id in Array(devices.keys) {
            guard var device = devices[id] else { continue }
            // BLE 是 IOBluetooth/system_profiler 缺失时的补充，不能无条件覆盖当前主电量。
            if device.connected, device.battery == nil,
               let uuid = device.peripheralUUID, let battery = ble[uuid], (0...100).contains(battery) {
                device.battery = battery
                device.source = "battery_service"
            }
            devices[id] = device
        }

        return Array(devices.values).sorted { a, b in
            if a.connected != b.connected { return a.connected }
            let la = a.effectiveLevel
            let lb = b.effectiveLevel
            if (la != nil) != (lb != nil) { return la != nil }
            if (la ?? 101) != (lb ?? 101) {
                return (la ?? 101) < (lb ?? 101)
            }
            return a.name < b.name
        }
    }
}
