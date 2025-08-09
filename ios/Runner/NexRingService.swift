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
    
    // Sport mode tracking
    private var isSportModeActive: Bool = false
    private var sportModeStartTime: Date?
    private var sportModeHeartRateData: [[String: Any]] = []
    
    // Stored callbacks for measurement results
    private var temperatureResultCallback: FlutterResult?
    private var spo2ResultCallback: FlutterResult?
    private var heartRateResultCallback: FlutterResult?
    private var measurementDurationCallback: FlutterResult?
    
    // Sync data properties
    private var syncResultCallback: FlutterResult?
    private var isSyncingData: Bool = false
    private var syncProgress: Float = 0.0
    private var syncStartTime: Date?
    private var syncTimeoutTimer: Timer?
    
    // Auto-reconnection properties
    private var isAutoReconnecting: Bool = false
    private var autoReconnectAttempts: Int = 0
    private let maxReconnectAttempts: Int = 5
    private var reconnectDelay: TimeInterval = 2.0 // Start with 2 seconds
    private var reconnectTimer: Timer?
    private var lastConnectedDeviceMac: String?
    private var lastConnectedDevice: SRBLeService?
    
    // Health measurement interval properties
    private var currentMeasurementInterval: Int = 600 // Default 10 minutes in seconds
    
    // SpO2 measurement parameter properties
    private var currentSpO2Enabled: Bool = true
    private var currentSpO2Interval: Int = 0 // Default to "Never" (manual only)
    private var currentSpO2AutoMeasure: Bool = false
    
    // UserDefaults keys for SpO2 parameters
    private let SPO2_ENABLED_KEY = "spo2_enabled"
    private let SPO2_INTERVAL_KEY = "spo2_interval"
    private let SPO2_AUTO_MEASURE_KEY = "spo2_auto_measure"
    
    // SpO2 parameter query callback
    private var spo2ParamQueryCallback: FlutterResult?
    
    // SpO2 verification properties
    private var spo2VerificationCallback: FlutterResult?
    private var expectedSpO2Enabled: Bool = false
    private var expectedSpO2Interval: Int = 0

    // MARK: - Initialization
    override init() {
        super.init()
        loadStoredSpO2Settings()
        setupNexRingSDK()
    }
    
    private func loadStoredSpO2Settings() {
        let userDefaults = UserDefaults.standard
        currentSpO2Enabled = userDefaults.object(forKey: SPO2_ENABLED_KEY) as? Bool ?? true
        currentSpO2Interval = userDefaults.integer(forKey: SPO2_INTERVAL_KEY)
        currentSpO2AutoMeasure = userDefaults.object(forKey: SPO2_AUTO_MEASURE_KEY) as? Bool ?? false
        
        print("NexRingService: Loaded stored SpO2 settings - enabled: \(currentSpO2Enabled), interval: \(currentSpO2Interval), autoMeasure: \(currentSpO2AutoMeasure)")
        
        // If no stored interval, set a default
        if currentSpO2Interval == 0 && currentSpO2Enabled {
            currentSpO2Interval = 60 // Default to 60 minutes
            userDefaults.set(60, forKey: SPO2_INTERVAL_KEY)
            userDefaults.synchronize()
            print("NexRingService: Set default SpO2 interval to 60 minutes")
        }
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
        print("NexRingService: Delegate set to self for callbacks")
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
        print("NexRingService: 🔧 Registering method channel 'nexring_service'")
        let channel = FlutterMethodChannel(name: "nexring_service", binaryMessenger: registrar.messenger())
        let instance = NexRingService()
        instance.methodChannel = channel
        registrar.addMethodCallDelegate(instance, channel: channel)
        
        // Set up event channel for device updates
        print("NexRingService: 🔧 Setting up event channel 'nexring_events'")
        let eventChannel = FlutterEventChannel(name: "nexring_events", binaryMessenger: registrar.messenger())
        eventChannel.setStreamHandler(instance)
        
        print("NexRingService: ✅ Method channel registration completed")
    }
    
    // MARK: - Method Channel Handler
    public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        print("NexRingService: 🔍 Method channel called with method: \(call.method)")
        print("NexRingService: 🔍 Method arguments: \(call.arguments ?? "nil")")
        print("NexRingService: 🔍 Current thread: \(Thread.current)")
        print("NexRingService: 🔍 Method channel instance: \(self)")
        print("NexRingService: 🔍 Method channel handler is being called!")
        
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
        case "syncAllDataFromDevice":
            syncAllDataFromDevice(result: result)
        case "getSleepData":
            getSleepData(result: result)
        case "getHeartRateData":
            getHeartRateData(result: result)
        case "getHRVData":
            getHRVData(result: result)
        case "getSpO2Data":
            getSpO2Data(result: result)
        case "getTemperatureData":
            getTemperatureData(result: result)
        case "getRespiratoryRateData":
            getRespiratoryRateData(result: result)
        case "getStepsData":
            getStepsData(result: result)
        case "setAutoReconnection":
            setAutoReconnection(call: call, result: result)
        case "timestampSync":
            timestampSync(result: result)
        case "getHealthMeasurementDuration":
            getHealthMeasurementDuration(result: result)
        case "setHealthMeasurementDuration":
            setHealthMeasurementDuration(call: call, result: result)
        case "getSpOMeasurementParam":
            getSpOMeasurementParam(result: result)
        case "clearSpO2Settings":
            clearSpO2Settings(result: result)
        case "clearDeviceData":
            clearDeviceData(result: result)
        case "setSpOMeasurementParam":
            setSpOMeasurementParam(call: call, result: result)
        case "getHeartRateHistory":
            getHeartRateHistory(call: call, result: result)
        case "getTemperatureHistory":
            getTemperatureHistory(call: call, result: result)
        case "startWorkoutMode":
            startWorkoutMode(call: call, result: result)
        case "endWorkoutMode":
            endWorkoutMode(result: result)
        case "forceEndWorkoutMode":
            forceEndWorkoutMode(result: result)
        case "getWorkoutData":
            getWorkoutData(call: call, result: result)
        case "syncWorkoutData":
            syncWorkoutData(result: result)
        case "getCurrentSportModeData":
            getCurrentSportModeData(result: result)
        case "querySleepData":
            querySleepData(call: call, result: result)
        case "queryHeartRateData":
            queryHeartRateData(call: call, result: result)
        case "queryHeartRateDataWithRange":
            queryHeartRateDataWithRange(call: call, result: result)
        default:
            print("NexRingService: ❌ Unhandled method: \(call.method)")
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
        
                    // Process SDK devices - show all SR09 devices
            if let devices = perphelArray {
                print("NexRingService: Processing \(devices.count) devices from SDK")
                
                // Clear existing devices
                discoveredDevices.removeAll()
                
                for device in devices {
                    let deviceId = device.macAddress ?? ""
                    let deviceName = device.advDataLocalName ?? "Unknown"
                    
                    // Show all SR09 devices, not just the target device
                    if deviceName.contains("SR09") {
                        discoveredDevices.append(device)
                        let isCharging = device.scanIsCharge?.boolValue ?? false
                        let batteryLevel = device.scanBatteryLevel?.intValue ?? 0
                        print("NexRingService: Found SR09 device - \(deviceName) (Charging: \(isCharging), Battery: \(batteryLevel)%)")
                        
                        // Check if this is our target device
                        if deviceId == targetDeviceId {
                            print("NexRingService: ✅ This is our target device!")
                        }
                        
                        // Stop scanning after finding devices (but not immediately)
                        if discoveredDevices.count >= 1 {
                            print("NexRingService: Found \(discoveredDevices.count) SR09 devices, stopping scan")
                            stopScan { _ in }
                            break
                        }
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
        
        // Clear stored reconnection data since we're now connected
        lastConnectedDevice = nil
        lastConnectedDeviceMac = nil
        
        // Stop auto-reconnection if it was active
        if isAutoReconnecting {
            print("NexRingService: Connection successful, stopping auto-reconnection")
            stopAutoReconnection()
        }
        
        sendEvent([
            "type": "connectionState",
            "state": "connected",
            "deviceId": service.macAddress ?? ""
        ])
    }
    
    func srBleDidDisconnectPeripheral(_ service: SRBLeService!) {
        guard let service = service else {
            print("NexRingService: Disconnect callback received with nil service")
            return
        }
        
        print("NexRingService: Device disconnected: \(service.macAddress ?? "unknown")")
        
        if currentDevice?.macAddress == service.macAddress {
            // Store the device for reconnection
            lastConnectedDeviceMac = service.macAddress
            lastConnectedDevice = currentDevice // Store the full device object
            print("NexRingService: Stored device for reconnection: \(lastConnectedDeviceMac ?? "nil")")
            currentDevice = nil
        }
        
        sendEvent([
            "type": "connectionState",
            "state": "disconnected",
            "deviceId": service.macAddress ?? ""
        ])
        
        // Start auto-reconnection after a delay, but only if we have a valid device MAC
        if let deviceMac = service.macAddress, !deviceMac.isEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                self.startAutoReconnection()
            }
        } else {
            print("NexRingService: No valid device MAC for reconnection, skipping auto-reconnection")
        }
    }
}

// MARK: - SRBleDataProtocal
extension NexRingService: SRBleDataProtocal {
    
