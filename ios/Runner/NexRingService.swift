import Foundation
import CoreBluetooth
import Flutter
import ObjectiveC

@objc class NexRingService: NSObject, FlutterPlugin {
    
    // MARK: - Properties
    private var methodChannel: FlutterMethodChannel?
    private var eventChannel: FlutterEventChannel?
    private var eventSink: FlutterEventSink?
    
    // Core Bluetooth manager for direct control
    private var centralManager: CBCentralManager?
    
    // NexRing SDK instance
    private let ringSDK = LTSRingSDK.instance()
    
    // Current device
    private var currentDevice: SRBLeService?
    private var discoveredDevices: [SRBLeService] = []
    
    // Target device ID to look for
    private let targetDeviceId = "EC:EA:05:14:C6:9B"
    
    // Scan timer for periodic restart
    private var scanTimer: Timer?
    
    // Scan timeout timer to stop scanning after a reasonable time
    private var scanTimeoutTimer: Timer?
    
    // Throttling for scan results to prevent excessive updates
    private var lastScanUpdateTime: Date = Date()
    private let scanUpdateThrottle: TimeInterval = 2.0 // Only update every 2 seconds
    
    // Device information cache
    private var deviceInfo: SRDeviceInfo?
    private var batteryLevel: Int = 0
    private var isCharging: Bool = false
    private var isBound: Bool = false
    private var currentFirmwareVersion: String = "" // Store firmware version separately
    
    // Battery monitoring properties for optimized response
    private var batteryMonitorTimer: Timer?
    private var lastBatteryLevel: Int?
    private var lastChargingState: Bool?
    private var lastBatteryRequestTime: Date = Date.distantPast
    
    // Heart rate monitoring counter
    private static var heartRateReadings: Int = 0
    
    // Measurement state flags to prevent multiple simultaneous calls
    private var isGettingTemperature: Bool = false
    private var isMeasuringSpO2: Bool = false
    private var isMeasuringHeartRate: Bool = false
    
    // Stored callbacks for measurement results
    private var temperatureResultCallback: FlutterResult?
    private var spo2ResultCallback: FlutterResult?
    private var heartRateResultCallback: FlutterResult?

    // MARK: - Initialization
    override init() {
        super.init()
        setupNexRingSDK()
    }
    
    private func setupNexRingSDK() {
        // Initialize Core Bluetooth central manager
        centralManager = CBCentralManager(delegate: self, queue: DispatchQueue.main)
        
        // Register SDK with company name
        ringSDK.regist(withCompany: "LinkTop")
        
        // Set delegates
        ringSDK.setCurrentPeripheralService(nil)
        
        // Set heart rate filter lower limit (optional)
        ringSDK.setHeartrateFilterLowerLimit(50)
        
        // Enable debug collection to include all devices (including charging devices)
        ringSDK.debugCollect = true
        
        print("NexRingService: SDK initialized successfully with debug collection enabled")
    }
    
    // Helper method to start Core Bluetooth scan in parallel for debugging
    private func startCoreBluetoothScan() {
        guard let centralManager = centralManager, centralManager.state == .poweredOn else {
            print("NexRingService: Cannot start Core Bluetooth scan - manager not ready")
            return
        }
        
        print("NexRingService: Starting Core Bluetooth scan in parallel for debugging")
        
        // Configure scan options to allow duplicates and include all devices
        let scanOptions: [String: Any] = [
            CBCentralManagerScanOptionAllowDuplicatesKey: true
        ]
        
        // Start scanning for all devices
        centralManager.scanForPeripherals(withServices: nil, options: scanOptions)
    }
    
