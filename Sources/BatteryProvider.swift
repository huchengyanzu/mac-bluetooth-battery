import Foundation
import CoreBluetooth

enum SystemProfilerSource {
    private static func mapType(_ minor: String) -> String {
        switch minor.lowercased() {
        case "keyboard": return "keyboard"
        case "mouse", "trackpad": return "mouse"
        case "headset", "headphones", "headphone": return "headset"
        case "speaker": return "speaker"
        case "watch": return "watch"
        default: return "other"
        }
    }

    static func fetch() -> [[String: Any]] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        process.arguments = ["SPBluetoothDataType", "-json"]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = Pipe()
        do { try process.run() } catch { return [] }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        guard let object = try? JSONSerialization.jsonObject(with: data),
              let root = object as? [String: Any],
              let items = root["SPBluetoothDataType"] as? [[String: Any]],
              let first = items.first else { return [] }

        var records: [[String: Any]] = []
        for key in ["device_connected", "device_not_connected"] {
            guard let list = first[key] as? [[String: Any]] else { continue }
            for entry in list {
                for (name, value) in entry {
                    guard let info = value as? [String: Any] else { continue }
                    records.append([
                        "name": name,
                        "address": info["device_address"] as? String ?? "",
                        "battery": info["device_batteryLevelMain"] as? String ?? "",
                        "connected": key == "device_connected",
                        "type": mapType(info["device_minorType"] as? String ?? "")
                    ])
                }
            }
        }
        return records
    }
}

final class BLEBatteryReader: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    private let batteryService = CBUUID(string: "180F")
    private let batteryLevel = CBUUID(string: "2A19")
    private var central: CBCentralManager!
    private var targets: Set<String> = []
    private var peripherals: [String: CBPeripheral] = [:]
    private var characteristics: [String: CBCharacteristic] = [:]
    private(set) var levels: [String: Int] = [:]
    var onUpdate: (() -> Void)?

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: DispatchQueue.main)
    }

    func setTargets(_ uuidStrings: [String]) {
        let nextTargets = Set(uuidStrings.map { $0.uppercased() })
        let removed = targets.subtracting(nextTargets)
        for key in removed { forget(key) }
        targets = nextTargets
        if !removed.isEmpty { onUpdate?() }
        if central.state == .poweredOn { attach() }
    }

    func refresh() {
        guard central.state == .poweredOn else { return }
        attach()
        for (key, peripheral) in peripherals {
            guard targets.contains(key) else { continue }
            if peripheral.state == .connected, let characteristic = characteristics[key] {
                peripheral.readValue(for: characteristic)
            } else if peripheral.state != .connected {
                central.connect(peripheral, options: nil)
            }
        }
    }

    private func attach() {
        let identifiers = targets.compactMap { UUID(uuidString: $0) }
        guard !identifiers.isEmpty else { return }
        for peripheral in central.retrievePeripherals(withIdentifiers: identifiers) {
            let key = peripheral.identifier.uuidString.uppercased()
            guard targets.contains(key) else { continue }
            if peripherals[key] != nil { continue }
            peripherals[key] = peripheral
            peripheral.delegate = self
            if peripheral.state == .connected {
                peripheral.discoverServices([batteryService])
            } else {
                central.connect(peripheral, options: nil)
            }
        }
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        if central.state == .poweredOn { attach(); refresh() }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        peripheral.delegate = self
        peripheral.discoverServices([batteryService])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        // 设备由系统独占时保持已缓存的读数，不干扰连接。
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        let key = peripheral.identifier.uuidString.uppercased()
        forget(key)
        onUpdate?()
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let service = peripheral.services?.first(where: { $0.uuid == batteryService }) else { return }
        peripheral.discoverCharacteristics([batteryLevel], for: service)
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard let characteristic = service.characteristics?.first(where: { $0.uuid == batteryLevel }) else { return }
        let key = peripheral.identifier.uuidString.uppercased()
        characteristics[key] = characteristic
        peripheral.readValue(for: characteristic)
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        let key = peripheral.identifier.uuidString.uppercased()
        guard error == nil, characteristic.uuid == batteryLevel,
              let data = characteristic.value, data.count == 1,
              let value = data.first else {
            if error != nil {
                levels[key] = nil
                onUpdate?()
            }
            return
        }
        let percent = Int(value)
        guard (0...100).contains(percent) else { return }
        levels[key] = percent
        onUpdate?()
    }

    private func forget(_ key: String) {
        levels[key] = nil
        characteristics[key] = nil
        peripherals[key] = nil
    }
}

final class BatteryProvider {
    private let collectQueue = DispatchQueue(label: "local.btbattery.collect")
    private var ioItems: [[String: Any]] = []
    private var profilerItems: [[String: Any]] = []
    private var timer: Timer?
    let ble = BLEBatteryReader()
    var onUpdate: (([BatteryDevice]) -> Void)?
    var interval: TimeInterval = 60 {
        didSet { schedule() }
    }

    func start() {
        ble.onUpdate = { [weak self] in self?.emit() }
        schedule()
        refresh()
    }

    func refresh() {
        let items = BTCollectPairedDevices() ?? []
        ioItems = items
        let connectedUUIDs = items.compactMap { item -> String? in
            guard item["connected"] as? Bool == true else { return nil }
            return item["peripheralUUID"] as? String
        }
        ble.setTargets(connectedUUIDs)
        ble.refresh()
        emit()

        collectQueue.async { [weak self] in
            let records = SystemProfilerSource.fetch()
            DispatchQueue.main.async {
                self?.profilerItems = records
                self?.emit()
            }
        }
    }

    func snapshot() -> [BatteryDevice] {
        DeviceMerger.merge(io: ioItems, profiler: profilerItems, ble: ble.levels)
    }

    private func emit() {
        onUpdate?(snapshot())
    }

    private func schedule() {
        timer?.invalidate()
        let timer = Timer.scheduledTimer(withTimeInterval: max(30, interval), repeats: true) { [weak self] _ in
            self?.refresh()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }
}