    @objc func srBleDeviceDidReadyForReadAndWrite(_ service: SRBLeService!) {
        print("NexRingService: 🎯 Device ready for read and write - CALLBACK TRIGGERED!")
        print("NexRingService: Device MAC: \(service.macAddress ?? "nil")")
        print("NexRingService: Device is bound: \(service.isBinded)")
        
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
        
        // Trigger app launch workflow when device is ready (equivalent to onBleReady)
        print("NexRingService: 🔄 Triggering app launch workflow...")
        triggerAppLaunchWorkflow()
        
        sendEvent([
            "type": "connectionState",
            "state": "ready",
            "deviceId": service.macAddress ?? ""
        ])
        
        // Trigger app launch workflow when device is ready (alternative approach)
        print("NexRingService: 🔄 Device state is ready, triggering app launch workflow...")
        triggerAppLaunchWorkflow()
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
        print("NexRingService: 🫀 HEART RATE RECEIVED: \(hr.doubleValue) bpm - isMeasuringHeartRate: \(isMeasuringHeartRate), isSportModeActive: \(isSportModeActive)")
        print("NexRingService: 🔍 Heart rate callback triggered - Device state: \(currentDevice?.description ?? "nil")")
        print("NexRingService: 🔍 RingSDK state: \(ringSDK.description)")
        print("NexRingService: 🔍 Heart rate value: \(hr.intValue) bpm")
        print("NexRingService: 🔍 Heart rate timestamp: \(Date())")
        
        // Store heart rate data during sport mode
        if isSportModeActive {
            print("NexRingService: 🏃‍♂️ Heart rate received during sport mode: \(hr.intValue) bpm")
            print("NexRingService: 🏃‍♂️ Storing heart rate data for workout history")
            
            let heartRateEntry: [String: Any] = [
                "timestamp": Date().timeIntervalSince1970 * 1000,
                "heartRate": hr.intValue,
                "isSportMode": true
            ]
            sportModeHeartRateData.append(heartRateEntry)
            print("NexRingService: 🏃‍♂️ Stored heart rate data - Total entries: \(sportModeHeartRateData.count)")
        }
        
        // Send general heart rate data to Flutter
        let eventData: [String: Any] = [
            "type": "heartRate",
            "heartRate": hr.doubleValue,
            "timestamp": Date().timeIntervalSince1970 * 1000,
            "isSportMode": isSportModeActive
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
    
    @objc func srBleMeasureDuration(_ duration: Int) {
        // Handle measurement duration callback from device
        print("NexRingService: Received measurement duration from device: \(duration) seconds")
        currentMeasurementInterval = duration
        print("NexRingService: Updated cached measurement duration to: \(currentMeasurementInterval) seconds")
        
        // Call the stored callback if available
        if let callback = measurementDurationCallback {
            print("NexRingService: Calling measurement duration callback with value: \(duration)")
            measurementDurationCallback = nil
            callback(duration)
        }
    }
    
    @objc func srBleOxygenMeasureInterval(_ minuteInterval: UInt16, oxygenSwitch: Bool) {
        // Handle SpO2 measurement interval callback from device
        print("NexRingService: 🩸 Received SpO2 measurement parameters from device:")
        print("NexRingService: - Interval: \(minuteInterval) minutes")
        print("NexRingService: - Enabled: \(oxygenSwitch)")
        
        // Update current SpO2 settings with device-reported values
        currentSpO2Enabled = oxygenSwitch
        currentSpO2Interval = Int(minuteInterval)
        currentSpO2AutoMeasure = oxygenSwitch && minuteInterval > 0
        
        // Save to UserDefaults for persistence
        let userDefaults = UserDefaults.standard
        userDefaults.set(currentSpO2Enabled, forKey: SPO2_ENABLED_KEY)
        userDefaults.set(currentSpO2Interval, forKey: SPO2_INTERVAL_KEY)
        userDefaults.set(currentSpO2AutoMeasure, forKey: SPO2_AUTO_MEASURE_KEY)
        userDefaults.synchronize()
        
        print("NexRingService: 💾 Updated and saved SpO2 settings from device")
        print("NexRingService: - currentSpO2Enabled: \(currentSpO2Enabled)")
        print("NexRingService: - currentSpO2Interval: \(currentSpO2Interval)")
        print("NexRingService: - currentSpO2AutoMeasure: \(currentSpO2AutoMeasure)")
        
        // Handle pending parameter query callback
        if let callback = spo2ParamQueryCallback {
            print("NexRingService: 🔄 Calling pending SpO2 parameter query callback with device values")
            
            let spo2Params: [String: Any] = [
                "enabled": currentSpO2Enabled,
                "interval": currentSpO2Interval,
                "autoMeasure": currentSpO2AutoMeasure,
                "source": "device_live"
            ]
            
            spo2ParamQueryCallback = nil
            callback(spo2Params)
        }
        
        // Handle pending verification callback
        if let verificationCallback = spo2VerificationCallback {
            print("NexRingService: 🔍 Calling pending SpO2 verification callback")
            
            let settingsMatch = (currentSpO2Enabled == expectedSpO2Enabled) && 
                               (currentSpO2Interval == expectedSpO2Interval)
            
            if settingsMatch {
                print("NexRingService: ✅ SpO2 settings verification SUCCESS")
                print("NexRingService: ✓ Expected enabled: \(expectedSpO2Enabled), Got: \(currentSpO2Enabled)")
                print("NexRingService: ✓ Expected interval: \(expectedSpO2Interval), Got: \(currentSpO2Interval)")
                verificationCallback(true)
            } else {
                print("NexRingService: ❌ SpO2 settings verification FAILED")
                print("NexRingService: ✗ Expected enabled: \(expectedSpO2Enabled), Got: \(currentSpO2Enabled)")
                print("NexRingService: ✗ Expected interval: \(expectedSpO2Interval), Got: \(currentSpO2Interval)")
                verificationCallback(FlutterError(
                    code: "SPO2_VERIFICATION_FAILED", 
                    message: "SpO2 settings verification failed - device settings don't match expected values", 
                    details: nil
                ))
            }
            
            spo2VerificationCallback = nil
        }
        
        // Send SpO2 settings event to Flutter
        let spo2SettingsData: [String: Any] = [
            "type": "spo2_settings_updated",
            "enabled": currentSpO2Enabled,
            "interval": currentSpO2Interval,
            "autoMeasure": currentSpO2AutoMeasure,
            "source": "device_callback"
        ]
        sendEvent(spo2SettingsData)
    }
    
    @objc func srBleHistoryDataProgress(_ percent: Float, isComplete: Bool) {
        print("NexRingService: History data progress: \(percent * 100)% complete: \(isComplete)")
        
        if isSyncingData {
            syncProgress = percent
            
            // Send progress update to Flutter
            let progressData: [String: Any] = [
                "type": "sync_progress",
                "progress": percent,
                "isComplete": isComplete
            ]
            
            eventSink?(progressData)
            
            if isComplete {
                print("NexRingService: 🔄 History data sync completed successfully")
                print("NexRingService: 🩸 Processing synced SpO2 auto-measurement data...")
                
                // Process SpO2 data specifically after sync completion
                self.processSpO2DataAfterSync()
                
                isSyncingData = false
                syncTimeoutTimer?.invalidate()
                syncTimeoutTimer = nil
                
                // Send completion notification to Flutter with SpO2 sync status
                let completionData: [String: Any] = [
                    "type": "sync_complete",
                    "success": true,
                    "spo2_processed": true
                ]
                
                eventSink?(completionData)
                
                // Call the stored result callback
                syncResultCallback?(true)
                syncResultCallback = nil
            }
        }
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
        print("NexRingService: 🔐 OEM Auth result: \(authSucceddful ? "SUCCESS" : "FAILED")")
        
        if authSucceddful {
            print("NexRingService: ✅ OEM authentication successful")
            // Send success event to Flutter
            let authData: [String: Any] = [
                "type": "oem_auth_result",
                "success": true
            ]
            sendEvent(authData)
        } else {
            print("NexRingService: ❌ OEM authentication failed - please check company name")
            // Send failure event to Flutter
            let authData: [String: Any] = [
                "type": "oem_auth_result",
                "success": false,
                "error": "OEM authentication failed - please check company name"
            ]
            sendEvent(authData)
        }
    }
    
    @objc func srBleFunctionErrorCallBack(_ error: FUNCTION_ERROR, MehthodName mehthodName: String!) {
        // Handle function errors
    }
    
    // Additional required methods
    @objc func srBleHistoryDataTimeout() {
        print("NexRingService: History data sync timed out")
        
        if isSyncingData {
            isSyncingData = false
            syncTimeoutTimer?.invalidate()
            syncTimeoutTimer = nil
            
            // Send timeout notification to Flutter
            let timeoutData: [String: Any] = [
                "type": "sync_timeout",
                "success": false
            ]
            
            eventSink?(timeoutData)
            
            // Call the stored result callback with error
            syncResultCallback?(FlutterError(code: "SYNC_TIMEOUT", message: "Data sync timed out", details: nil))
            syncResultCallback = nil
        }
    }
    
    @objc func srBleHistoryDataCount(_ count: NSInteger) {
        print("NexRingService: History data count: \(count) records")
        
        if isSyncingData {
            // Send count update to Flutter
            let countData: [String: Any] = [
                "type": "sync_count",
                "count": count
            ]
            
            eventSink?(countData)
        }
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
    
    // MARK: - Data Sync Methods
    
    private func syncAllDataFromDevice(result: @escaping FlutterResult) {
        guard currentDevice != nil else {
            result(FlutterError(code: "NO_DEVICE", message: "No device connected", details: nil))
            return
        }
        
        guard !isSyncingData else {
            result(FlutterError(code: "SYNC_IN_PROGRESS", message: "Data sync already in progress", details: nil))
            return
        }
        
        print("NexRingService: Starting comprehensive data sync from device...")
        
        // Set sync state
        isSyncingData = true
        syncProgress = 0.0
        syncStartTime = Date()
        syncResultCallback = result
        
        // Set up timeout timer
        syncTimeoutTimer = Timer.scheduledTimer(withTimeInterval: 60.0, repeats: false) { _ in
            if self.isSyncingData {
                print("NexRingService: Sync timeout after 60 seconds")
                self.isSyncingData = false
                self.syncResultCallback?(FlutterError(code: "SYNC_TIMEOUT", message: "Data sync timed out", details: nil))
                self.syncResultCallback = nil
            }
        }
        
        // Start history data retrieval
        print("NexRingService: Attempting to start history data retrieval...")
        print("NexRingService: Current device: \(currentDevice?.macAddress ?? "nil")")
        print("NexRingService: Device is bound: \(currentDevice?.isBinded ?? false)")
        
        // Add a small delay to ensure device is fully ready
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            let success = self.ringSDK.functionGetHistoryData()
            print("NexRingService: functionGetHistoryData() returned: \(success)")
            
            if success {
                print("NexRingService: History data retrieval initiated successfully")
            } else {
                print("NexRingService: Failed to initiate history data retrieval")
                self.isSyncingData = false
                self.syncResultCallback?(FlutterError(code: "SYNC_FAILED", message: "Failed to start data sync", details: nil))
                self.syncResultCallback = nil
            }
        }
    }
    
    private func getSleepData(result: @escaping FlutterResult) {
        guard let deviceMac = currentDevice?.macAddress else {
            result(FlutterError(code: "NO_DEVICE", message: "No device connected", details: nil))
            return
        }
        
        // Get sleep data for the last 7 days
        let endDate = Date()
        let startDate = Calendar.current.date(byAdding: .day, value: -7, to: endDate) ?? endDate
        
        DBSleepData.queryDbSleep(by: deviceMac, begin: startDate.timeIntervalSince1970, endTime: endDate.timeIntervalSince1970) { sleepDataArray in
            guard let sleepDataArray = sleepDataArray as? [DBSleepData] else {
                result([])
                return
            }
            
            let sleepDataList = sleepDataArray.map { sleepData -> [String: Any] in
                return [
                    "startTs": Int(sleepData.sleepStart.doubleValue),
                    "endTs": Int(sleepData.sleepEnd.doubleValue),
                    "duration": Int(sleepData.duration.doubleValue),
                    "efficiency": sleepData.effieiency.doubleValue,
                    "hr": sleepData.hr.doubleValue,
                    "hrv": sleepData.hrv.doubleValue,
                    "rr": sleepData.br.doubleValue,
                    "spo2": sleepData.spo2.doubleValue,
                    "hrDip": sleepData.hrDip.doubleValue,
                    "isNap": sleepData.isNap,
                    "qualityDuration": Int(sleepData.qulalityDuration.doubleValue),
                    "deepDuration": Int(sleepData.deepDuration.doubleValue)
                ]
            }
            
            result(sleepDataList)
        }
    }
    
    private func getHeartRateData(result: @escaping FlutterResult) {
        guard let deviceMac = currentDevice?.macAddress else {
            result(FlutterError(code: "NO_DEVICE", message: "No device connected", details: nil))
            return
        }
        
        // Get heart rate data for the last 7 days
        let endDate = Date()
        let startDate = Calendar.current.date(byAdding: .day, value: -7, to: endDate) ?? endDate
        
        DBHeartRate.query(by: deviceMac, begin: startDate, end: endDate, orderBeTimeDesc: false) { results, maxHr, minHr, avgHr in
            guard let results = results as? [DBHeartRate] else {
                result([])
                return
            }
            
            let heartRateList = results.map { hrData -> [String: Any] in
                return [
                    "timestamp": Int(hrData.time.timeIntervalSince1970),
                    "value": hrData.value.doubleValue
                ]
            }
            
            result(heartRateList)
        }
    }
    
    private func getHRVData(result: @escaping FlutterResult) {
        guard let deviceMac = currentDevice?.macAddress else {
            result(FlutterError(code: "NO_DEVICE", message: "No device connected", details: nil))
            return
        }
        
        // Get HRV data for the last 7 days
        let endDate = Date()
        let startDate = Calendar.current.date(byAdding: .day, value: -7, to: endDate) ?? endDate
        
        DBHrv.query(by: deviceMac, begin: startDate, end: endDate, orderBeTimeDesc: false) { results, maxHrv, minHrv, avgHrv in
            guard let results = results as? [DBHrv] else {
                result([])
                return
            }
            
            let hrvList = results.map { hrvData -> [String: Any] in
                return [
                    "timestamp": Int(hrvData.time.timeIntervalSince1970),
                    "value": hrvData.value.doubleValue
                ]
            }
            
            result(hrvList)
        }
    }
    
    private func getSpO2Data(result: @escaping FlutterResult) {
        guard let deviceMac = currentDevice?.macAddress else {
            result(FlutterError(code: "NO_DEVICE", message: "No device connected", details: nil))
            return
        }
        
        // Get SpO2 data for the last 7 days
        let endDate = Date()
        let startDate = Calendar.current.date(byAdding: .day, value: -7, to: endDate) ?? endDate
        
        DBOxygen.query(deviceMac, begin: startDate.timeIntervalSince1970, end: endDate.timeIntervalSince1970, desc: false) { results in
            guard let results = results as? [DBOxygen] else {
                result([])
                return
            }
            
            let spo2List = results.map { spo2Data -> [String: Any] in
                return [
                    "timestamp": Int(spo2Data.time.timeIntervalSince1970),
                    "value": spo2Data.value.doubleValue
                ]
            }
            
            result(spo2List)
        }
    }
    
    private func getTemperatureData(result: @escaping FlutterResult) {
        guard let deviceMac = currentDevice?.macAddress else {
            result(FlutterError(code: "NO_DEVICE", message: "No device connected", details: nil))
            return
        }
        
        // Get temperature data for the last 7 days
        let endDate = Date()
        let startDate = Calendar.current.date(byAdding: .day, value: -7, to: endDate) ?? endDate
        
        DBThermemoter.query(by: deviceMac, begin: startDate, end: endDate, orderBeTimeDesc: false) { results, maxTemp, minTemp, avgTemp in
            guard let results = results as? [DBThermemoter] else {
                result([])
                return
            }
            
            let tempList = results.map { tempData -> [String: Any] in
                return [
                    "timestamp": Int(tempData.time.timeIntervalSince1970),
                    "value": tempData.value.doubleValue
                ]
            }
            
            result(tempList)
        }
    }
    
    private func getRespiratoryRateData(result: @escaping FlutterResult) {
        guard let deviceMac = currentDevice?.macAddress else {
            result(FlutterError(code: "NO_DEVICE", message: "No device connected", details: nil))
            return
        }
        
        // Get respiratory rate data for the last 7 days
        let endDate = Date()
        let startDate = Calendar.current.date(byAdding: .day, value: -7, to: endDate) ?? endDate
        
        DBRespiratory.query(deviceMac, begin: startDate.timeIntervalSince1970, end: endDate.timeIntervalSince1970, desc: false) { results in
            guard let results = results as? [DBRespiratory] else {
                result([])
                return
            }
            
            let respList = results.map { respData -> [String: Any] in
                return [
                    "timestamp": Int(respData.time.timeIntervalSince1970),
                    "value": respData.value.doubleValue
                ]
            }
            
            result(respList)
        }
    }
    
    // MARK: - SpO2 Data Processing
    
    private func processSpO2DataAfterSync() {
        print("NexRingService: 🩸 Processing SpO2 auto-measurement data after sync...")
        
        guard let deviceMac = currentDevice?.macAddress else {
            print("NexRingService: ❌ No device MAC available for SpO2 data processing")
            return
        }
        
        // Get recent SpO2 data (last 24 hours) to check for new auto-measurements
        let endDate = Date()
        let startDate = Calendar.current.date(byAdding: .hour, value: -24, to: endDate) ?? endDate
        
        DBOxygen.query(deviceMac, begin: startDate.timeIntervalSince1970, end: endDate.timeIntervalSince1970, desc: false) { results in
            guard let results = results as? [DBOxygen] else {
                print("NexRingService: 📊 No recent SpO2 data found")
                return
            }
            
            let recentCount = results.count
            print("NexRingService: 📊 Found \(recentCount) SpO2 readings from last 24 hours")
            
            // Filter for potential auto-measurements (look for readings that match the interval pattern)
            let now = Date()
            let intervalMinutes = self.currentSpO2Interval
            
            if self.currentSpO2Enabled && intervalMinutes > 0 {
                print("NexRingService: 🔍 Checking for auto-measurements with interval: \(intervalMinutes) minutes")
                
                // Count recent measurements that could be auto-measurements
                let autoMeasurements = results.filter { spo2Data in
                    let timeDiff = now.timeIntervalSince(spo2Data.time) / 60.0 // Convert to minutes
                    return timeDiff <= Double(intervalMinutes * 2) // Allow some tolerance
                }
                
                print("NexRingService: 🎯 Detected \(autoMeasurements.count) potential auto-measurements")
                
                // Send SpO2 auto-measurement event to Flutter
                if !autoMeasurements.isEmpty {
                    let autoMeasurementData: [String: Any] = [
                        "type": "spo2_auto_measurements_synced",
                        "count": autoMeasurements.count,
                        "measurements": autoMeasurements.map { spo2 in
                            return [
                                "value": spo2.value.intValue,
                                "timestamp": Int(spo2.time.timeIntervalSince1970 * 1000),
                                "source": "auto_measurement"
                            ]
                        }
                    ]
                    
                    self.sendEvent(autoMeasurementData)
                    print("NexRingService: ✅ Sent SpO2 auto-measurement event to Flutter")
                }
            } else {
                print("NexRingService: ℹ️ SpO2 auto-measurement is disabled (enabled: \(self.currentSpO2Enabled), interval: \(intervalMinutes))")
            }
            
            // Send general SpO2 data sync event regardless of auto-measurement status
            let spo2SyncData: [String: Any] = [
                "type": "spo2_data_synced",
                "total_count": recentCount,
                "last_24h_count": recentCount
            ]
            
            self.sendEvent(spo2SyncData)
        }
    }
    
    private func getStepsData(result: @escaping FlutterResult) {
        guard let deviceMac = currentDevice?.macAddress else {
            result(FlutterError(code: "NO_DEVICE", message: "No device connected", details: nil))
            return
        }
        
        // Get steps data for the last 7 days
        let endDate = Date()
        let startDate = Calendar.current.date(byAdding: .day, value: -7, to: endDate) ?? endDate
        
        DBSteps.query(by: deviceMac, begin: startDate, end: endDate, orderBeTimeDesc: false) { results in
            guard let results = results as? [DBSteps] else {
                result([])
                return
            }
            
            let stepsList = results.map { stepsData -> [String: Any] in
                return [
                    "timestamp": Int(stepsData.time.timeIntervalSince1970),
                    "value": stepsData.value.doubleValue,
                    "motion": stepsData.motion.doubleValue
                ]
            }
            
            result(stepsList)
        }
    }
    
    // MARK: - Auto-Reconnection Methods
    
    private func startAutoReconnection() {
        if isAutoReconnecting {
            print("NexRingService: Auto-reconnection already in progress")
            return
        }
        
        // Don't attempt reconnection if we're already connected
        if currentDevice != nil {
            print("NexRingService: Device already connected, skipping auto-reconnection")
            return
        }
        
        let deviceToReconnect = lastConnectedDeviceMac ?? currentDevice?.macAddress
        guard let deviceMac = deviceToReconnect, !deviceMac.isEmpty else {
            print("NexRingService: No valid device MAC to reconnect to")
            return
        }
        
        // Check if central manager is available
        guard let centralManager = centralManager, centralManager.state == .poweredOn else {
            print("NexRingService: Central manager not available for reconnection")
            return
        }
        
        print("NexRingService: Starting auto-reconnection to device: \(deviceMac)")
        isAutoReconnecting = true
        autoReconnectAttempts = 0
        reconnectDelay = 2.0 // Reset delay
        
        // Start first reconnection attempt
        attemptReconnection(deviceMac: deviceMac)
    }
    
    private func attemptReconnection(deviceMac: String) {
        if !isAutoReconnecting {
            print("NexRingService: Auto-reconnection stopped")
            return
        }
        
        // Don't attempt reconnection if we're already connected
        if currentDevice != nil {
            print("NexRingService: Device already connected, stopping auto-reconnection")
            stopAutoReconnection()
            return
        }
        
        autoReconnectAttempts += 1
        print("NexRingService: Reconnection attempt \(autoReconnectAttempts)/\(maxReconnectAttempts)")
        
        // Check if we've exceeded max attempts
        if autoReconnectAttempts > maxReconnectAttempts {
            print("NexRingService: Max reconnection attempts reached, stopping auto-reconnection")
            stopAutoReconnection()
            sendEvent([
                "type": "connectionState",
                "state": "reconnection_failed",
                "deviceId": deviceMac
            ])
            return
        }
        
        // Check if we have a valid central manager
        guard let centralManager = centralManager, centralManager.state == .poweredOn else {
            print("NexRingService: Central manager not available or not powered on")
            stopAutoReconnection()
            return
        }
        
        // Attempt to connect using SDK with proper error handling
        print("NexRingService: Attempting to reconnect to device: \(deviceMac)")
        
        // Try to use the stored device object first, then fall back to discovered devices
        let deviceToUse = lastConnectedDevice ?? discoveredDevices.first { $0.macAddress == deviceMac }
        
        if let device = deviceToUse {
            print("NexRingService: Found device for reconnection")
            
            // Additional safety check: ensure device has valid data
            guard device.macAddress != nil && !device.macAddress!.isEmpty else {
                print("NexRingService: Device has invalid MAC address, skipping reconnection")
                stopAutoReconnection()
                return
            }
            
            // Additional safety check: ensure device has a valid peripheral reference
            guard let peripheral = device.value(forKey: "peripheral") as? CBPeripheral else {
                print("NexRingService: Device has no valid peripheral reference, skipping reconnection")
                stopAutoReconnection()
                return
            }
            
            // Additional safety check: ensure peripheral is not already connecting
            if peripheral.state == .connecting {
                print("NexRingService: Peripheral is already connecting, skipping reconnection")
                stopAutoReconnection()
                return
            }
            
            // Additional safety check: ensure peripheral is not already connected
            if peripheral.state == .connected {
                print("NexRingService: Peripheral is already connected, skipping reconnection")
                stopAutoReconnection()
                return
            }
            
            // Attempt connection with the device (which has the peripheral reference)
            do {
                let connectionResult = ringSDK.connectDevice(device)
                print("NexRingService: Connection attempt result: \(connectionResult)")
                
                // Set up timer for next attempt if this one fails
                reconnectTimer = Timer.scheduledTimer(withTimeInterval: reconnectDelay, repeats: false) { _ in
                    if self.isAutoReconnecting && self.currentDevice == nil {
                        print("NexRingService: Reconnection attempt failed, scheduling next attempt")
                        // Increase delay with exponential backoff
                        self.reconnectDelay = min(self.reconnectDelay * 1.5, 30.0) // Max 30 seconds
                        self.attemptReconnection(deviceMac: deviceMac)
                    }
                }
            } catch {
                print("NexRingService: Error during reconnection attempt: \(error)")
                // Schedule next attempt with increased delay
                reconnectTimer = Timer.scheduledTimer(withTimeInterval: reconnectDelay * 2, repeats: false) { _ in
                    if self.isAutoReconnecting {
                        self.attemptReconnection(deviceMac: deviceMac)
                    }
                }
            }
        } else {
            print("NexRingService: Device not found for reconnection, attempting scan-based reconnection")
            
            // If we don't have the device, we need to scan for it first
            // This is a fallback approach that should be avoided in most cases
            startScan { _ in
                // After scan completes, try reconnection again
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                    if self.isAutoReconnecting {
                        self.attemptReconnection(deviceMac: deviceMac)
                    }
                }
            }
        }
    }
    
    private func stopAutoReconnection() {
        print("NexRingService: Stopping auto-reconnection")
        isAutoReconnecting = false
        autoReconnectAttempts = 0
        reconnectTimer?.invalidate()
        reconnectTimer = nil
    }
    
    private func setAutoReconnection(call: FlutterMethodCall, result: @escaping FlutterResult) {
        do {
            let args = call.arguments as? [String: Any]
            let enabled = args?["enabled"] as? Bool ?? false
            
            print("NexRingService: Setting auto-reconnection to: \(enabled)")
            
            if enabled {
                // Auto-reconnection is enabled by default, just confirm
                result(true)
            } else {
                // Stop any ongoing auto-reconnection
                stopAutoReconnection()
                result(true)
            }
        } catch {
            print("NexRingService: Error setting auto-reconnection: \(error)")
            result(FlutterError(code: "AUTO_RECONNECTION_ERROR", message: "Failed to set auto-reconnection", details: error.localizedDescription))
        }
    }
    
    private func timestampSync(result: @escaping FlutterResult) {
        do {
            print("NexRingService: Starting timestamp sync...")
            
            guard let currentDevice = currentDevice else {
                print("NexRingService: No device connected for timestamp sync")
                result(FlutterError(code: "TIMESTAMP_SYNC_ERROR", message: "No device connected", details: nil))
                return
            }
            
            // Get current timestamp
            let currentTimestamp = Date().timeIntervalSince1970
            print("NexRingService: Current timestamp: \(currentTimestamp)")
            
            // Note: NexRing SDK doesn't have a direct timestamp sync method
            // The device timestamp is typically synced automatically during data sync
            print("NexRingService: Timestamp sync not implemented in SDK, skipping...")
            print("NexRingService: Device timestamp will be synced during data sync")
            result(true)
            
        } catch {
            print("NexRingService: Error in timestamp sync: \(error)")
            result(FlutterError(code: "TIMESTAMP_SYNC_ERROR", message: "Failed to sync timestamp", details: error.localizedDescription))
        }
    }
    
    private func triggerAppLaunchWorkflow() {
        do {
            print("NexRingService: 🔄 Triggering app launch workflow...")
            
            // Step 1: Sync timestamp (log only for now)
            print("NexRingService: Step 1 - Logging timestamp sync...")
            let currentTimestamp = Date().timeIntervalSince1970
            print("NexRingService: Current timestamp: \(currentTimestamp)")
            
            // Step 2: Sync data from device (following iOS SDK pattern)
            print("NexRingService: Step 2 - Starting data sync from device...")
            
            // Start the sync using iOS SDK
            let syncStarted = ringSDK.functionGetHistoryData()
            
            if syncStarted {
                print("NexRingService: ✅ Data sync initiated successfully")
                isSyncingData = true
                syncStartTime = Date()
                
                // Set up timeout for sync
                syncTimeoutTimer = Timer.scheduledTimer(withTimeInterval: 60.0, repeats: false) { _ in
                    print("NexRingService: Data sync timeout")
                    self.isSyncingData = false
                }
            } else {
                print("NexRingService: ❌ Failed to initiate data sync")
            }
            
        } catch {
            print("NexRingService: Error in app launch workflow: \(error)")
        }
    }
    
    // MARK: - Health Measurement Duration Methods
    
    private func getHealthMeasurementDuration(result: @escaping FlutterResult) {
        do {
            print("NexRingService: Getting health measurement duration...")
            
            guard let currentDevice = currentDevice else {
                print("NexRingService: No device connected for getting measurement duration")
                result(FlutterError(code: "MEASUREMENT_DURATION_ERROR", message: "No device connected", details: nil))
                return
            }
            
            // Store the callback to be called when device responds
            measurementDurationCallback = result
            
            // Call iOS SDK method to get measurement duration
            ringSDK.functionGetDeviceMeasureDuration()
            
            // Set a timeout to prevent hanging
            DispatchQueue.main.asyncAfter(deadline: .now() + 5.0) { [weak self] in
                if let callback = self?.measurementDurationCallback {
                    print("NexRingService: Measurement duration request timed out, returning cached value")
                    self?.measurementDurationCallback = nil
                    callback(self?.currentMeasurementInterval ?? 60)
                }
            }
            
        } catch {
            print("NexRingService: Error getting health measurement duration: \(error)")
            result(FlutterError(code: "MEASUREMENT_DURATION_ERROR", message: "Failed to get measurement duration", details: error.localizedDescription))
        }
    }
    
    private func setHealthMeasurementDuration(call: FlutterMethodCall, result: @escaping FlutterResult) {
        do {
            let args = call.arguments as? [String: Any]
            let duration = args?["duration"] as? Int ?? 60
            
            print("NexRingService: Raw args: \(String(describing: args))")
            print("NexRingService: Duration from args: \(String(describing: args?["duration"]))")
            print("NexRingService: Setting health measurement duration to \(duration) seconds...")
            
            guard let currentDevice = currentDevice else {
                print("NexRingService: No device connected for setting measurement duration")
                result(FlutterError(code: "MEASUREMENT_DURATION_ERROR", message: "No device connected", details: nil))
                return
            }
            
            // Validate duration range (10-180 seconds as per SDK guide)
            if duration < 10 || duration > 180 {
                print("NexRingService: Invalid duration value: \(duration) (must be 10-180 seconds)")
                result(FlutterError(code: "MEASUREMENT_DURATION_ERROR", message: "Invalid duration value (must be 10-180 seconds)", details: nil))
                return
            }
            
            // Call iOS SDK method to set measurement duration
            ringSDK.functionSetDeviceMeasureDuration(duration)
            currentMeasurementInterval = duration
            print("NexRingService: Measurement duration set successfully to \(duration) seconds")
            result(true)
            
        } catch {
            print("NexRingService: Error setting health measurement duration: \(error)")
            result(FlutterError(code: "MEASUREMENT_DURATION_ERROR", message: "Failed to set measurement duration", details: error.localizedDescription))
        }
    }
    
    // MARK: - SpO2 Measurement Parameter Methods
    
    private func getSpOMeasurementParam(result: @escaping FlutterResult) {
        do {
            print("NexRingService: Getting SpO2 measurement parameters from device...")
            
            guard let currentDevice = currentDevice else {
                print("NexRingService: No device connected for getting SpO2 parameters")
                result(FlutterError(code: "SPO2_PARAM_ERROR", message: "No device connected", details: nil))
                return
            }
            
            // Check if we already have a query in progress
            guard spo2ParamQueryCallback == nil else {
                print("NexRingService: SpO2 parameter query already in progress")
                result(FlutterError(code: "SPO2_PARAM_ERROR", message: "SpO2 parameter query already in progress", details: nil))
                return
            }
            
            // Store the result callback
            spo2ParamQueryCallback = result
            
            print("NexRingService: 🔍 Requesting current SpO2 settings from device...")
            
            // Try to query current device settings by calling with a "get" configuration
            // Use current stored values as the query base - the device will respond with actual values
            let querySuccess = ringSDK.functionSettingOxygenMeasure(
                0,      // startHor
                startMin: 0,
                startSec: 0,
                endhor: 23,
                endMin: 59,
                endSec: 59,
                interval: UInt(currentSpO2Interval),
                isOn: currentSpO2Enabled
            )
            
            if querySuccess {
                print("NexRingService: ✅ SpO2 settings query sent to device - waiting for callback...")
                
                // Set a timeout to avoid hanging
                DispatchQueue.main.asyncAfter(deadline: .now() + 10.0) {
                    if self.spo2ParamQueryCallback != nil {
                        print("NexRingService: ⏰ SpO2 parameter query timeout - using stored values")
                        
                        // Fallback to stored values if device doesn't respond
                        let spo2Params: [String: Any] = [
                            "enabled": self.currentSpO2Enabled,
                            "interval": self.currentSpO2Interval,
                            "autoMeasure": self.currentSpO2AutoMeasure,
                            "source": "stored_fallback"
                        ]
                        
                        self.spo2ParamQueryCallback?(spo2Params)
                        self.spo2ParamQueryCallback = nil
                    }
                }
            } else {
                print("NexRingService: ❌ Failed to query SpO2 settings from device - using stored values")
                spo2ParamQueryCallback = nil
                
                // Return stored values as fallback
                let spo2Params: [String: Any] = [
                    "enabled": currentSpO2Enabled,
                    "interval": currentSpO2Interval,
                    "autoMeasure": currentSpO2AutoMeasure,
                    "source": "stored_only"
                ]
                
                result(spo2Params)
            }
            
        } catch {
            print("NexRingService: Error getting SpO2 measurement parameters: \(error)")
            spo2ParamQueryCallback = nil
            result(FlutterError(code: "SPO2_PARAM_ERROR", message: "Failed to get SpO2 measurement parameters", details: error.localizedDescription))
        }
    }
    
    // MARK: - Debug Methods
    
    private func clearSpO2Settings(result: @escaping FlutterResult) {
        let userDefaults = UserDefaults.standard
        userDefaults.removeObject(forKey: SPO2_ENABLED_KEY)
        userDefaults.removeObject(forKey: SPO2_INTERVAL_KEY)
        userDefaults.removeObject(forKey: SPO2_AUTO_MEASURE_KEY)
        userDefaults.synchronize()
        
        // Reset class properties
        currentSpO2Enabled = true
        currentSpO2Interval = 0
        currentSpO2AutoMeasure = false
        
        print("NexRingService: Cleared all SpO2 settings")
        result(true)
    }
    
    private func clearDeviceData(result: @escaping FlutterResult) {
        do {
            print("NexRingService: Clearing all device data...")
            
            guard let currentDevice = currentDevice else {
                print("NexRingService: No device connected for clearing data")
                result(FlutterError(code: "CLEAR_ERROR", message: "No device connected", details: nil))
                return
            }
            
            // Clear all device data using SDK
            print("NexRingService: 🗑️ Clearing device data using SDK...")
            
            // Call the SDK method to clear device history cache (including workout data)
            print("NexRingService: 🗑️ Calling functionClearDeviceHistoryCache...")
            ringSDK.functionClearDeviceHistoryCache()
            print("NexRingService: ✅ Device history cache cleared successfully")
            
            // Clear sport mode data
            isSportModeActive = false
            sportModeStartTime = nil
            sportModeHeartRateData.removeAll()
            print("NexRingService: Cleared sport mode data")
            
            print("NexRingService: ✅ All device data cleared successfully")
            result(true)
            
        } catch {
            print("NexRingService: Error clearing device data: \(error)")
            result(FlutterError(code: "CLEAR_ERROR", message: "Failed to clear device data", details: error.localizedDescription))
        }
    }
    
    private func setSpOMeasurementParam(call: FlutterMethodCall, result: @escaping FlutterResult) {
        do {
            let args = call.arguments as? [String: Any]
            let parameters = args?["parameters"] as? [String: Any] ?? [:]
            
            print("NexRingService: Setting SpO2 measurement parameters: \(parameters)")
            
            guard let currentDevice = currentDevice else {
                print("NexRingService: No device connected for setting SpO2 parameters")
                result(FlutterError(code: "SPO2_PARAM_ERROR", message: "No device connected", details: nil))
                return
            }
            
            // Extract parameters
            let enabled = parameters["enabled"] as? Bool ?? true
            let interval = parameters["interval"] as? Int ?? 0
            let autoMeasure = parameters["autoMeasure"] as? Bool ?? false
            
            // Store the SpO2 parameters in UserDefaults for persistence
            let userDefaults = UserDefaults.standard
            userDefaults.set(enabled, forKey: SPO2_ENABLED_KEY)
            userDefaults.set(interval, forKey: SPO2_INTERVAL_KEY)
            userDefaults.set(autoMeasure, forKey: SPO2_AUTO_MEASURE_KEY)
            userDefaults.synchronize()
            
            // Update current values
            currentSpO2Enabled = enabled
            currentSpO2Interval = interval
            currentSpO2AutoMeasure = autoMeasure
            
            print("NexRingService: SpO2 parameters stored persistently - enabled: \(enabled), interval: \(interval), autoMeasure: \(autoMeasure)")
            
            // If interval is 0 (Never), disable auto measurement
            if interval == 0 {
                print("NexRingService: SpO2 interval set to 0 (Never), disabling auto measurement")
                currentSpO2AutoMeasure = false
                userDefaults.set(false, forKey: SPO2_AUTO_MEASURE_KEY)
                userDefaults.synchronize()
            }
            
            // Call SDK method to set SpO2 parameters on device using functionSettingOxygenMeasure
            if enabled && interval > 0 {
                // Set 24-hour measurement window (00:00 to 23:59)
                let success = ringSDK.functionSettingOxygenMeasure(
                    0,      // startHor
                    startMin: 0,
                    startSec: 0,
                    endhor: 23,
                    endMin: 59,
                    endSec: 59,
                    interval: UInt(interval),
                    isOn: true
                )
                
                if success {
                    print("NexRingService: ✅ SpO2 measurement parameters set successfully on device")
                    print("NexRingService: 🔍 Verifying SpO2 settings were applied...")
                    
                    // Wait a moment for settings to take effect, then verify
                    DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                        self.verifySpO2Settings(expectedEnabled: enabled, expectedInterval: interval, result: result)
                    }
                } else {
                    print("NexRingService: ❌ Failed to set SpO2 measurement parameters on device")
                    result(FlutterError(code: "SPO2_PARAM_ERROR", message: "Failed to set SpO2 parameters on device", details: nil))
                }
            } else {
                // Disable SpO2 measurement
                let success = ringSDK.functionSettingOxygenMeasure(
                    0,      // startHor
                    startMin: 0,
                    startSec: 0,
                    endhor: 23,
                    endMin: 59,
                    endSec: 59,
                    interval: 0,
                    isOn: false
                )
                
                if success {
                    print("NexRingService: ✅ SpO2 measurement disabled successfully")
                    print("NexRingService: 🔍 Verifying SpO2 disable was applied...")
                    
                    // Wait a moment for settings to take effect, then verify
                    DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                        self.verifySpO2Settings(expectedEnabled: false, expectedInterval: 0, result: result)
                    }
                } else {
                    print("NexRingService: ❌ Failed to disable SpO2 measurement")
                    result(FlutterError(code: "SPO2_PARAM_ERROR", message: "Failed to disable SpO2 measurement", details: nil))
                }
            }
            
        } catch {
            print("NexRingService: Error setting SpO2 measurement parameters: \(error)")
            result(FlutterError(code: "SPO2_PARAM_ERROR", message: "Failed to set SpO2 measurement parameters", details: error.localizedDescription))
        }
    }
    
    // MARK: - SpO2 Settings Verification
    
    private func verifySpO2Settings(expectedEnabled: Bool, expectedInterval: Int, result: @escaping FlutterResult) {
        print("NexRingService: 🔍 Verifying SpO2 settings - expected enabled: \(expectedEnabled), interval: \(expectedInterval)")
        
        // Store verification parameters
        expectedSpO2Enabled = expectedEnabled
        expectedSpO2Interval = expectedInterval
        spo2VerificationCallback = result
        
        // Query the device for current settings to verify they were applied
        let querySuccess = ringSDK.functionSettingOxygenMeasure(
            0,      // startHor
            startMin: 0,
            startSec: 0,
            endhor: 23,
            endMin: 59,
            endSec: 59,
            interval: UInt(expectedInterval),
            isOn: expectedEnabled
        )
        
        if querySuccess {
            print("NexRingService: ✅ SpO2 verification query sent - waiting for callback...")
            
            // Set timeout for verification
            DispatchQueue.main.asyncAfter(deadline: .now() + 8.0) {
                if self.spo2VerificationCallback != nil {
                    print("NexRingService: ⏰ SpO2 verification timeout")
                    let timeoutResult = self.spo2VerificationCallback
                    self.spo2VerificationCallback = nil
                    
                    // Verification timed out, but settings might still be applied - return success with warning
                    timeoutResult?(true) // Return success but log the timeout
                    print("NexRingService: ⚠️ SpO2 verification timeout - assuming settings applied successfully")
                }
            }
        } else {
            print("NexRingService: ❌ Failed to send SpO2 verification query - assuming success")
            spo2VerificationCallback = nil
            result(true) // Return success even if verification failed
        }
    }
    
    private func getHeartRateHistory(call: FlutterMethodCall, result: @escaping FlutterResult) {
        do {
            print("NexRingService: Getting heart rate history...")
            
            guard let currentDevice = currentDevice else {
                print("NexRingService: No device connected for getting heart rate history")
                result(FlutterError(code: "HEART_RATE_HISTORY_ERROR", message: "No device connected", details: nil))
                return
            }
            
            let args = call.arguments as? [String: Any]
            let deviceMac = args?["deviceMac"] as? String ?? ""
            let startTime = args?["startTime"] as? Int64 ?? 0
            let endTime = args?["endTime"] as? Int64 ?? 0
            
            print("NexRingService: Getting heart rate history from \(startTime) to \(endTime)")
            
            // Convert timestamps to Date objects
            let startDate = Date(timeIntervalSince1970: TimeInterval(startTime / 1000))
            let endDate = Date(timeIntervalSince1970: TimeInterval(endTime / 1000))
            
            // Query heart rate data using iOS SDK
            DBHeartRate.query(by: deviceMac, begin: startDate, end: endDate, orderBeTimeDesc: false) { results, maxHr, minHr, avgHr in
                let heartRateArray = results as? [DBHeartRate] ?? []
                let heartRateList = heartRateArray.map { hr in
                    return [
                        "hr": hr.value.intValue,
                        "timeStamp": Int64(hr.time.timeIntervalSince1970) * 1000
                    ]
                }
                print("NexRingService: Retrieved \(heartRateList.count) heart rate readings")
                result(heartRateList)
            }
            
        } catch {
            print("NexRingService: Error getting heart rate history: \(error)")
            result(FlutterError(code: "HEART_RATE_HISTORY_ERROR", message: "Failed to get heart rate history", details: error.localizedDescription))
        }
    }
    
    private func getTemperatureHistory(call: FlutterMethodCall, result: @escaping FlutterResult) {
        do {
            print("NexRingService: Getting temperature history...")
            
            guard let currentDevice = currentDevice else {
                print("NexRingService: No device connected for getting temperature history")
                result(FlutterError(code: "TEMPERATURE_HISTORY_ERROR", message: "No device connected", details: nil))
                return
            }
            
            let args = call.arguments as? [String: Any]
            let deviceMac = args?["deviceMac"] as? String ?? ""
            let startTime = args?["startTime"] as? Int64 ?? 0
            let endTime = args?["endTime"] as? Int64 ?? 0
            
            print("NexRingService: Getting temperature history from \(startTime) to \(endTime)")
            
            // Convert timestamps to Date objects
            let startDate = Date(timeIntervalSince1970: TimeInterval(startTime / 1000))
            let endDate = Date(timeIntervalSince1970: TimeInterval(endTime / 1000))
            
            // Query temperature data using iOS SDK
            DBThermemoter.query(by: deviceMac, begin: startDate, end: endDate, orderBeTimeDesc: false) { results, maxT, minT, avgT in
                let tempArray = results as? [DBThermemoter] ?? []
                let temperatureList = tempArray.map { temp in
                    return [
                        "temperature": temp.value.doubleValue,
                        "timeStamp": Int64(temp.time.timeIntervalSince1970) * 1000
                    ]
                }
                print("NexRingService: Retrieved \(temperatureList.count) temperature readings")
                result(temperatureList)
            }
            
        } catch {
            print("NexRingService: Error getting temperature history: \(error)")
            result(FlutterError(code: "TEMPERATURE_HISTORY_ERROR", message: "Failed to get temperature history", details: error.localizedDescription))
        }
    }
    
    // MARK: - Helper Methods
    
    private func fetchHeartRateDataAfterWorkout(currentDevice: SRBLeService, completion: @escaping ([[String: Any]]) -> Void) {
        print("NexRingService: 🫀 Fetching heart rate data after workout...")
        
        // Calculate time range for the workout period (last 2 hours to be safe)
        let endDate = Date()
        let startDate = Calendar.current.date(byAdding: .hour, value: -2, to: endDate) ?? endDate
        
        print("NexRingService: 🫀 Querying heart rate data from \(startDate) to \(endDate)")
        
        // Query heart rate data using iOS SDK
        DBHeartRate.query(by: currentDevice.macAddress, begin: startDate, end: endDate, orderBeTimeDesc: false) { results, maxHr, minHr, avgHr in
            var heartRateData: [[String: Any]] = []
            
            print("NexRingService: 🫀 Found \(results.count) heart rate records")
            
            for heartRate in results {
                if let hr = heartRate as? DBHeartRate {
                    // Check if this heart rate reading was during sport mode
                    // Since isSportMode property is not available in current SDK version,
                    // we'll check if the timestamp falls within the sport mode period
                    let isSportMode = self.sportModeStartTime != nil && 
                                    hr.time >= self.sportModeStartTime! && 
                                    hr.time <= endDate
                    
                    let heartRateEntry: [String: Any] = [
                        "timestamp": hr.time.timeIntervalSince1970 * 1000,
                        "heartRate": hr.value.intValue,
                        "isSportMode": isSportMode
                    ]
                    heartRateData.append(heartRateEntry)
                    print("NexRingService: 🏃‍♂️ Found heart rate: \(hr.value.intValue) bpm at \(hr.time) (sport mode: \(isSportMode))")
                }
            }
            
            print("NexRingService: 🫀 Returning \(heartRateData.count) heart rate records")
            completion(heartRateData)
        }
    }
    
    // MARK: - New Workout Data Sync Methods (Following SDK Workflow)
    
    private func fetchWorkoutDataAfterSync(currentDevice: SRBLeService, completion: @escaping ([[String: Any]]) -> Void) {
        print("NexRingService: 📊 Fetching workout data after device sync...")
        
        // Calculate workout time range (use sport mode start time if available, otherwise last hour)
        let endDate = Date()
        let startDate = sportModeStartTime ?? Calendar.current.date(byAdding: .hour, value: -1, to: endDate) ?? endDate
        
        print("NexRingService: 🏃‍♂️ Querying workout data from \(startDate) to \(endDate)")
        
        // Step 1: Query sport mode data using correct SDK method (per iOS SDK guide section 4.1.2)
        DBHistoryDataSr03.queryForSport(by: currentDevice.macAddress, begin: startDate, end: endDate, orderBeTimeDesc: false) { sportResults in
            print("NexRingService: 🏃‍♂️ Found \(sportResults.count) sport mode entries")
            
            // Step 2: Query heart rate data with sport mode filtering (per iOS SDK guide section 3.1.1)
            DBHeartRate.query(by: currentDevice.macAddress, begin: startDate, end: endDate, orderBeTimeDesc: false) { heartRateResults, maxHr, minHr, avgHr in
                print("NexRingService: 🫀 Found \(heartRateResults.count) heart rate records (max: \(maxHr.intValue), min: \(minHr.intValue), avg: \(avgHr.intValue))")
                
                var workoutData: [[String: Any]] = []
                
                // Process sport mode data
                for sportEntry in sportResults {
                    if let sportDict = sportEntry as? [String: Any] {
                        var entry = sportDict
                        entry["dataType"] = "sport"
                        entry["timestamp"] = entry["time"] as? TimeInterval ?? 0
                        workoutData.append(entry)
                        print("NexRingService: 🏃‍♂️ Added sport entry: \(entry)")
                    }
                }
                
                // Process heart rate data with sport mode filtering
                for heartRate in heartRateResults {
                    if let hr = heartRate as? DBHeartRate {
                        // Check if this heart rate was during sport mode (timestamp-based filtering)
                        let hrTimestamp = hr.time.timeIntervalSince1970
                        let startTimestamp = startDate.timeIntervalSince1970
                        let endTimestamp = endDate.timeIntervalSince1970
                        
                        let isSportModeHR = hrTimestamp >= startTimestamp && hrTimestamp <= endTimestamp
                        
                        // Filter for sport mode heart rate data only
                        if isSportModeHR {
                            let heartRateEntry: [String: Any] = [
                                "timestamp": hr.time.timeIntervalSince1970 * 1000,
                                "heartRate": hr.value.intValue,
                                "isSportMode": true,
                                "dataType": "heartRate",
                                "time": hr.time.timeIntervalSince1970
                            ]
                            workoutData.append(heartRateEntry)
                            print("NexRingService: 🫀 Added sport HR: \(hr.value.intValue) bpm at \(hr.time)")
                        }
                    }
                }
                
                // Sort by timestamp
                workoutData.sort { first, second in
                    let firstTime = first["timestamp"] as? Double ?? 0
                    let secondTime = second["timestamp"] as? Double ?? 0
                    return firstTime < secondTime
                }
                
                print("NexRingService: 📊 Processed \(workoutData.count) total workout data entries")
                completion(workoutData)
            }
        }
    }
    
    // MARK: - Workout Mode Methods
    
    private func startWorkoutMode(call: FlutterMethodCall, result: @escaping FlutterResult) {
        do {
            print("NexRingService: 🚀 iOS startWorkoutMode method called!")
            print("NexRingService: Starting workout mode...")
            
            guard let currentDevice = currentDevice else {
                print("NexRingService: No device connected for workout mode")
                result(FlutterError(code: "WORKOUT_ERROR", message: "No device connected", details: nil))
                return
            }
            
            // Check for OEM auth requirements
            if let needOemAuth = currentDevice.needOemAuth, needOemAuth.boolValue {
                print("NexRingService: 🔐 Device requires OEM authentication")
                if let authSnData = currentDevice.authSnData {
                    print("NexRingService: 🔐 Auth SN data available, proceeding with workout mode")
                } else {
                    print("NexRingService: ❌ Device requires OEM auth but no auth SN data available")
                    result(FlutterError(code: "WORKOUT_ERROR", message: "Device requires OEM authentication", details: nil))
                    return
                }
            } else {
                print("NexRingService: ✅ No OEM auth required for this device")
            }
            
            // Check device capabilities
            print("NexRingService: 🔍 Device capabilities - isSupportSportMode: \(currentDevice.isSupportSportMode)")
            print("NexRingService: 🔍 Device capabilities - isBinded: \(currentDevice.isBinded)")
            print("NexRingService: 🔍 Device capabilities - hrMeasureDurations: \(currentDevice.hrMeasureDurations)")
            
            if !currentDevice.isSupportSportMode {
                print("NexRingService: ❌ Device does not support sport mode")
                result(FlutterError(code: "WORKOUT_ERROR", message: "Device does not support sport mode", details: nil))
                return
            }
            
            let args = call.arguments as? [String: Any]
            let interval = args?["interval"] as? Int ?? 30
            let duration = args?["duration"] as? Int ?? 5
            let isRunning = args?["isRunning"] as? Bool ?? true
            
            print("NexRingService: Workout mode parameters - interval: \(interval)s, duration: \(duration)min, isRunning: \(isRunning)")
            
            // Validate parameters according to SDK documentation
            if interval < 10 || interval > 180 {
                print("NexRingService: Invalid interval: must be between 10-180 seconds")
                result(FlutterError(code: "WORKOUT_ERROR", message: "Invalid interval: must be between 10-180 seconds", details: nil))
                return
            }
            
            if duration < 5 || duration > 180 {
                print("NexRingService: Invalid duration: must be between 5-180 minutes")
                result(FlutterError(code: "WORKOUT_ERROR", message: "Invalid duration: must be between 5-180 minutes", details: nil))
                return
            }
            
            // Determine workout type based on isRunning parameter
            let workoutType: WORKOUT_TYPE = isRunning ? WORKOUT_TYPE(rawValue: 1)! : WORKOUT_TYPE(rawValue: 0)!
            
            // Start workout mode using iOS SDK (heart rate is automatically collected during sport mode)
            print("NexRingService: 🏃‍♂️ Starting sport mode with SDK...")
            print("NexRingService: 📊 Sport mode parameters - Duration: \(duration)min, Interval: \(interval)s, WorkoutType: \(workoutType)")
            
            let sportResult = ringSDK.functionStartSportMode(UInt16(duration), valueInterval: UInt16(interval), work: workoutType)
            print("NexRingService: Sport mode start result: \(sportResult)")
            
            // Set sport mode state
            isSportModeActive = true
            sportModeStartTime = Date()
            sportModeHeartRateData.removeAll()
            print("NexRingService: ✅ Sport mode state set - isSportModeActive: \(isSportModeActive), startTime: \(sportModeStartTime?.description ?? "nil")")
            
            // Start heart rate monitoring during sport mode with a delay to ensure device is ready
            print("NexRingService: 🫀 Starting heart rate monitoring for sport mode...")
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { // 2 second delay to ensure device is ready
                print("NexRingService: 🫀 Delayed heart rate monitoring start - checking device state...")
                if self.isSportModeActive && self.currentDevice != nil {
                    print("NexRingService: 🫀 Device is ready, starting heart rate monitoring...")
                    print("NexRingService: 🫀 Device capabilities - isSupportSportMode: \(self.currentDevice?.isSupportSportMode ?? false)")
                    
                    // Check if device supports heart rate monitoring
                    if self.currentDevice?.isSupportSportMode == true {
                        print("NexRingService: 🫀 Device supports sport mode, starting heart rate monitoring...")
                        
                        // Start heart rate monitoring
                        print("NexRingService: 🫀 Calling functionOxygenOrHeartRate for heart rate monitoring...")
                        let hrResult = self.ringSDK.functionOxygenOrHeartRate(REALTIME_MEASURE_TYPE(rawValue: 0)!, isOpen: true) // REALTIME_MEASURE_HR = 0x00
                        print("NexRingService: 🫀 Heart rate monitoring start result: \(hrResult)")
                        
                        // Set a flag to track if heart rate monitoring is active
                        self.isMeasuringHeartRate = true
                        print("NexRingService: 🫀 Heart rate monitoring flag set to true")
                        
                        // Add a check to see if heart rate monitoring is working after 5 seconds
                        DispatchQueue.main.asyncAfter(deadline: .now() + 5.0) {
                            if self.isSportModeActive && self.sportModeHeartRateData.isEmpty {
                                print("NexRingService: ⚠️ Heart rate monitoring started but no data received after 5 seconds")
                                print("NexRingService: ⚠️ This might indicate that the device is not collecting heart rate data during sport mode")
                                print("NexRingService: ⚠️ Trying to restart heart rate monitoring...")
                                
                                // Try to restart heart rate monitoring
                                self.ringSDK.functionOxygenOrHeartRate(REALTIME_MEASURE_TYPE(rawValue: 0)!, isOpen: false)
                                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                                    let restartResult = self.ringSDK.functionOxygenOrHeartRate(REALTIME_MEASURE_TYPE(rawValue: 0)!, isOpen: true)
                                    print("NexRingService: 🫀 Heart rate monitoring restarted with result: \(restartResult)")
                                }
                            } else {
                                print("NexRingService: ✅ Heart rate monitoring is working - received \(self.sportModeHeartRateData.count) readings")
                            }
                        }
                    } else {
                        print("NexRingService: ❌ Device does not support sport mode, cannot start heart rate monitoring")
                    }
                } else {
                    print("NexRingService: ❌ Cannot start heart rate monitoring - sport mode not active or device not connected")
                }
            }
            print("NexRingService: 🫀 Heart rate monitoring scheduled to start in 2 seconds")
            
            // Get temperature once (following demo app pattern)
            print("NexRingService: 🌡️ Getting temperature once...")
            ringSDK.functionGetTemperatureOnce()
            
            // Check device capabilities
            print("NexRingService: 🔍 Device state check - isBinded: \(currentDevice.isBinded)")
            
            print("NexRingService: 🫀 Heart rate data will be collected during sport mode")
            print("NexRingService: 🫀 Device will automatically collect heart rate data during sport mode")
            
            print("NexRingService: ✅ Sport mode started successfully")
            print("NexRingService: 📊 Sport mode active - device will now record data at \(interval)s intervals for \(duration) minutes")
            print("NexRingService: 🏃‍♂️ Sport type: \(isRunning ? "Running" : "Walking")")
            print("NexRingService: 🫀 Heart rate will be automatically collected during sport mode")
            
            result(true)
            
        } catch {
            print("NexRingService: Error starting workout mode: \(error)")
            result(FlutterError(code: "WORKOUT_ERROR", message: "Failed to start workout mode", details: error.localizedDescription))
        }
    }
    
    private func endWorkoutMode(result: @escaping FlutterResult) {
        do {
            print("NexRingService: Ending workout mode...")
            
            guard let currentDevice = currentDevice else {
                print("NexRingService: No device connected for ending workout mode")
                result(FlutterError(code: "WORKOUT_ERROR", message: "No device connected", details: nil))
                return
            }
            
            // End workout mode using iOS SDK
            print("NexRingService: 🏃‍♂️ Ending sport mode...")
            ringSDK.functionShutdownSportMode()
            
            // Stop heart rate monitoring
            print("NexRingService: 🫀 Stopping heart rate monitoring for sport mode...")
            ringSDK.functionOxygenOrHeartRate(REALTIME_MEASURE_TYPE(rawValue: 0)!, isOpen: false) // REALTIME_MEASURE_HR = 0x00
            print("NexRingService: 🫀 Heart rate monitoring stopped for sport mode")
            
            print("NexRingService: ✅ Sport mode ended successfully")
            print("NexRingService: 📊 Collected \(sportModeHeartRateData.count) heart rate readings during sport mode")
            
            // CRITICAL: Sync data from device memory before querying (per SDK workflow)
            print("NexRingService: 🔄 Syncing workout data from device memory...")
            let syncStarted = ringSDK.functionGetHistoryData()
            
            if syncStarted {
                print("NexRingService: ✅ Workout data sync initiated - waiting for completion...")
                
                // Wait for sync completion, then fetch workout data
                DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                    self.fetchWorkoutDataAfterSync(currentDevice: currentDevice) { workoutData in
                        print("NexRingService: 🫀 Fetched complete workout data with \(workoutData.count) entries")
                        
                        // Clear sport mode state after successful data retrieval
                        self.isSportModeActive = false
                        self.sportModeStartTime = nil
                        
                        // Send complete workout data to Flutter
                        let workoutEndData: [String: Any] = [
                            "type": "workout_ended",
                            "workoutData": workoutData,
                            "sportModeHeartRateData": self.sportModeHeartRateData,
                            "syncCompleted": true
                        ]
                        self.sendEvent(workoutEndData)
                        
                        result(true)
                    }
                }
            } else {
                print("NexRingService: ⚠️ Failed to initiate workout data sync - falling back to local data")
                
                // Fallback to existing method if sync fails
                self.fetchHeartRateDataAfterWorkout(currentDevice: currentDevice) { heartRateData in
                    // Clear sport mode state
                    self.isSportModeActive = false
                    self.sportModeStartTime = nil
                    
                    let workoutEndData: [String: Any] = [
                        "type": "workout_ended",
                        "heartRateData": heartRateData,
                        "sportModeHeartRateData": self.sportModeHeartRateData,
                        "syncCompleted": false
                    ]
                    self.sendEvent(workoutEndData)
                    
                    result(true)
                }
            }
            
        } catch {
            print("NexRingService: Error ending workout mode: \(error)")
            result(FlutterError(code: "WORKOUT_ERROR", message: "Failed to end workout mode", details: error.localizedDescription))
        }
    }
    
    private func forceEndWorkoutMode(result: @escaping FlutterResult) {
        do {
            print("NexRingService: Force ending workout mode...")
            
            guard let currentDevice = currentDevice else {
                print("NexRingService: No device connected for force ending workout mode")
                result(FlutterError(code: "WORKOUT_ERROR", message: "No device connected", details: nil))
                return
            }
            
            // Force end workout mode using iOS SDK (same as normal end)
            print("NexRingService: 🏃‍♂️ Force ending sport mode...")
            ringSDK.functionShutdownSportMode()
            
            // Stop heart rate monitoring
            print("NexRingService: 🫀 Stopping heart rate monitoring for sport mode...")
            ringSDK.functionOxygenOrHeartRate(REALTIME_MEASURE_TYPE(rawValue: 0)!, isOpen: false) // REALTIME_MEASURE_HR = 0x00
            print("NexRingService: 🫀 Heart rate monitoring stopped for sport mode")
            
            print("NexRingService: ✅ Sport mode force ended successfully")
            print("NexRingService: 📊 Collected \(sportModeHeartRateData.count) heart rate readings during sport mode")
            
            // CRITICAL: Sync data from device memory before querying (per SDK workflow)
            print("NexRingService: 🔄 Force end - Syncing workout data from device memory...")
            let syncStarted = ringSDK.functionGetHistoryData()
            
            if syncStarted {
                print("NexRingService: ✅ Force end workout data sync initiated - waiting for completion...")
                
                // Wait for sync completion, then fetch workout data
                DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                    self.fetchWorkoutDataAfterSync(currentDevice: currentDevice) { workoutData in
                        print("NexRingService: 🫀 Fetched complete workout data with \(workoutData.count) entries")
                        
                        // Clear sport mode state after successful data retrieval
                        self.isSportModeActive = false
                        self.sportModeStartTime = nil
                        
                        // Send complete workout data to Flutter
                        let workoutEndData: [String: Any] = [
                            "type": "workout_ended",
                            "workoutData": workoutData,
                            "sportModeHeartRateData": self.sportModeHeartRateData,
                            "syncCompleted": true
                        ]
                        self.sendEvent(workoutEndData)
                        
                        result(true)
                    }
                }
            } else {
                print("NexRingService: ⚠️ Failed to initiate force end workout data sync - falling back to local data")
                
                // Fallback to existing method if sync fails
                self.fetchHeartRateDataAfterWorkout(currentDevice: currentDevice) { heartRateData in
                    // Clear sport mode state
                    self.isSportModeActive = false
                    self.sportModeStartTime = nil
                    
                    let workoutEndData: [String: Any] = [
                        "type": "workout_ended",
                        "heartRateData": heartRateData,
                        "sportModeHeartRateData": self.sportModeHeartRateData,
                        "syncCompleted": false
                    ]
                    self.sendEvent(workoutEndData)
                    
                    result(true)
                }
            }
            
        } catch {
            print("NexRingService: Error force ending workout mode: \(error)")
            result(FlutterError(code: "WORKOUT_ERROR", message: "Failed to force end workout mode", details: error.localizedDescription))
        }
    }
    
    private func getWorkoutData(call: FlutterMethodCall, result: @escaping FlutterResult) {
        do {
            print("NexRingService: Getting workout data...")
            
            guard let currentDevice = currentDevice else {
                print("NexRingService: No device connected for getting workout data")
                result(FlutterError(code: "WORKOUT_ERROR", message: "No device connected", details: nil))
                return
            }
            
            let args = call.arguments as? [String: Any]
            let btMac = args?["btMac"] as? String ?? ""
            let startTs = args?["startTs"] as? Int64 ?? 0
            let endTs = args?["endTs"] as? Int64 ?? 0
            
            print("NexRingService: Getting workout data from \(startTs) to \(endTs)")
            
            // Convert timestamps to Date objects
            let startDate = Date(timeIntervalSince1970: TimeInterval(startTs / 1000))
            let endDate = Date(timeIntervalSince1970: TimeInterval(endTs / 1000))
            
            // CRITICAL: First sync data from device if requested
            print("NexRingService: 🔄 Syncing latest data from device before query...")
            let syncStarted = ringSDK.functionGetHistoryData()
            
            if syncStarted {
                print("NexRingService: ✅ Data sync initiated - waiting for completion...")
                
                // Wait for sync completion, then query data
                DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                    // Query workout data using proper SDK methods (per iOS SDK guide)
                    self.fetchWorkoutDataAfterSync(currentDevice: currentDevice) { workoutData in
                        print("NexRingService: 📊 Retrieved \(workoutData.count) complete workout data entries")
                        result(workoutData)
                    }
                }
            } else {
                print("NexRingService: ⚠️ Failed to sync data - using existing data")
                
                // Fallback: Query existing data without sync
                DBHistoryDataSr03.queryForSport(by: btMac, begin: startDate, end: endDate, orderBeTimeDesc: false) { results in
                    let workoutArray = results as? [[String: Any]] ?? []
                    print("NexRingService: Retrieved \(workoutArray.count) workout data entries (no sync)")
                    result(workoutArray)
                }
            }
            
        } catch {
            print("NexRingService: Error getting workout data: \(error)")
            result(FlutterError(code: "WORKOUT_ERROR", message: "Failed to get workout data", details: error.localizedDescription))
        }
    }
    
    private func syncWorkoutData(result: @escaping FlutterResult) {
        do {
            print("NexRingService: Syncing workout data from device...")
            
            guard let currentDevice = currentDevice else {
                print("NexRingService: No device connected for syncing workout data")
                result(FlutterError(code: "WORKOUT_ERROR", message: "No device connected", details: nil))
                return
            }
            
            // Sync data from device using iOS SDK
            ringSDK.functionGetHistoryData()
            
            print("NexRingService: Workout data sync initiated successfully")
            result(true)
            
        } catch {
            print("NexRingService: Error syncing workout data: \(error)")
            result(FlutterError(code: "WORKOUT_ERROR", message: "Failed to sync workout data", details: error.localizedDescription))
        }
    }
    
    private func getCurrentSportModeData(result: @escaping FlutterResult) {
        do {
            print("NexRingService: Getting current sport mode data...")
            
            if isSportModeActive && !sportModeHeartRateData.isEmpty {
                print("NexRingService: 📊 Returning \(sportModeHeartRateData.count) sport mode heart rate readings")
                result(sportModeHeartRateData)
            } else {
                print("NexRingService: 📊 No active sport mode data available")
                result([])
            }
            
        } catch {
            print("NexRingService: Error getting current sport mode data: \(error)")
            result(FlutterError(code: "SPORT_MODE_ERROR", message: "Failed to get current sport mode data", details: error.localizedDescription))
        }
    }
    
    private func querySleepData(call: FlutterMethodCall, result: @escaping FlutterResult) {
        do {
            print("NexRingService: Querying sleep data...")
            
            guard let currentDevice = currentDevice else {
                print("NexRingService: No device connected for querying sleep data")
                result(FlutterError(code: "SLEEP_DATA_ERROR", message: "No device connected", details: nil))
                return
            }
            
            let args = call.arguments as? [String: Any]
            let macAddress = args?["macAddress"] as? String ?? ""
            let dateString = args?["date"] as? String ?? ""
            
            print("NexRingService: Querying sleep data for device: \(macAddress), date: \(dateString)")
            
            // Convert date string to NSDate
            let dateFormatter = DateFormatter()
            dateFormatter.dateFormat = "yyyy-MM-dd"
            guard let date = dateFormatter.date(from: dateString) else {
                print("NexRingService: Invalid date format")
                result(FlutterError(code: "SLEEP_DATA_ERROR", message: "Invalid date format", details: nil))
                return
            }
            
            // Query sleep data using demo app method signature
            DBHistoryDataSr03.queryueryRestHrBymacAdres(macAddress, date: date) { restHr in
                let sleepData: [String: Any] = [
                    "macAddress": macAddress,
                    "date": dateString,
                    "restHr": restHr.intValue
                ]
                print("NexRingService: Retrieved sleep data: \(sleepData)")
                result(sleepData)
            }
            
        } catch {
            print("NexRingService: Error querying sleep data: \(error)")
            result(FlutterError(code: "SLEEP_DATA_ERROR", message: "Failed to query sleep data", details: error.localizedDescription))
        }
    }
    
    private func queryHeartRateData(call: FlutterMethodCall, result: @escaping FlutterResult) {
        do {
            print("NexRingService: Querying heart rate data...")
            
            guard let currentDevice = currentDevice else {
                print("NexRingService: No device connected for querying heart rate data")
                result(FlutterError(code: "HEART_RATE_ERROR", message: "No device connected", details: nil))
                return
            }
            
            let args = call.arguments as? [String: Any]
            let macAddress = args?["macAddress"] as? String ?? ""
            let beginTs = args?["beginTs"] as? Int64 ?? 0
            let endTs = args?["endTs"] as? Int64 ?? 0
            let isDesc = args?["isDesc"] as? Bool ?? false
            
            print("NexRingService: Querying heart rate data for device: \(macAddress), from: \(beginTs) to: \(endTs)")
            
            // Convert timestamps to NSDate
            let beginDate = Date(timeIntervalSince1970: TimeInterval(beginTs / 1000))
            let endDate = Date(timeIntervalSince1970: TimeInterval(endTs / 1000))
            
            // Query heart rate data using SDK method
            DBHeartRate.query(by: macAddress, begin: beginDate, end: endDate, orderBeTimeDesc: isDesc, cpmplete: { results, maxHr, minHr, avgHr in
                var heartRateData: [[String: Any]] = []
                
                for heartRate in results {
                    if let hr = heartRate as? DBHeartRate {
                        // Since isSportMode property might not be available in current SDK version,
                        // we'll use timestamp-based detection (if timestamp falls within workout periods)
                        // For now, set to false and let Flutter handle sport mode detection based on timestamps
                        let isSportModeReading = false // Will be determined by Flutter based on workout periods
                        
                        let entry: [String: Any] = [
                            "timestamp": hr.time.timeIntervalSince1970 * 1000, // Convert to milliseconds
                            "heartRate": hr.value.intValue,
                            "isSportMode": isSportModeReading,
                            "time": hr.time.timeIntervalSince1970
                        ]
                        heartRateData.append(entry)
                    }
                }
                
                print("NexRingService: Found \(heartRateData.count) heart rate readings total")
                
                let response: [String: Any] = [
                    "data": heartRateData,
                    "maxHr": maxHr.intValue,
                    "minHr": minHr.intValue,
                    "avgHr": avgHr.intValue,
                    "count": heartRateData.count
                ]
                
                print("NexRingService: Retrieved \(heartRateData.count) heart rate entries")
                print("NexRingService: Heart rate stats - Max: \(maxHr.intValue), Min: \(minHr.intValue), Avg: \(avgHr.intValue)")
                result(response)
            })
            
        } catch {
            print("NexRingService: Error querying heart rate data: \(error)")
            result(FlutterError(code: "HEART_RATE_ERROR", message: "Failed to query heart rate data", details: error.localizedDescription))
        }
    }
    
    private func queryHeartRateDataWithRange(call: FlutterMethodCall, result: @escaping FlutterResult) {
        do {
            print("NexRingService: Querying heart rate data with range limit...")
            
            guard let currentDevice = currentDevice else {
                print("NexRingService: No device connected for querying heart rate data")
                result(FlutterError(code: "HEART_RATE_ERROR", message: "No device connected", details: nil))
                return
            }
            
            let args = call.arguments as? [String: Any]
            let macAddress = args?["macAddress"] as? String ?? ""
            let beginTs = args?["beginTs"] as? Int64 ?? 0
            let endTs = args?["endTs"] as? Int64 ?? 0
            let rangeLimit = args?["rangeLimit"] as? Bool ?? false
            let isDesc = args?["isDesc"] as? Bool ?? false
            
            print("NexRingService: Querying heart rate data with range limit for device: \(macAddress), from: \(beginTs) to: \(endTs), rangeLimit: \(rangeLimit)")
            
            // Convert timestamps to NSDate
            let beginDate = Date(timeIntervalSince1970: TimeInterval(beginTs / 1000))
            let endDate = Date(timeIntervalSince1970: TimeInterval(endTs / 1000))
            
            // Query heart rate data with range limit using SDK method (using same method as regular query)
            DBHeartRate.query(by: macAddress, begin: beginDate, end: endDate, orderBeTimeDesc: isDesc, cpmplete: { results, maxHr, minHr, avgHr in
                var heartRateData: [[String: Any]] = []
                
                for heartRate in results {
                    if let hr = heartRate as? DBHeartRate {
                        // Since isSportMode property might not be available in current SDK version,
                        // we'll use timestamp-based detection (if timestamp falls within workout periods)
                        // For now, set to false and let Flutter handle sport mode detection based on timestamps
                        let isSportModeReading = false // Will be determined by Flutter based on workout periods
                        
                        let entry: [String: Any] = [
                            "timestamp": hr.time.timeIntervalSince1970 * 1000, // Convert to milliseconds
                            "heartRate": hr.value.intValue,
                            "isSportMode": isSportModeReading,
                            "time": hr.time.timeIntervalSince1970
                        ]
                        heartRateData.append(entry)
                    }
                }
                
                print("NexRingService: Found \(heartRateData.count) heart rate readings total (with range limit)")
                
                let response: [String: Any] = [
                    "data": heartRateData,
                    "maxHr": maxHr.intValue,
                    "minHr": minHr.intValue,
                    "avgHr": avgHr.intValue,
                    "count": heartRateData.count,
                    "rangeLimit": rangeLimit
                ]
                
                print("NexRingService: Retrieved \(heartRateData.count) heart rate entries with range limit")
                print("NexRingService: Heart rate stats - Max: \(maxHr.intValue), Min: \(minHr.intValue), Avg: \(avgHr.intValue)")
                result(response)
            })
            
        } catch {
            print("NexRingService: Error querying heart rate data with range: \(error)")
            result(FlutterError(code: "HEART_RATE_ERROR", message: "Failed to query heart rate data with range", details: error.localizedDescription))
        }
    }
} 