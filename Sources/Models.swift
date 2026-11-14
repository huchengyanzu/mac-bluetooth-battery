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

    var detail: String {
        if let battery = battery { return "\(battery)%" }
        var parts: [String] = []
        if let left = left { parts.append("左 \(left)%") }
        if let right = right { parts.append("右 \(right)%") }
        if let caseLevel = caseLevel { parts.append("盒 \(caseLevel)%") }
        return parts.isEmpty ? "—" : parts.joined(separator: "  ")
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
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            let numeric = trimmed.hasSuffix("%") ? String(trimmed.dropLast()) : trimmed
            guard let v = Int(numeric.trimmingCharacters(in: .whitespaces)),
                  v > 0, v <= 100 else { return nil }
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
            let device = BatteryDevice(
                id: id,
                name: name,
                type: item["type"] as? String ?? "other",
                battery: level(item["battery"]),
                left: level(item["left"]),
                right: level(item["right"]),
                caseLevel: level(item["case"]),
                connected: item["connected"] as? Bool ?? false,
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
            if device.battery == nil, let battery = level(record["battery"]) {
                device.battery = battery
                device.source = "system_profiler"
            }
            devices[id] = device
        }

        for id in Array(devices.keys) {
            guard var device = devices[id] else { continue }
            if let uuid = device.peripheralUUID, let battery = ble[uuid], (0...100).contains(battery) {
                device.battery = battery
                device.source = "battery_service"
            }
            devices[id] = device
        }

        return Array(devices.values).sorted { a, b in
            if a.connected != b.connected { return a.connected }
            if (a.battery != nil) != (b.battery != nil) { return a.battery != nil }
            if (a.battery ?? 101) != (b.battery ?? 101) {
                return (a.battery ?? 101) < (b.battery ?? 101)
            }
            return a.name < b.name
        }
    }
}