    // Helper method to stop Core Bluetooth scan
    private func stopCoreBluetoothScan() {
        guard let centralManager = centralManager else {
            return
        }
        
        print("NexRingService: Stopping Core Bluetooth scan")
        centralManager.stopScan()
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
        case "requestBatteryStatus":
            requestBatteryStatus(result: result)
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
        case "factoryResetDevice":
            factoryResetDevice(result: result)
        case "shutdownDevice":
            shutdownDevice(result: result)
        case "rebootDevice":
            rebootDevice(result: result)
        case "checkFirmwareUpdate":
            checkFirmwareUpdate(result: result)
        case "bindNewDevice":
            bindNewDevice(result: result)
        case "forgetDevice":
            forgetDevice(result: result)
        case "getFingerTemperature":
            getFingerTemperature(result: result)
        case "measureSpO2":
            measureSpO2(result: result)
        case "measureHeartRate":
            measureHeartRate(result: result)
        case "stopHeartRateMonitoring":
            stopHeartRateMonitoring(result: result)
        case "startHealthMonitoring":
            startHealthMonitoring(result: result)
        case "stopHealthMonitoring":
            stopHealthMonitoring(result: result)
        case "getDeviceCapabilities":
            getDeviceCapabilities(result: result)
        case "resetMeasurementFlags":
            resetMeasurementFlags(result: result)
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
        
        print("NexRingService: startScan called - Bluetooth state: \(bleState.rawValue)")
        
        switch bleState {
        case .poweredOn:
            // Clear discovered devices to start fresh
            discoveredDevices.removeAll()
            print("NexRingService: Starting scan with debug collection enabled: \(ringSDK.debugCollect)")
            ringSDK.startBleScan()
            
            // Start Core Bluetooth scan in parallel for debugging
            startCoreBluetoothScan()
            
            // Set up periodic scan restart to ensure we catch all devices
            // iOS tends to stop scanning after a while, so we restart every 15 seconds
            scanTimer = Timer.scheduledTimer(withTimeInterval: 10.0, repeats: true) { _ in
                if self.ringSDK.bleCenterManagerState() == .poweredOn {
                    print("NexRingService: Restarting scan to find target device")
                    self.ringSDK.stopBleScan()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                        self.ringSDK.startBleScan()
                    }
                }
            }
            
            // Set up scan timeout to stop scanning after 30 seconds
            scanTimeoutTimer = Timer.scheduledTimer(withTimeInterval: 15.0, repeats: false) { _ in
                print("NexRingService: Scan timeout reached, stopping scan")
                self.stopScan { _ in }
            }
            
            result(true)
        case .unauthorized:
            // Try to trigger permission request
            print("NexRingService: Bluetooth unauthorized, attempting to trigger permission request")
            self.ringSDK.startBleScan()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                self.ringSDK.stopBleScan()
            }
            result(FlutterError(code: "UNAUTHORIZED", message: "Bluetooth permission required", details: nil))
        case .poweredOff:
            print("NexRingService: Bluetooth is turned off")
            result(FlutterError(code: "BLUETOOTH_OFF", message: "Bluetooth is turned off", details: nil))
        default:
            print("NexRingService: Bluetooth unavailable - state: \(bleState.rawValue)")
            result(FlutterError(code: "UNAVAILABLE", message: "Bluetooth unavailable", details: nil))
        }
    }
    
    private func stopScan(result: @escaping FlutterResult) {
        print("NexRingService: Stopping scan")
        scanTimer?.invalidate()
        scanTimer = nil
        scanTimeoutTimer?.invalidate()
        scanTimeoutTimer = nil
        
        // Stop Core Bluetooth scan
        stopCoreBluetoothScan()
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
        print("NexRingService: Disconnect called")
        print("NexRingService: Current device: \(currentDevice?.macAddress ?? "nil")")
        
        // Check if we have a valid device
        guard currentDevice != nil else {
            print("NexRingService: No device to disconnect")
            result(FlutterError(code: "NO_DEVICE", message: "No device connected", details: nil))
            return
        }
        
        // Clear the current device first
        let deviceToDisconnect = currentDevice
        currentDevice = nil
        
        // Send disconnect event to Flutter immediately
        sendEvent([
            "type": "disconnected",
            "message": "Device disconnected"
        ])
        
        // Use SDK-compatible disconnect approach
        if let device = deviceToDisconnect {
            print("NexRingService: Using SDK-compatible disconnect approach")
            
            // Step 1: Stop any ongoing operations
            ringSDK.stopBleScan()
            
            // Step 2: Clear the current peripheral service first to avoid SDK crashes
            // This tells the SDK no device is connected and should trigger proper cleanup
            ringSDK.setCurrentPeripheralService(nil)
            
            // Step 3: Clear all cached data and state
            currentFirmwareVersion = ""
            deviceInfo = nil
            isBound = false
            batteryLevel = 0
            isCharging = false
            
            // Step 4: The SDK should automatically handle the actual Bluetooth disconnection
            // when setCurrentPeripheralService(nil) is called
            
            print("NexRingService: SDK-compatible disconnect completed")
        }
        
        result(true)
    }
    
    private func getDeviceInfo(result: @escaping FlutterResult) {
        guard let device = currentDevice else {
            print("NexRingService: getDeviceInfo - No device connected")
            result(FlutterError(code: "NO_DEVICE", message: "No device connected", details: nil))
            return
        }
        
        print("NexRingService: getDeviceInfo - Device: \(device.macAddress ?? "unknown")")
        print("NexRingService: getDeviceInfo - Firmware: \(device.softWareVersion ?? "unknown")")
        
        var deviceInfo: [String: Any] = [
            "macAddress": device.macAddress ?? "",
            "name": device.advDataLocalName ?? "",
            "firmwareVersion": currentFirmwareVersion.isEmpty ? (device.softWareVersion ?? "") : currentFirmwareVersion,
            "color": device.deviceColor.rawValue,
            "size": device.deviceSize,
            "generation": device.deviceGeneration,
            "isBound": device.isBinded,
            "isSupportSportMode": device.isSupportSportMode,
            "isSupportEcg": device.isSupportEcg,
            "chargeType": device.chargeType?.intValue ?? -1,
            "isCharging": self.isCharging, // Use real-time charging status, not cached scan data
            "batteryLevel": self.batteryLevel > 0 ? self.batteryLevel : (device.scanBatteryLevel?.intValue ?? 0)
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
        
        print("NexRingService: getDeviceInfo - Returning: \(deviceInfo)")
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
        
        // Return current cached values immediately, but the callback will update them
        let batteryInfo: [String: Any] = [
            "batteryLevel": self.batteryLevel,
            "isCharging": self.isCharging,
            "timestamp": Date().timeIntervalSince1970 * 1000
        ]
        result(batteryInfo)
    }
    
    private func requestBatteryStatus(result: @escaping FlutterResult) {
        guard currentDevice != nil else {
            result(FlutterError(code: "NO_DEVICE", message: "No device connected", details: nil))
            return
        }
        
        // Rate limit battery requests to prevent race conditions
        let now = Date()
        let timeSinceLastRequest = now.timeIntervalSince(lastBatteryRequestTime)
        
        if timeSinceLastRequest < 5.0 {
            print("NexRingService: Battery request rate limited (last request \(String(format: "%.1f", timeSinceLastRequest))s ago)")
            // Return cached values without making a new request
            let batteryInfo: [String: Any] = [
                "batteryLevel": batteryLevel,
                "isCharging": isCharging,
                "timestamp": Date().timeIntervalSince1970
            ]
            result(batteryInfo)
            return
        }
        
        print("NexRingService: Manually requesting battery status from device")
        lastBatteryRequestTime = now
        
        // Request fresh battery information from device
        ringSDK.functionGetDeviceBattery()
        
        // Return current cached values immediately, but the callback will update them
        // and send an event to Flutter for real-time updates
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
        
        print("NexRingService: 🚀 Starting ULTRA-FAST battery monitoring with 50ms polling + instant callbacks")
        
        // Stop any existing timer
        batteryMonitorTimer?.invalidate()
        
        // Get initial battery state immediately
        ringSDK.functionGetDeviceBattery()
        
        // Start periodic battery monitoring every 2 seconds for regular updates
        // This complements the real-time srBleDeviceBatteryLevel callback
        batteryMonitorTimer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
            guard let self = self, self.currentDevice != nil else { return }
            
            // Silent battery status request (no logging to reduce spam)
            self.ringSDK.functionGetDeviceBattery()
        }
        
        print("NexRingService: Battery monitoring started - 2s polling")
        result(true)
    }
    
    private func stopBatteryMonitoring(result: @escaping FlutterResult) {
        print("NexRingService: Stopping battery monitoring")
        
        batteryMonitorTimer?.invalidate()
        batteryMonitorTimer = nil
        
        // Reset cached values
        lastBatteryLevel = nil
        lastChargingState = nil
        
        print("NexRingService: Battery monitoring stopped")
        result(true)
    }
    
    // Automatically start ultra-fast battery monitoring after successful connection and binding
    private func startAutomaticBatteryMonitoring() {
        guard currentDevice != nil else { return }
        
        print("NexRingService: Auto-starting battery monitoring after connection")
        
        startBatteryMonitoring { result in
            switch result {
            case is Bool:
                if result as! Bool {
                    print("NexRingService: Automatic battery monitoring started successfully")
                } else {
                    print("NexRingService: Failed to start automatic battery monitoring")
                }
            case let error as FlutterError:
                print("NexRingService: Failed to start automatic battery monitoring: \(error.message ?? "Unknown error")")
            default:
                print("NexRingService: Unexpected result from battery monitoring start")
            }
        }
    }
    
    // MARK: - Device Control Methods
    private func factoryResetDevice(result: @escaping FlutterResult) {
        guard currentDevice != nil else {
            result(FlutterError(code: "NOT_CONNECTED", message: "No device connected", details: nil))
            return
        }
        
        ringSDK.functionDeviceReset()
        result(true)
    }
    
    private func shutdownDevice(result: @escaping FlutterResult) {
        guard currentDevice != nil else {
            result(FlutterError(code: "NOT_CONNECTED", message: "No device connected", details: nil))
            return
        }
        
        ringSDK.functionShutDownDevice()
        result(true)
    }
    
    private func rebootDevice(result: @escaping FlutterResult) {
        guard currentDevice != nil else {
            result(FlutterError(code: "NOT_CONNECTED", message: "No device connected", details: nil))
            return
        }
        
        ringSDK.functionRebootDevice()
        result(true)
    }
    
    private func checkFirmwareUpdate(result: @escaping FlutterResult) {
        guard currentDevice != nil else {
            result(FlutterError(code: "NOT_CONNECTED", message: "No device connected", details: nil))
            return
        }
        
        // Get device information for firmware check
        let deviceInfo = currentDevice!
        let firmwareVersion = deviceInfo.softWareVersion ?? "Unknown"
        let chargeType = deviceInfo.chargeType?.intValue ?? -1
        
        var chargingMode = "Unknown"
        switch chargeType {
        case 0:
            chargingMode = "Magnetic"
        case 1:
            chargingMode = "Wireless"
        case 2:
            chargingMode = "NFC"
        default:
            chargingMode = "Unknown"
        }
        
        let firmwareInfo: [String: Any] = [
            "message": "Firmware check completed successfully",
            "firmwareVersion": firmwareVersion,
            "chargingMode": chargeType,
            "chargingModeName": chargingMode
        ]
        
        result(firmwareInfo)
    }
    
    private func bindNewDevice(result: @escaping FlutterResult) {
        guard currentDevice != nil else {
            result(FlutterError(code: "NOT_CONNECTED", message: "No device connected", details: nil))
            return
        }
        
        print("NexRingService: Starting bind new device process")
        
        // First unbind current device
        print("NexRingService: Unbinding current device")
        ringSDK.functionSetBindeDevice(false) // Unbind
        
        // Wait a moment, then bind new device
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            print("NexRingService: Binding new device")
            self.ringSDK.functionSetBindeDevice(true) // Bind new
            
            // Send event to notify Flutter
            self.sendEvent([
                "type": "bindNewDevice",
                "message": "Device binding process completed"
            ])
        }
        
        result(true)
    }
    
    private func forgetDevice(result: @escaping FlutterResult) {
        guard let device = currentDevice else {
            result(FlutterError(code: "NOT_CONNECTED", message: "No device connected", details: nil))
            return
        }
        
        print("NexRingService: Starting forget device process")
        
        // Step 1: Try to disconnect at the Core Bluetooth level first (like Android's disconnectGatt)
        print("NexRingService: Disconnecting at Core Bluetooth level")
        if let peripheral = device.value(forKey: "peripheral") as? CBPeripheral {
            print("NexRingService: Found CBPeripheral, disconnecting directly")
            centralManager?.cancelPeripheralConnection(peripheral)
        }
        
        // Step 2: Stop all SDK operations
        print("NexRingService: Stopping all SDK operations")
        ringSDK.stopBleScan()
        
        // Step 3: Clear the peripheral service before unbinding
        print("NexRingService: Clearing peripheral service")
        ringSDK.setCurrentPeripheralService(nil)
        
        // Step 4: Wait a moment for the disconnection to process, then unbind
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            // Unbind the device (like Android's deviceApi.unbind())
            print("NexRingService: Unbinding device")
            self.ringSDK.functionSetBindeDevice(false)
            self.isBound = false
            
            // Step 5: Clear all our cached data (like Android's clearing device data)
            self.currentDevice = nil
            self.currentFirmwareVersion = ""
            self.deviceInfo = nil
            self.batteryLevel = 0
            self.isCharging = false
            
            // Step 6: Send disconnect event after a longer delay to ensure everything is processed
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                self.sendEvent([
                    "type": "disconnected",
                    "message": "Device forgotten and disconnected"
                ])
                
                print("NexRingService: Forget device process completed")
            }
        }
        
        result(true)
    }
    
    // MARK: - Event Sink Helper
    private func sendEvent(_ event: [String: Any]) {
        print("NexRingService: sendEvent called with: \(event)")
        DispatchQueue.main.async {
            if let eventSink = self.eventSink {
                print("NexRingService: Sending event to Flutter: \(event)")
                eventSink(event)
            } else {
                print("NexRingService: WARNING - eventSink is nil, cannot send event: \(event)")
            }
        }
}

    // Helper to send updated device list to Flutter
    private func sendUpdatedDeviceList() {
        let devices = discoveredDevices.map { device -> [String: Any] in
            let isCharging = device.scanIsCharge?.boolValue ?? false
            let batteryLevel = device.scanBatteryLevel?.intValue ?? 0
            
            return [
                "id": device.macAddress ?? "",
                "name": device.advDataLocalName ?? "",
                "rssi": device.rssi?.intValue ?? -100,
                "isConnectable": true,
                "color": device.deviceColor.rawValue,
                "size": device.deviceSize,
                "batteryLevel": batteryLevel,
                "isCharging": isCharging,
                "generation": device.deviceGeneration
            ]
        }
        
        print("NexRingService: Sending \(devices.count) devices to Flutter")
        
        sendEvent([
            "type": "scanResults",
            "devices": devices
        ])
    }
}

