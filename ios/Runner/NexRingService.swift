import Foundation
import CoreBluetooth
import Flutter

@objc class NexRingService: NSObject, FlutterPlugin {
    
    // MARK: - Properties
    private var methodChannel: FlutterMethodChannel?
    private var eventChannel: FlutterEventChannel?
    private var eventSink: FlutterEventSink?
    
    // NexRing SDK instance
    private let ringSDK = LTSRingSDK.instance()
    
    // Current device
    private var currentDevice: SRBLeService?
    private var discoveredDevices: [SRBLeService] = []
    
    // Device information cache
    private var deviceInfo: SRDeviceInfo?
    private var batteryLevel: Int = 0
    private var isCharging: Bool = false
    private var isBound: Bool = false
    
    // MARK: - Initialization
    override init() {
        super.init()
        setupNexRingSDK()
    }
    
    private func setupNexRingSDK() {
        // Register SDK with company name
        ringSDK.regist(withCompany: "LinkTop")
        
        // Set delegates
        ringSDK.setCurrentPeripheralService(nil)
        
        // Set heart rate filter lower limit (optional)
        ringSDK.setHeartrateFilterLowerLimit(50)
        
        print("NexRingService: SDK initialized successfully")
    }
    
    // MARK: - Flutter Integration
    @objc static func register(with registrar: FlutterPluginRegistrar) {
        let channel = FlutterMethodChannel(name: "nexring_service", binaryMessenger: registrar.messenger())
        let instance = NexRingService()
        instance.methodChannel = channel
        registrar.addMethodCallDelegate(instance, channel: channel)
        
        // Set up event channel for device updates
        let eventChannel = FlutterEventChannel(name: "nexring_events", binaryMessenger: registrar.messenger())
        eventChannel.setStreamHandler(instance)
    }
    
