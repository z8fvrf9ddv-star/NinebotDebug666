import Foundation
import CoreBluetooth

struct NinebotFrame {
    let header: UInt8 = 0x5A
    let version: UInt8 = 0xA5
    let sourceAddr: UInt8
    let targetAddr: UInt8
    let command: UInt8
    let payload: Data

    func encode() -> Data {
        var bytes = Data()
        bytes.append(header)
        bytes.append(version)
        let len = UInt8(min(payload.count, 255))
        bytes.append(len)
        bytes.append(sourceAddr)
        bytes.append(targetAddr)
        bytes.append(command)
        bytes.append(payload.prefix(Int(len)))

        let checksum = calcChecksum(bytes)
        bytes.append(UInt8(checksum & 0xFF))
        bytes.append(UInt8((checksum >> 8) & 0xFF))
        return bytes
    }

    private func calcChecksum(_ data: Data) -> UInt16 {
        var sum: UInt32 = 0
        for b in data {
            sum += UInt32(b)
        }
        return UInt16((~sum) & 0xFFFF)
    }
}

final class VehicleIapEngine: NSObject, ObservableObject {
    @Published var statusText: String = "未连接"
    @Published var discoveredNames: [String] = []
    @Published var progress: Double = 0.0

    private var centralManager: CBCentralManager?
    private var connectedPeripheral: CBPeripheral?
    private var writeCharacteristic: CBCharacteristic?

    override init() {
        super.init()
        centralManager = CBCentralManager(delegate: self, queue: nil)
    }

    func startScan() {
        guard let central = centralManager, central.state == .poweredOn else {
            statusText = "蓝牙未开启或不可用"
            return
        }
        discoveredNames.removeAll()
        statusText = "正在扫描车辆蓝牙..."
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
    }

    func stopScan() {
        centralManager?.stopScan()
        statusText = "已停止扫描"
    }

    func sendRawFrame(_ frame: NinebotFrame) {
        guard let peripheral = connectedPeripheral, let char = writeCharacteristic else {
            statusText = "尚未连接可写特征通道"
            return
        }
        let packet = frame.encode()
        let writeType: CBCharacteristicWriteType = char.properties.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse
        peripheral.writeValue(packet, for: char, type: writeType)
        statusText = "已发送 \(packet.count) 字节帧"
    }
}

extension VehicleIapEngine: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            statusText = "蓝牙就绪"
        case .poweredOff:
            statusText = "请先打开 iPhone 蓝牙"
        case .unauthorized:
            statusText = "缺少蓝牙权限，请检查 Info.plist"
        default:
            statusText = "蓝牙状态：\(central.state.rawValue)"
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String : Any], rssi RSSI: NSNumber) {
        let name = peripheral.name ?? (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? "未知设备"
        if !discoveredNames.contains(name) {
            discoveredNames.append(name)
        }
        if name.localizedCaseInsensitiveContains("ninebot") || name.localizedCaseInsensitiveContains("segway") || name.localizedCaseInsensitiveContains("nb") {
            connectedPeripheral = peripheral
            statusText = "发现设备：\(name)，正在连接..."
            central.stopScan()
            peripheral.delegate = self
            central.connect(peripheral, options: nil)
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        statusText = "已连接 \(peripheral.name ?? "车辆")，正在发现服务..."
        peripheral.discoverServices(nil)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        statusText = "连接失败：\(error?.localizedDescription ?? "未知错误")"
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        connectedPeripheral = nil
        writeCharacteristic = nil
        statusText = "已断开连接"
    }
}

extension VehicleIapEngine: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard error == nil, let services = peripheral.services else {
            statusText = "服务发现失败"
            return
        }
        for service in services {
            peripheral.discoverCharacteristics(nil, for: service)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard error == nil, let chars = service.characteristics else { return }
        for char in chars {
            if char.properties.contains(.write) || char.properties.contains(.writeWithoutResponse) {
                writeCharacteristic = char
                statusText = "就绪，特征 UUID：\(char.uuid.uuidString)"
            }
            if char.properties.contains(.notify) {
                peripheral.setNotifyValue(true, for: char)
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard error == nil, let data = characteristic.value else { return }
        statusText = "收到回复 \(data.count) 字节"
    }
}