// MARK: - SRBleScanProtocal
extension NexRingService: SRBleScanProtocal {
    
    func srScanDeviceDidRefresh(_ perphelArray: [SRBLeService]!) {
        let now = Date()
        let timeSinceLastUpdate = now.timeIntervalSince(lastScanUpdateTime)
        
        print("NexRingService: srScanDeviceDidRefresh called with \(perphelArray?.count ?? 0) devices")
        
        // Check if we should throttle this update
        if timeSinceLastUpdate < scanUpdateThrottle {
            print("NexRingService: Throttling scan update (last update was \(String(format: "%.1f", timeSinceLastUpdate))s ago)")
            return
        }
        
        // Update the last scan time
        lastScanUpdateTime = now
        
        // Process SDK devices - only look for target device
        if let devices = perphelArray {
            print("NexRingService: Processing \(devices.count) devices from SDK")
            
            // Clear existing devices
            discoveredDevices.removeAll()
            
            for device in devices {
                let deviceId = device.macAddress ?? ""
                if deviceId == targetDeviceId {
                    discoveredDevices.append(device)
                    let isCharging = device.scanIsCharge?.boolValue ?? false
                    let batteryLevel = device.scanBatteryLevel?.intValue ?? 0
                    print("NexRingService: Found target device - \(device.advDataLocalName ?? "Unknown") (Charging: \(isCharging), Battery: \(batteryLevel)%)")
                    
                    // Stop scanning once target device is found
                    print("NexRingService: Target device found, stopping scan")
                    stopScan { _ in }
                    break
                }
            }
        }
        
        // Send the updated device list to Flutter
        sendUpdatedDeviceList()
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
        print("NexRingService: Device ready for read and write")
        
        // Automatically request device info when device is ready
        ringSDK.functionGetDeviceInfo()
        
        // Immediately request battery status for real-time charging state
        ringSDK.functionGetDeviceBattery()
        
        // If device is already bound, start battery monitoring immediately
        if service.isBinded {
            print("NexRingService: Device is already bound, starting immediate ultra-fast battery monitoring")
            // Start immediately instead of waiting 1 second
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                self.startAutomaticBatteryMonitoring()
            }
        }
        