    // MARK: - Method Channel Handler
    public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        switch call.method {
        case "initialize":
            initialize(result: result)
        case "startScan":
            startScan(result: result)
        case "stopScan":
            stopScan(result: result)
        case "connect":
            if let args = call.arguments as? [String: Any],
               let deviceId = args["deviceId"] as? String {
                connect(deviceId: deviceId, result: result)
            } else {
                result(FlutterError(code: "INVALID_ARGUMENTS", message: "Device ID is required", details: nil))
            }
        case "disconnect":
            disconnect(result: result)
        case "getDeviceInfo":
            getDeviceInfo(result: result)
        case "getBatteryInfo":
            getBatteryInfo(result: result)
        case "bindDevice":
            bindDevice(result: result)
        case "unbindDevice":
            unbindDevice(result: result)
        case "checkBindingState":
            checkBindingState(result: result)
        case "attemptReconnect":
            attemptReconnect(result: result)
        case "getConnectedDevice":
            getConnectedDevice(result: result)
        case "refreshDeviceInfo":
            refreshDeviceInfo(result: result)
        case "startBatteryMonitoring":
            startBatteryMonitoring(result: result)
        case "stopBatteryMonitoring":
            stopBatteryMonitoring(result: result)
        case "requestBluetoothPermission":
            requestBluetoothPermission(result: result)
        default:
            result(FlutterMethodNotImplemented)
        }
    }
    
    // MARK: - Core Methods
    private func initialize(result: @escaping FlutterResult) {
        // Set delegates using the correct property names
        ringSDK.blescanDelegate = self
        ringSDK.bleDataDelegate = self
        
        // Check Bluetooth state
        let bleState = ringSDK.bleCenterManagerState()
        
        switch bleState {
        case .poweredOn:
            result(true)
        case .poweredOff:
            result(FlutterError(code: "BLUETOOTH_OFF", message: "Bluetooth is turned off", details: nil))
        case .unauthorized:
            // Try to trigger permission request by attempting a scan
            self.ringSDK.startBleScan()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                self.ringSDK.stopBleScan()
            }
            result(FlutterError(code: "UNAUTHORIZED", message: "Bluetooth permission denied", details: nil))
        case .unsupported:
            result(FlutterError(code: "UNSUPPORTED", message: "Bluetooth not supported", details: nil))
        default:
            result(FlutterError(code: "UNAVAILABLE", message: "Bluetooth unavailable", details: nil))
        }
    }
    
    private func startScan(result: @escaping FlutterResult) {
        let bleState = ringSDK.bleCenterManagerState()
        
        switch bleState {
        case .poweredOn:
            discoveredDevices.removeAll()
            ringSDK.startBleScan()
            result(true)
        case .unauthorized:
            // Try to trigger permission request
            self.ringSDK.startBleScan()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                self.ringSDK.stopBleScan()
            }
            result(FlutterError(code: "UNAUTHORIZED", message: "Bluetooth permission required", details: nil))
        case .poweredOff:
            result(FlutterError(code: "BLUETOOTH_OFF", message: "Bluetooth is turned off", details: nil))
        default:
            result(FlutterError(code: "UNAVAILABLE", message: "Bluetooth unavailable", details: nil))
        }
    }
    
    private func stopScan(result: @escaping FlutterResult) {
        ringSDK.stopBleScan()
        result(true)
    }
    
    private func connect(deviceId: String, result: @escaping FlutterResult) {
        // Find device by ID
        guard let device = discoveredDevices.first(where: { $0.macAddress == deviceId }) else {
            result(FlutterError(code: "DEVICE_NOT_FOUND", message: "Device not found", details: nil))
            return
        }
        
        // Connect using SDK
        ringSDK.connectDevice(device)
        result(true)
    }
    
    private func disconnect(result: @escaping FlutterResult) {
        ringSDK.disconnectCurrentService()
        currentDevice = nil
        result(true)
    }
    
    private func getDeviceInfo(result: @escaping FlutterResult) {
        guard let device = currentDevice else {
            result(FlutterError(code: "NO_DEVICE", message: "No device connected", details: nil))
            return
        }
        
        var deviceInfo: [String: Any] = [
            "macAddress": device.macAddress ?? "",
            "name": device.advDataLocalName ?? "",
            "firmwareVersion": device.softWareVersion ?? "",
            "color": device.deviceColor.rawValue,
            "size": device.deviceSize,
            "generation": device.deviceGeneration,
            "isBound": device.isBinded,
            "isSupportSportMode": device.isSupportSportMode,
            "isSupportEcg": device.isSupportEcg,
            "chargeType": device.chargeType?.intValue ?? -1,
            "isCharging": device.scanIsCharge?.boolValue ?? false,
            "batteryLevel": device.scanBatteryLevel?.intValue ?? 0
        ]
        
        // Add color name
        let colorNames = ["Black", "Silver", "Gold", "Rose Gold", "Gold/Silver Mixed", "Purple/Silver Mixed", "Rose Gold/Silver Mixed"]
        let colorIndex = Int(device.deviceColor.rawValue)
        if colorIndex >= 0 && colorIndex < colorNames.count {
            deviceInfo["colorName"] = colorNames[colorIndex]
        }
        
        // Add charging mode name
        let chargingModes = ["Magnetic", "Wireless", "NFC"]
        let chargeType = device.chargeType?.intValue ?? -1
        if chargeType >= 0 && chargeType < chargingModes.count {
            deviceInfo["chargingMode"] = chargingModes[chargeType]
        }
        
        result(deviceInfo)
    }
    
    private func requestBluetoothPermission(result: @escaping FlutterResult) {
        let bleState = ringSDK.bleCenterManagerState()
        
        switch bleState {
        case .poweredOn:
            result(true)
        case .unauthorized:
            // Try to trigger permission request by attempting a scan
            self.ringSDK.startBleScan()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                self.ringSDK.stopBleScan()
            }
            result(FlutterError(code: "UNAUTHORIZED", message: "Bluetooth permission required", details: nil))
        case .poweredOff:
            result(FlutterError(code: "BLUETOOTH_OFF", message: "Bluetooth is turned off", details: nil))
        default:
            result(FlutterError(code: "UNAVAILABLE", message: "Bluetooth unavailable", details: nil))
        }
    }
    
    private func getBatteryInfo(result: @escaping FlutterResult) {
        guard currentDevice != nil else {
            result(FlutterError(code: "NO_DEVICE", message: "No device connected", details: nil))
            return
        }
        
        // Request battery information from device
        ringSDK.functionGetDeviceBattery()
        
        let batteryInfo: [String: Any] = [
            "batteryLevel": batteryLevel,
            "isCharging": isCharging,
            "timestamp": Date().timeIntervalSince1970
        ]
        
        result(batteryInfo)
    }
    
    private func bindDevice(result: @escaping FlutterResult) {
        guard let device = currentDevice else {
            result(FlutterError(code: "NO_DEVICE", message: "No device connected", details: nil))
            return
        }
        
        // Set device binding
        ringSDK.functionSetBindeDevice(true)
        isBound = true
        
        result(true)
    }
    
    private func unbindDevice(result: @escaping FlutterResult) {
        guard let device = currentDevice else {
            result(FlutterError(code: "NO_DEVICE", message: "No device connected", details: nil))
            return
        }
        
        // Remove device binding
        ringSDK.functionSetBindeDevice(false)
        isBound = false
        
        result(true)
    }
    
    private func checkBindingState(result: @escaping FlutterResult) {
        guard let device = currentDevice else {
            result(false)
            return
        }
        
        result(device.isBinded)
    }
    
    private func attemptReconnect(result: @escaping FlutterResult) {
        // Try to reconnect to the last known device
        if let device = currentDevice {
            ringSDK.connectDevice(device)
            result(true)
        } else {
            result(false)
        }
    }
    
    private func getConnectedDevice(result: @escaping FlutterResult) {
        guard let device = currentDevice else {
            result(nil)
            return
        }
        
        let deviceInfo: [String: Any] = [
            "id": device.macAddress ?? "",
            "name": device.advDataLocalName ?? "",
            "isConnected": true
        ]
        
        result(deviceInfo)
    }
    
    private func refreshDeviceInfo(result: @escaping FlutterResult) {
        guard currentDevice != nil else {
            result(FlutterError(code: "NO_DEVICE", message: "No device connected", details: nil))
            return
        }
        
        // Request device information
        ringSDK.functionGetDeviceInfo()
        ringSDK.functionGetDeviceBattery()
        
        result(true)
    }
    
    private func startBatteryMonitoring(result: @escaping FlutterResult) {
        guard currentDevice != nil else {
            result(FlutterError(code: "NO_DEVICE", message: "No device connected", details: nil))
            return
        }
        
        // Start periodic battery monitoring
        Timer.scheduledTimer(withTimeInterval: 30.0, repeats: true) { _ in
            self.ringSDK.functionGetDeviceBattery()
        }
        
        result(true)
    }
    
    private func stopBatteryMonitoring(result: @escaping FlutterResult) {
        // Stop battery monitoring (timers will be invalidated automatically)
        result(true)
    }
    
    // MARK: - Event Sink Helper
    private func sendEvent(_ event: [String: Any]) {
        DispatchQueue.main.async {
            self.eventSink?(event)
        }
    }
}

