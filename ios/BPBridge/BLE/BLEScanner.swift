import CoreBluetooth
import Combine
import Foundation
import BPBridgeCore

/// 只监听 FE95 广播，从不 connect。
/// 一次测量只广播 1~2 秒，所以必须在前台、必须开 AllowDuplicates。
final class BLEScanner: NSObject, ObservableObject {
    static let serviceUUID = CBUUID(string: "FE95")

    @Published private(set) var isScanning = false
    @Published private(set) var lastError: String?
    @Published private(set) var framesSeen = 0

    private lazy var central = CBCentralManager(delegate: self, queue: .main)
    private var decoder: MiBeaconDecoder?
    private var onMeasurement: ((BPX1Measurement) -> Void)?
    private var seenKeys = Set<String>()

    var state: CBManagerState { central.state }

    func bind(decoder: MiBeaconDecoder?) {
        self.decoder = decoder
    }

    func start(onMeasurement: @escaping (BPX1Measurement) -> Void) {
        guard decoder != nil else {
            lastError = "还没有绑定血压计"
            return
        }
        guard central.state == .poweredOn else {
            lastError = Self.describe(central.state)
            central = CBCentralManager(delegate: self, queue: .main) // 触发状态刷新
            return
        }
        self.onMeasurement = onMeasurement
        seenKeys.removeAll()
        framesSeen = 0
        lastError = nil
        isScanning = true
        central.scanForPeripherals(
            withServices: [Self.serviceUUID],
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: true]
        )
    }

    func stop() {
        if central.state == .poweredOn { central.stopScan() }
        isScanning = false
        onMeasurement = nil
    }

    static func describe(_ state: CBManagerState) -> String {
        switch state {
        case .poweredOn: return "蓝牙已就绪"
        case .poweredOff: return "请先打开蓝牙"
        case .unauthorized: return "需要蓝牙权限才能接收血压计数据"
        case .unsupported: return "这台设备不支持蓝牙"
        case .resetting: return "蓝牙正在重置"
        default: return "蓝牙状态未知"
        }
    }
}

extension BLEScanner: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        objectWillChange.send()
    }

    func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        guard let decoder,
              let serviceData = advertisementData[CBAdvertisementDataServiceDataKey] as? [CBUUID: Data]
        else { return }

        for (uuid, data) in serviceData where uuid.uuidString.uppercased().contains("FE95") {
            framesSeen += 1
            do {
                let measurement = try decoder.decode(serviceData: data)
                let key = "\(measurement.rawTimestamp)-\(measurement.systolic)-\(measurement.diastolic)-\(measurement.pulse)"
                guard !seenKeys.contains(key) else { continue }
                seenKeys.insert(key)
                onMeasurement?(measurement)
                // 拿到一条就收工：同一次测量后面还会重复 6~30 帧
                stop()
            } catch MiBeaconError.decryptionFailed {
                lastError = "收到数据但无法解密，请确认绑定的是这台血压计"
            } catch {
                continue
            }
        }
    }
}