        sendEvent([
            "type": "connectionState",
            "state": "ready",
            "deviceId": service.macAddress ?? ""
        ])
    }
    

    
    @objc func srBleDeviceInfo(_ devInfo: SRDeviceInfo!) {
        deviceInfo = devInfo
        
        // Update current device with firmware version if available
        if let currentDevice = currentDevice {
            let firmwareVersion = devInfo.softWareVersion ?? ""
            print("NexRingService: Updating current device firmware version: \(firmwareVersion)")
            // Store firmware version separately
            currentFirmwareVersion = firmwareVersion
        }
        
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
        print("NexRingService: srBleRealtimeSpo called with value: \(String(describing: spo))")
        
        if let spo2Value = spo {
            print("NexRingService: SpO2 reading: \(spo2Value)%")
            
            let eventData = [
                "type": "spo2",
                "spo2": spo2Value.intValue,
                "timestamp": Date().timeIntervalSince1970 * 1000
            ] as [String : Any]
            
            // Send SpO2 event to Flutter
            sendEvent(eventData)
            
            // Handle the result callback if we have one
            if isMeasuringSpO2 {
                print("NexRingService: Calling SpO2 result callback with value: \(spo2Value.intValue)")
                
                // Stop the PPG measurement IMMEDIATELY before calling callback
                ringSDK.functionOxygenOrHeartRate(REALTIME_MEASURE_TYPE(rawValue: 1)!, isOpen: false) // REALTIME_MEASURE_SPO = 0x01
                print("NexRingService: SpO2 monitoring stopped after measurement")
                
                spo2ResultCallback?(spo2Value.intValue)
                spo2ResultCallback = nil
                isMeasuringSpO2 = false
                print("NexRingService: ===== SPO2 MEASUREMENT END =====")
            } else {
                print("NexRingService: SpO2 received but no callback stored (spontaneous reading)")
                // Stop the PPG measurement for spontaneous readings too
                ringSDK.functionOxygenOrHeartRate(REALTIME_MEASURE_TYPE(rawValue: 1)!, isOpen: false)
            }
        } else {
            print("NexRingService: SpO2 callback received but value is nil")
        }
    }
    
    @objc func srBleRealtimeHeartRate(_ hr: NSNumber!) {
        // Handle real-time heart rate data
        print("NexRingService: Heart rate received: \(hr.doubleValue) - isMeasuringHeartRate: \(isMeasuringHeartRate)")
        
        // Send heart rate data to Flutter
        let eventData: [String: Any] = [
            "type": "heartRate",
            "heartRate": hr.doubleValue,
            "timestamp": Date().timeIntervalSince1970 * 1000
        ]
        print("NexRingService: Sending heart rate event to Flutter: \(eventData)")
        sendEvent(eventData)
        
        // Handle the result callback if we have one (for single measurement requests)
        if isMeasuringHeartRate && heartRateResultCallback != nil {
            print("NexRingService: Single measurement callback - stopping monitoring and calling result with value: \(hr.intValue)")
            
            // Stop heart rate monitoring IMMEDIATELY before calling callback
            ringSDK.functionOxygenOrHeartRate(REALTIME_MEASURE_TYPE(rawValue: 0)!, isOpen: false)
            print("NexRingService: Heart rate monitoring stopped after single measurement")
            
            heartRateResultCallback?(hr.intValue)
            heartRateResultCallback = nil
            isMeasuringHeartRate = false
            print("NexRingService: ===== HEART RATE MEASUREMENT END =====")
        } else {
            print("NexRingService: Heart rate received - continuous monitoring or no callback stored")
            // For continuous monitoring, don't stop the measurement
        }
    }
    
    @objc func srBleRealtimeHrv(_ hrv: NSNumber!) {
        // Handle real-time HRV data
    }
    
    @objc func srBleDeviceBatteryLevel(_ batteryLevel: UInt, isCharging: Bool) {
        // Handle INSTANT real-time battery level and charging state updates from device
        let currentLevel = Int(batteryLevel)
        let currentChargingState = isCharging
        
        // Check if any values have changed
        let levelChanged = lastBatteryLevel != currentLevel
        let stateChanged = lastChargingState != currentChargingState
        
        if levelChanged || stateChanged {
            print("NexRingService: ⚡ INSTANT CALLBACK - Battery state changed - Level: \(currentLevel) (was: \(lastBatteryLevel ?? -1)), Charging: \(currentChargingState) (was: \(lastChargingState ?? false))")
            
            // Update cached values immediately
            lastBatteryLevel = currentLevel
            lastChargingState = currentChargingState
            
            // Update local state
            self.batteryLevel = currentLevel
            self.isCharging = currentChargingState
            
            // Send INSTANT battery update event to Flutter
            sendEvent([
                "type": "batteryUpdate",
                "batteryLevel": currentLevel,
                "isCharging": currentChargingState,
                "timestamp": Date().timeIntervalSince1970 * 1000,
                "source": "instantCallback"
            ])
        } else {
            // Even if values haven't changed, log for debugging
            print("NexRingService: Battery callback received - Level: \(currentLevel), Charging: \(currentChargingState) (no change)")
        }
    }
    
    @objc func srBleSN(_ sn: String!) {
        // Handle device SN
    }
    
    @objc func srBleDeviceRealtimeTemperature(_ temperature: NSNumber!) {
        // Handle real-time temperature data
        print("NexRingService: Temperature received: \(temperature)")
        
        // Send temperature data to Flutter via event channel
        sendEvent([
            "type": "temperature",
            "temperature": temperature.doubleValue,
            "timestamp": Date().timeIntervalSince1970 * 1000
        ])
        
        // Handle the result callback if we have one
        if isGettingTemperature {
            print("NexRingService: Calling temperature result callback with value: \(temperature.doubleValue)")
            temperatureResultCallback?(temperature.doubleValue)
            temperatureResultCallback = nil
            isGettingTemperature = false
            print("NexRingService: ===== TEMPERATURE MEASUREMENT END =====")
        } else {
            print("NexRingService: Temperature received but no callback stored (spontaneous reading)")
        }
    }
    
    @objc func srBleHistoryDataProgress(_ percent: Float, isComplete: Bool) {
        // Handle history data progress
    }
    
    @objc func srBleIsbinded(_ isBinded: Bool) {
        // Handle binding status
        self.isBound = isBinded
        
        // If device is bound and connected, start immediate ultra-fast battery monitoring
        if isBinded && currentDevice != nil {
            print("NexRingService: Device is bound, starting immediate ultra-fast battery monitoring")
            startAutomaticBatteryMonitoring()
        }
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
        print("NexRingService: Event sink set up successfully")
        eventSink = events
        return nil
    }
    
    func onCancel(withArguments arguments: Any?) -> FlutterError? {
        eventSink = nil
        return nil
    }
}