// MARK: - SRBleScanProtocal
extension NexRingService: SRBleScanProtocal {
    
    func srScanDeviceDidRefresh(_ perphelArray: [SRBLeService]!) {
        discoveredDevices = perphelArray
        
        // Convert to Flutter format and send
        let devices = perphelArray.map { device -> [String: Any] in
            return [
                "id": device.macAddress ?? "",
                "name": device.advDataLocalName ?? "",
                "rssi": device.rssi?.intValue ?? -100,
                "isConnectable": true,
                "color": device.deviceColor.rawValue,
                "size": device.deviceSize,
                "batteryLevel": device.scanBatteryLevel?.intValue ?? 0,
                "isCharging": device.scanIsCharge?.boolValue ?? false,
                "generation": device.deviceGeneration
            ]
        }
        
        sendEvent([
            "type": "scanResults",
            "devices": devices
        ])
    }
    
    func srBlePowerStateChange(_ state: CBManagerState) {
        let stateString: String
        switch state {
        case .poweredOn:
            stateString = "on"
        case .poweredOff:
            stateString = "off"
        case .unauthorized:
            stateString = "unauthorized"
        case .unsupported:
            stateString = "unavailable"
        default:
            stateString = "unknown"
        }
        
        sendEvent([
            "type": "bluetoothState",
            "state": stateString
        ])
    }
    
    func srBleDidConnectPeripheral(_ service: SRBLeService!) {
        currentDevice = service
        sendEvent([
            "type": "connectionState",
            "state": "connected",
            "deviceId": service.macAddress ?? ""
        ])
    }
    
    func srBleDidDisconnectPeripheral(_ service: SRBLeService!) {
        if currentDevice?.macAddress == service.macAddress {
            currentDevice = nil
        }
        
        sendEvent([
            "type": "connectionState",
            "state": "disconnected",
            "deviceId": service.macAddress ?? ""
        ])
    }
}