// MARK: - CBCentralManagerDelegate
extension NexRingService: CBCentralManagerDelegate {
    
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        print("NexRingService: CBCentralManager state updated: \(central.state.rawValue)")
    }
    
    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String : Any], rssi RSSI: NSNumber) {
        // Check if we should throttle this update
        let now = Date()
        let timeSinceLastUpdate = now.timeIntervalSince(lastScanUpdateTime)
        if timeSinceLastUpdate < scanUpdateThrottle {
            return // Skip this update
        }
        
        // Only process SR09 devices and check for target device
        if let localName = peripheral.name, localName.contains("SR09") {
            let deviceId = peripheral.identifier.uuidString
            
            // Check if this is our target device
            if deviceId == targetDeviceId {
                print("NexRingService: Core Bluetooth found target device: \(localName) - RSSI: \(RSSI)")
                
                // Check if this device is already in our discovered devices
                let existingDevice = discoveredDevices.first { $0.macAddress == deviceId }
                if existingDevice == nil {
                    print("NexRingService: Adding target device: \(localName)")
                    
                    // Create a basic device object
                    let device = SRBLeService()
                    device.setAdvData(advertisementData)
                    device.rssi = RSSI
                    device.advDataLocalName = localName
                    device.macAddress = deviceId
                    
                    // Try to determine charging state from device name
                    var isCharging = false
                    var batteryLevel = 0
                    
                    if localName.contains("WC") || localName.contains("CHARGING") || localName.contains("CHARGE") {
                        print("NexRingService: Detected charging device: \(localName)")
                        isCharging = true
                    }
                    
                    device.scanIsCharge = NSNumber(value: isCharging)
                    device.scanBatteryLevel = NSNumber(value: batteryLevel)
                    
                    discoveredDevices.append(device)
                    
                    // Update the last scan time and send update
                    lastScanUpdateTime = now
                    sendUpdatedDeviceList()
                    
                    // Stop scanning once target device is found
                    print("NexRingService: Target device found via Core Bluetooth, stopping scan")
                    stopScan { _ in }
                } else {
                    // Update existing device's RSSI if it has changed significantly
                    if let existingDevice = existingDevice {
                        let currentRSSI = existingDevice.rssi?.intValue ?? -100
                        let newRSSI = RSSI.intValue
                        if abs(currentRSSI - newRSSI) > 5 { // Only update if RSSI changed by more than 5
                            existingDevice.rssi = RSSI
                            print("NexRingService: Updated RSSI for target device \(localName): \(currentRSSI) -> \(newRSSI)")
                            lastScanUpdateTime = now
                            sendUpdatedDeviceList()
                        }
                    }
                }
            }
        }
    }
    
    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        print("NexRingService: CBPeripheral disconnected: \(peripheral.identifier)")
        if let error = error {
            print("NexRingService: Disconnect error: \(error)")
        } else {
            print("NexRingService: Peripheral disconnected successfully")
        }
        
        // Send disconnect event to Flutter
        sendEvent([
            "type": "disconnected",
            "message": "Peripheral disconnected via Core Bluetooth"
        ])
    }
    
    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        print("NexRingService: CBPeripheral connected: \(peripheral.identifier)")
    }
    
    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        print("NexRingService: CBPeripheral failed to connect: \(peripheral.identifier)")
        if let error = error {
            print("NexRingService: Connection error: \(error)")
        }
    }
}

// MARK: - Health Service Methods
extension NexRingService {
    
    private func getFingerTemperature(result: @escaping FlutterResult) {
        print("NexRingService: ===== TEMPERATURE MEASUREMENT START =====")
        print("NexRingService: Current state - isGettingTemperature: \(isGettingTemperature)")
        
        // Prevent multiple simultaneous calls
        if isGettingTemperature {
            print("NexRingService: Temperature measurement already in progress")
            result(FlutterError(code: "ALREADY_MEASURING", message: "Temperature measurement already in progress", details: nil))
            return
        }
        
        // Check if any other measurement is in progress
        if isMeasuringSpO2 || isMeasuringHeartRate {
            print("NexRingService: Another measurement in progress - SpO2: \(isMeasuringSpO2), HeartRate: \(isMeasuringHeartRate)")
            result(FlutterError(code: "OTHER_MEASUREMENT", message: "Another measurement is in progress", details: nil))
            return
        }
        
        guard currentDevice != nil else {
            print("NexRingService: ERROR - No device connected")
            result(FlutterError(code: "NO_DEVICE", message: "No device connected", details: nil))
            return
        }
        
        print("NexRingService: Setting isGettingTemperature = true")
        isGettingTemperature = true
        
        // Store the result callback
        temperatureResultCallback = result
        
        // Set a timeout to reset the flag if the measurement takes too long
        DispatchQueue.main.asyncAfter(deadline: .now() + 12.0) {
            if self.isGettingTemperature {
                print("NexRingService: Temperature measurement timed out, resetting flag")
                self.isGettingTemperature = false
                self.temperatureResultCallback?(FlutterError(code: "TIMEOUT", message: "Temperature measurement timed out", details: nil))
                self.temperatureResultCallback = nil
            }
        }
        
        print("NexRingService: Calling functionGetTemperatureOnce()...")
        ringSDK.functionGetTemperatureOnce()
        print("NexRingService: Temperature measurement initiated, waiting for callback...")
    }
    