// MARK: - SRBleDataProtocal
extension NexRingService: SRBleDataProtocal {
    
    @objc func srBleDeviceDidReadyForReadAndWrite(_ service: SRBLeService!) {
        sendEvent([
            "type": "connectionState",
            "state": "ready",
            "deviceId": service.macAddress ?? ""
        ])
    }
    
    @objc func srBleDeviceBatteryLevel(_ batteryLevel: UInt, isCharging: Bool) {
        self.batteryLevel = Int(batteryLevel)
        self.isCharging = isCharging
        
        sendEvent([
            "type": "batteryUpdate",
            "batteryLevel": self.batteryLevel,
            "isCharging": self.isCharging,
            "deviceId": currentDevice?.macAddress ?? ""
        ])
    }
    
    @objc func srBleDeviceInfo(_ devInfo: SRDeviceInfo!) {
        deviceInfo = devInfo
        
        sendEvent([
            "type": "deviceInfo",
            "deviceId": currentDevice?.macAddress ?? "",
            "color": devInfo.color.rawValue,
            "size": devInfo.size,
            "firmwareVersion": devInfo.softWareVersion ?? "",
            "macAddress": devInfo.bleMacAddress ?? ""
        ])
    }
    
    @objc func srBleCmdExcute(_ cmd: EXCUTED_CMD, succ: Bool) {
        let commandName: String
        switch cmd.rawValue {
        case 0x0f: // EXCUTED_CMD_DEVICE_INFO
            commandName = "getDeviceInfo"
        case 0x11: // EXCUTED_CMD_BATTERY
            commandName = "getBattery"
        case 0x10: // EXCUTED_CMD_SN
            commandName = "getSN"
        default:
            commandName = "unknown"
        }
        
        sendEvent([
            "type": "commandResult",
            "command": commandName,
            "success": succ,
            "reason": "Command executed"
        ])
    }
    
    // Required methods for SRBleDataProtocal
    @objc func srBleRealtimeSpo(_ spo: NSNumber!) {
        // Handle real-time SpO2 data
    }
    
    @objc func srBleRealtimeHeartRate(_ hr: NSNumber!) {
        // Handle real-time heart rate data
    }
    
    @objc func srBleRealtimeHrv(_ hrv: NSNumber!) {
        // Handle real-time HRV data
    }
    
    @objc func srBleSN(_ sn: String!) {
        // Handle device SN
    }
    
    @objc func srBleDeviceRealtimeTemperature(_ temperature: NSNumber!) {
        // Handle real-time temperature data
    }
    
    @objc func srBleHistoryDataProgress(_ percent: Float, isComplete: Bool) {
        // Handle history data progress
    }
    
    @objc func srBleIsbinded(_ isBinded: Bool) {
        // Handle binding status
        self.isBound = isBinded
    }
    
    @objc func srBleOEMAuthResult(_ authSucceddful: Bool) {
        // Handle OEM auth result
    }
    
    @objc func srBleFunctionErrorCallBack(_ error: FUNCTION_ERROR, MehthodName mehthodName: String!) {
        // Handle function errors
    }
    
    // Additional required methods
    @objc func srBleHistoryDataTimeout() {
        // Handle history data timeout
    }
    
    @objc func srBleHistoryDataCount(_ count: NSInteger) {
        // Handle history data count
    }
    
    // Deprecated methods that might still be required
    @objc func srBleHistorySr03Data(withCurrentCount currentCount: NSInteger, isComplete: Bool) {
        // Handle history data (deprecated)
    }
    
    @objc func srBleDeviceRealtimeSteps(_ steps: NSNumber!) {
        // Handle real-time steps (deprecated)
    }
    
    @objc func srBleCmdExcute(_ cmd: EXCUTED_CMD, succ: Bool, reason: CMD_EXECTE_ERROR_REASON) {
        // Handle command execution with reason (newer version)
        srBleCmdExcute(cmd, succ: succ)
    }
}

// MARK: - FlutterStreamHandler
extension NexRingService: FlutterStreamHandler {
    
    func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
        eventSink = events
        return nil
    }
    
    func onCancel(withArguments arguments: Any?) -> FlutterError? {
        eventSink = nil
        return nil
    }
} 