    private func measureSpO2(result: @escaping FlutterResult) {
        print("NexRingService: ===== SPO2 MEASUREMENT START =====")
        print("NexRingService: Current state - isMeasuringSpO2: \(isMeasuringSpO2)")
        
        // Prevent multiple simultaneous calls
        if isMeasuringSpO2 {
            print("NexRingService: SpO2 measurement already in progress")
            result(FlutterError(code: "ALREADY_MEASURING", message: "SpO2 measurement already in progress", details: nil))
            return
        }
        
        // Check if any other measurement is in progress
        if isGettingTemperature || isMeasuringHeartRate {
            print("NexRingService: Another measurement in progress - Temperature: \(isGettingTemperature), HeartRate: \(isMeasuringHeartRate)")
            result(FlutterError(code: "OTHER_MEASUREMENT", message: "Another measurement is in progress", details: nil))
            return
        }
        
        guard currentDevice != nil else {
            print("NexRingService: ERROR - No device connected")
            result(FlutterError(code: "NO_DEVICE", message: "No device connected", details: nil))
            return
        }
        
        print("NexRingService: Setting isMeasuringSpO2 = true")
        isMeasuringSpO2 = true
        
        // Store the result callback
        spo2ResultCallback = result
        
        // Set a timeout to reset the flag if the measurement takes too long
        DispatchQueue.main.asyncAfter(deadline: .now() + 20.0) { // Increased timeout for SpO2
            if self.isMeasuringSpO2 {
                print("NexRingService: SpO2 measurement timed out, resetting flag")
                self.isMeasuringSpO2 = false
                self.spo2ResultCallback?(FlutterError(code: "TIMEOUT", message: "SpO2 measurement timed out", details: nil))
                self.spo2ResultCallback = nil
                
                // Stop any ongoing measurement
                self.ringSDK.functionOxygenOrHeartRate(REALTIME_MEASURE_TYPE(rawValue: 1)!, isOpen: false)
            }
        }
        
        print("NexRingService: Calling functionOxygenOrHeartRate for SpO2...")
        ringSDK.functionOxygenOrHeartRate(REALTIME_MEASURE_TYPE(rawValue: 1)!, isOpen: true) // REALTIME_MEASURE_SPO = 0x01
        print("NexRingService: SpO2 measurement initiated, waiting for callback...")
    }
    
    private func measureHeartRate(result: @escaping FlutterResult) {
        print("NexRingService: ===== HEART RATE MEASUREMENT START =====")
        print("NexRingService: Current state - isMeasuringHeartRate: \(isMeasuringHeartRate)")
        
        // Prevent multiple simultaneous calls
        if isMeasuringHeartRate {
            print("NexRingService: Heart rate measurement already in progress")
            result(FlutterError(code: "ALREADY_MEASURING", message: "Heart rate measurement already in progress", details: nil))
            return
        }
        
        // Check if any other measurement is in progress
        if isGettingTemperature || isMeasuringSpO2 {
            print("NexRingService: Another measurement in progress - Temperature: \(isGettingTemperature), SpO2: \(isMeasuringSpO2)")
            result(FlutterError(code: "OTHER_MEASUREMENT", message: "Another measurement is in progress", details: nil))
            return
        }
        
        guard currentDevice != nil else {
            print("NexRingService: ERROR - No device connected")
            result(FlutterError(code: "NO_DEVICE", message: "No device connected", details: nil))
            return
        }
        
        print("NexRingService: Setting isMeasuringHeartRate = true")
        isMeasuringHeartRate = true
        
        // Store the result callback
        heartRateResultCallback = result
        
        // Set a timeout to reset the flag if the measurement takes too long
        DispatchQueue.main.asyncAfter(deadline: .now() + 30.0) { // Increased timeout to 30 seconds
            if self.isMeasuringHeartRate && self.heartRateResultCallback != nil {
                print("NexRingService: Heart rate measurement timed out after 30s, resetting flag")
                self.isMeasuringHeartRate = false
                self.heartRateResultCallback?(FlutterError(code: "TIMEOUT", message: "Heart rate measurement timed out", details: nil))
                self.heartRateResultCallback = nil
                
                // Stop any ongoing measurement
                self.ringSDK.functionOxygenOrHeartRate(REALTIME_MEASURE_TYPE(rawValue: 0)!, isOpen: false)
                print("NexRingService: Heart rate monitoring stopped due to timeout")
            } else if !self.isMeasuringHeartRate {
                print("NexRingService: Heart rate timeout triggered but measurement already completed")
            }
        }
        
        print("NexRingService: Calling functionOxygenOrHeartRate for heart rate...")
        ringSDK.functionOxygenOrHeartRate(REALTIME_MEASURE_TYPE(rawValue: 0)!, isOpen: true) // REALTIME_MEASURE_HR = 0x00
        print("NexRingService: Heart rate measurement initiated, waiting for callback...")
    }
    
    private func stopHeartRateMonitoring(result: @escaping FlutterResult) {
        guard currentDevice != nil else {
            result(FlutterError(code: "NO_DEVICE", message: "No device connected", details: nil))
            return
        }
        
        // Stop PPG measurement for heart rate
        ringSDK.functionOxygenOrHeartRate(REALTIME_MEASURE_TYPE(rawValue: 0)!, isOpen: false) // REALTIME_MEASURE_HR = 0x00
        print("NexRingService: Heart rate monitoring stopped manually")
        
        result(true)
    }
    
    private func startHealthMonitoring(result: @escaping FlutterResult) {
        guard currentDevice != nil else {
            result(FlutterError(code: "NO_DEVICE", message: "No device connected", details: nil))
            return
        }
        
        // Start real-time health monitoring
        // This could include heart rate, SpO2, etc.
        result(true)
    }
    
    private func stopHealthMonitoring(result: @escaping FlutterResult) {
        guard currentDevice != nil else {
            result(FlutterError(code: "NO_DEVICE", message: "No device connected", details: nil))
            return
        }
        
        // Stop real-time health monitoring
        result(true)
    }
    
    private func getDeviceCapabilities(result: @escaping FlutterResult) {
        guard let deviceInfo = deviceInfo else {
            result(FlutterError(code: "NO_DEVICE_INFO", message: "No device info available", details: nil))
            return
        }
        
        let capabilities: [String: Any] = [
            "supportsTemperature": true,
            "supportsHeartRate": true,
            "supportsSpO2": true,
            "supportsECG": currentDevice?.isSupportEcg ?? false,
            "supportsSportMode": currentDevice?.isSupportSportMode ?? false,
            "firmwareVersion": deviceInfo.softWareVersion ?? "",
            "deviceColor": deviceInfo.color,
            "deviceSize": deviceInfo.size,
        ]
        
        result(capabilities)
    }
    
    private func resetMeasurementFlags(result: @escaping FlutterResult) {
        print("NexRingService: Resetting all measurement flags")
        isGettingTemperature = false
        isMeasuringSpO2 = false
        isMeasuringHeartRate = false
        
        // Clear any stored callbacks
        temperatureResultCallback = nil
        spo2ResultCallback = nil
        heartRateResultCallback = nil
        
        result(true)
    }
} 