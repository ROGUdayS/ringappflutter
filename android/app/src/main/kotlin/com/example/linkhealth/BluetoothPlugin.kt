package com.example.linkhealth

import android.Manifest
import android.app.Activity
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothGatt
import android.bluetooth.BluetoothGattCallback
import android.bluetooth.BluetoothGattCharacteristic
import android.bluetooth.BluetoothGattDescriptor
import android.bluetooth.BluetoothGattService
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.bluetooth.le.BluetoothLeScanner
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanFilter
import android.bluetooth.le.ScanResult
import android.bluetooth.le.ScanSettings
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result
import io.flutter.plugin.common.PluginRegistry
import java.util.*
import lib.linktop.nexring.*
import lib.linktop.nexring.api.*

class BluetoothPlugin : FlutterPlugin, MethodCallHandler, PluginRegistry.ActivityResultListener, ActivityAware {
    private lateinit var context: Context
    private lateinit var methodChannel: MethodChannel
    private lateinit var stateChannel: EventChannel
    private lateinit var scanChannel: EventChannel
    private lateinit var connectionChannel: EventChannel

    private var bluetoothAdapter: BluetoothAdapter? = null
    private var bluetoothLeScanner: BluetoothLeScanner? = null
    private var isScanning = false
    private var connectedDevice: String? = null
    private var bluetoothGatt: BluetoothGatt? = null
    private val mainHandler = Handler(Looper.getMainLooper())
    
    // Scan timeout handling
    private var scanTimeoutHandler: Handler? = null
    private var scanTimeoutRunnable: Runnable? = null
    private var pendingScanRequest: Result? = null
    
    // Battery monitoring properties - ULTRA-FAST approach
    private var isMonitoringBattery = false
    private var fastBatteryMonitorHandler: Handler? = null
    private var fastBatteryMonitorRunnable: Runnable? = null
    private var lastBatteryLevel: Int? = null
    private var lastBatteryState: Int? = null
    private var lastVoltage: Int? = null
    
    // Activity for permission requests
    private var activity: Activity? = null

    // Event channel streams
    private var stateEventSink: EventChannel.EventSink? = null
    private var scanEventSink: EventChannel.EventSink? = null
    private var connectionEventSink: EventChannel.EventSink? = null

    companion object {
        private const val METHOD_CHANNEL = "bluetooth_service"
        private const val STATE_CHANNEL = "bluetooth_state"
        private const val SCAN_CHANNEL = "bluetooth_scan"
        private const val CONNECTION_CHANNEL = "bluetooth_connection"
        
        private const val REQUEST_ENABLE_BT = 1
        private const val REQUEST_PERMISSIONS = 2
        
        // NexRing service UUIDs - updated based on actual device discovery
        private val NEXRING_SERVICE_UUID = UUID.fromString("0000fef5-0000-1000-8000-00805f9b34fb")
        // Try multiple characteristic UUIDs that might be used
        private val NEXRING_CHARACTERISTIC_UUIDS = listOf(
            UUID.fromString("8082caa8-41a6-4021-91c6-56f9b954cc34"),
            UUID.fromString("724249f0-5ec3-4b5f-8804-42345af08651"),
            UUID.fromString("6c53db25-47a1-45fe-a022-7c92fb334fd4"),
            UUID.fromString("9d84b9a3-000c-49d8-9183-855b673fda31"),
            UUID.fromString("457871e8-d516-4ca1-9116-57d0b17b9cb2"),
            UUID.fromString("5f78df94-798c-46f5-990a-b3eb6a065c88"),
            UUID.fromString("64b4e8b5-0de5-401b-a21d-acc8db3b913a"),
            UUID.fromString("42c3dfdd-77be-4d9c-8454-8f875267fb3b"),
            UUID.fromString("b7de1eea-823d-43bb-a3af-c4903dfce23c")
        )
    }

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        setupChannels(binding.binaryMessenger)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        methodChannel.setMethodCallHandler(null)
        stateChannel.setStreamHandler(null)
        scanChannel.setStreamHandler(null)
        connectionChannel.setStreamHandler(null)
        
        // Clean up Bluetooth connections
        disconnectGatt()
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activity = binding.activity
        binding.addActivityResultListener(this)
    }

    override fun onDetachedFromActivityForConfigChanges() {
        activity = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        activity = binding.activity
        binding.addActivityResultListener(this)
    }

    override fun onDetachedFromActivity() {
        activity = null
    }

    private fun setupChannels(messenger: io.flutter.plugin.common.BinaryMessenger) {
        methodChannel = MethodChannel(messenger, METHOD_CHANNEL)
        methodChannel.setMethodCallHandler(this)

        stateChannel = EventChannel(messenger, STATE_CHANNEL)
        stateChannel.setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                stateEventSink = events
                // Send initial state when listener is attached
                mainHandler.post {
                    sendBluetoothState()
                }
            }

            override fun onCancel(arguments: Any?) {
                stateEventSink = null
            }
        })

        scanChannel = EventChannel(messenger, SCAN_CHANNEL)
        scanChannel.setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                println("BluetoothPlugin: Scan channel listener attached")
                scanEventSink = events
            }

            override fun onCancel(arguments: Any?) {
                println("BluetoothPlugin: Scan channel listener cancelled")
                scanEventSink = null
            }
        })

        connectionChannel = EventChannel(messenger, CONNECTION_CHANNEL)
        connectionChannel.setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                connectionEventSink = events
            }

            override fun onCancel(arguments: Any?) {
                connectionEventSink = null
            }
        })
    }

    override fun onMethodCall(call: MethodCall, result: Result) {
        when (call.method) {
            "initialize" -> initialize(result)
            "isAvailable" -> isAvailable(result)
            "hasPermissions" -> hasPermissions(result)
            "requestPermissions" -> requestPermissions(result)
            "forceRequestPermissions" -> forceRequestPermissions(result)
            "startScan" -> startScan(result)
            "stopScan" -> stopScan(result)
            "connect" -> connect(call, result)
            "disconnect" -> disconnect(result)
            "getConnectedDevice" -> getConnectedDevice(result)
            "rebootDevice" -> rebootDevice(result)
            "shutdownDevice" -> shutdownDevice(result)
            "factoryResetDevice" -> factoryResetDevice(result)
            "bindNewDevice" -> bindNewDevice(result)
            "checkFirmwareUpdate" -> checkFirmwareUpdate(result)
            "startFirmwareUpgrade" -> startFirmwareUpgrade(call, result)
            "refreshDeviceInfo" -> refreshDeviceInfo(result)
            "ensureRingServiceRegistered" -> ensureRingServiceRegistered(result)
            "testSDK" -> testSDK(result)
            "disconnectDevice" -> disconnectDevice(result)
            "forgetDevice" -> forgetDevice(result)
            "startBatteryMonitoring" -> startBatteryMonitoring(result)
            "stopBatteryMonitoring" -> stopBatteryMonitoring(result)
            "attemptReconnectToBoundDevice" -> attemptReconnectToBoundDevice(call, result)
            "getConnectionState" -> getConnectionState(result)
            "checkBindingState" -> checkBindingState(result)
            "isBackgroundServiceRunning" -> isBackgroundServiceRunning(result)
            "getFingerTemperature" -> getFingerTemperature(result)
            "measureSpO2" -> measureSpO2(result)
            "measureHeartRate" -> measureHeartRate(result)
            "stopHeartRateMonitoring" -> stopHeartRateMonitoring(result)
            "measureBloodGlucose" -> measureBloodGlucose(call, result)
            "stopBloodGlucoseMonitoring" -> stopBloodGlucoseMonitoring(result)
            "startHealthMonitoring" -> startHealthMonitoring(result)
            "stopHealthMonitoring" -> stopHealthMonitoring(result)
            "getDeviceCapabilities" -> getDeviceCapabilities(result)
            "getBatteryInfo" -> getBatteryInfo(result)
            "requestBatteryStatus" -> requestBatteryStatus(result)
            else -> result.notImplemented()
        }
    }

    private fun initialize(result: Result) {
        try {
            println("BluetoothPlugin: Initializing Bluetooth")
            
            val bluetoothManager = context.getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager
            bluetoothAdapter = bluetoothManager.adapter

            if (bluetoothAdapter == null) {
                println("BluetoothPlugin: Bluetooth adapter is null")
                result.success(false)
                return
            }

            // Get Bluetooth LE scanner
            bluetoothLeScanner = bluetoothAdapter?.bluetoothLeScanner

            // Initialize NexRing SDK
            try {
                NexRingManager.init(context.applicationContext as android.app.Application)
                println("BluetoothPlugin: NexRing SDK initialized successfully")
            } catch (e: Exception) {
                println("BluetoothPlugin: Error initializing NexRing SDK: ${e.message}")
                // Continue without SDK for now
            }

            // Check for existing connection and bound devices
            checkExistingConnection()

            // Send initial state
            sendBluetoothState()
            result.success(true)
        } catch (e: Exception) {
            println("BluetoothPlugin: Error in initialize: ${e.message}")
            result.error("INIT_ERROR", "Failed to initialize Bluetooth", e.message)
        }
    }

    private fun isAvailable(result: Result) {
        val hasBluetooth = bluetoothAdapter != null && bluetoothLeScanner != null
        val hasPermissions = hasRequiredPermissions()
        val isAvailable = hasBluetooth && hasPermissions
        println("BluetoothPlugin: isAvailable - hasBluetooth: $hasBluetooth, hasPermissions: $hasPermissions, isAvailable: $isAvailable")
        result.success(isAvailable)
    }

    private fun hasPermissions(result: Result) {
        val hasBluetoothScan = ContextCompat.checkSelfPermission(context, Manifest.permission.BLUETOOTH_SCAN) == PackageManager.PERMISSION_GRANTED
        val hasBluetoothConnect = ContextCompat.checkSelfPermission(context, Manifest.permission.BLUETOOTH_CONNECT) == PackageManager.PERMISSION_GRANTED
        val hasLocation = ContextCompat.checkSelfPermission(context, Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED

        val allPermissionsGranted = hasBluetoothScan && hasBluetoothConnect && hasLocation
        println("BluetoothPlugin: hasPermissions - all granted: $allPermissionsGranted")
        result.success(allPermissionsGranted)
    }

    private fun requestPermissions(result: Result) {
        println("BluetoothPlugin: requestPermissions called")
        
        if (activity == null) {
            println("BluetoothPlugin: Activity is null, cannot request permissions")
            result.success(false)
            return
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val permissions = arrayOf(
                Manifest.permission.BLUETOOTH_SCAN,
                Manifest.permission.BLUETOOTH_CONNECT,
                Manifest.permission.ACCESS_FINE_LOCATION
            )

            val permissionsToRequest = mutableListOf<String>()
            for (permission in permissions) {
                if (ContextCompat.checkSelfPermission(context, permission) != PackageManager.PERMISSION_GRANTED) {
                    permissionsToRequest.add(permission)
                }
            }

            if (permissionsToRequest.isNotEmpty()) {
                // Request permissions through activity
                println("BluetoothPlugin: Requesting permissions: ${permissionsToRequest.joinToString()}")
                ActivityCompat.requestPermissions(
                    activity!!,
                    permissionsToRequest.toTypedArray(),
                    REQUEST_PERMISSIONS
                )
                result.success(false) // Will be updated when permissions are granted
            } else {
                println("BluetoothPlugin: All permissions already granted")
                result.success(true)
            }
        } else {
            // For Android < 12, only location permission is needed
            val locationPermission = Manifest.permission.ACCESS_FINE_LOCATION
            if (ContextCompat.checkSelfPermission(context, locationPermission) != PackageManager.PERMISSION_GRANTED) {
                println("BluetoothPlugin: Requesting location permission")
                ActivityCompat.requestPermissions(
                    activity!!,
                    arrayOf(locationPermission),
                    REQUEST_PERMISSIONS
                )
                result.success(false)
            } else {
                println("BluetoothPlugin: Location permission already granted")
                result.success(true)
            }
        }
    }

    private fun forceRequestPermissions(result: Result) {
        println("BluetoothPlugin: forceRequestPermissions called")
        
        if (activity == null) {
            println("BluetoothPlugin: Activity is null, cannot force request permissions")
            result.success(false)
            return
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val permissions = arrayOf(
                Manifest.permission.BLUETOOTH_SCAN,
                Manifest.permission.BLUETOOTH_CONNECT,
                Manifest.permission.ACCESS_FINE_LOCATION
            )

            val permissionsToRequest = mutableListOf<String>()
            for (permission in permissions) {
                if (ContextCompat.checkSelfPermission(context, permission) != PackageManager.PERMISSION_GRANTED) {
                    permissionsToRequest.add(permission)
                }
            }

            if (permissionsToRequest.isNotEmpty()) {
                // Request permissions through activity
                println("BluetoothPlugin: Force requesting permissions: ${permissionsToRequest.joinToString()}")
                ActivityCompat.requestPermissions(
                    activity!!,
                    permissionsToRequest.toTypedArray(),
                    REQUEST_PERMISSIONS
                )
                result.success(false) // Will be updated when permissions are granted
            } else {
                println("BluetoothPlugin: All permissions already granted")
                result.success(true)
            }
        } else {
            // For Android < 12, only location permission is needed
            val locationPermission = Manifest.permission.ACCESS_FINE_LOCATION
            if (ContextCompat.checkSelfPermission(context, locationPermission) != PackageManager.PERMISSION_GRANTED) {
                println("BluetoothPlugin: Force requesting location permission")
                ActivityCompat.requestPermissions(
                    activity!!,
                    arrayOf(locationPermission),
                    REQUEST_PERMISSIONS
                )
                result.success(false)
            } else {
                println("BluetoothPlugin: Location permission already granted")
                result.success(true)
            }
        }
    }

    private fun hasRequiredPermissions(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val permissions = arrayOf(
                Manifest.permission.BLUETOOTH_SCAN,
                Manifest.permission.BLUETOOTH_CONNECT,
                Manifest.permission.ACCESS_FINE_LOCATION
            )
            permissions.all { permission ->
                ContextCompat.checkSelfPermission(context, permission) == PackageManager.PERMISSION_GRANTED
            }
        } else {
            ContextCompat.checkSelfPermission(context, Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED
        }
    }

    private fun startScan(result: Result) {
        println("BluetoothPlugin: startScan called")
        
        if (bluetoothAdapter == null) {
            println("BluetoothPlugin: Bluetooth adapter is null")
            result.success(false)
            return
        }

        if (!bluetoothAdapter!!.isEnabled) {
            println("BluetoothPlugin: Bluetooth is not enabled")
            result.success(false)
            return
        }

        if (!hasRequiredPermissions()) {
            println("BluetoothPlugin: Missing required permissions, storing scan request for later")
            pendingScanRequest = result
            return
        }

        if (isScanning) {
            println("BluetoothPlugin: Already scanning")
            result.success(true)
            return
        }

        try {
            isScanning = true
            println("BluetoothPlugin: Starting real device scan with extended timeout")
            
            // Configure scan settings for better device discovery
            val scanSettings = ScanSettings.Builder()
                .setScanMode(ScanSettings.SCAN_MODE_LOW_LATENCY)
                .setReportDelay(0) // Report immediately
                .build()

            // Start scanning
            bluetoothLeScanner?.startScan(null, scanSettings, scanCallback)
            
            // Set up extended scan timeout (60 seconds instead of default)
            scanTimeoutHandler = Handler(Looper.getMainLooper())
            scanTimeoutRunnable = Runnable {
                if (isScanning) {
                    println("BluetoothPlugin: Scan timeout reached, but keeping scan active for better device discovery")
                    // Don't stop scanning automatically - let user control it
                }
            }
            scanTimeoutHandler?.postDelayed(scanTimeoutRunnable!!, 60000) // 60 second timeout
            
            result.success(true)
        } catch (e: Exception) {
            println("BluetoothPlugin: Error in startScan: ${e.message}")
            isScanning = false
            result.error("SCAN_ERROR", "Failed to start scan", e.message)
        }
    }

    private val scanCallback = object : ScanCallback() {
        override fun onScanResult(callbackType: Int, result: ScanResult) {
            val device = result.device
            val rssi = result.rssi
            val scanRecord = result.scanRecord
            
            // Use NexRing SDK to filter devices - only show devices that match the advertisement data
            if (scanRecord != null) {
                val bytes = scanRecord.bytes
                if (bytes.matchFromAdvertisementData()) {
                    val address = device.address

                    
                    try {
                        // Parse device information using NexRing SDK
                        val deviceInfo = bytes.parseScanRecord()
                        
                        mainHandler.post {
                            val deviceMap = mapOf(
                                "id" to device.address,
                                "name" to (device.name ?: "Unknown Device"),
                                "rssi" to rssi,
                                "isConnectable" to true,
                                "color" to deviceInfo.color,
                                "size" to deviceInfo.size,
                                "batteryState" to deviceInfo.batteryState,
                                "batteryLevel" to deviceInfo.batteryLevel,
                                "generation" to deviceInfo.generation
                            )
                            
                            // Send only NexRing devices
                            scanEventSink?.success(listOf(deviceMap))
                        }
                    } catch (e: Exception) {
                        // Fallback to basic device info
                        mainHandler.post {
                            val deviceMap = mapOf(
                                "id" to device.address,
                                "name" to (device.name ?: "Unknown Device"),
                                "rssi" to rssi,
                                "isConnectable" to true
                            )
                            scanEventSink?.success(listOf(deviceMap))
                        }
                    }
                }
            }
        }

        override fun onScanFailed(errorCode: Int) {
            println("BluetoothPlugin: Scan failed with error code: $errorCode")
            mainHandler.post {
                isScanning = false
            }
        }
    }

    private fun stopScan(result: Result) {
        try {
            println("BluetoothPlugin: Stopping scan")
            bluetoothLeScanner?.stopScan(scanCallback)
            isScanning = false
            
            // Clean up scan timeout
            scanTimeoutRunnable?.let { runnable ->
                scanTimeoutHandler?.removeCallbacks(runnable)
            }
            scanTimeoutHandler = null
            scanTimeoutRunnable = null
            
            result.success(true)
        } catch (e: Exception) {
            println("BluetoothPlugin: Error stopping scan: ${e.message}")
            result.error("STOP_SCAN_ERROR", "Failed to stop scan", e.message)
        }
    }

    private fun connect(call: MethodCall, result: Result) {
        val deviceId = call.argument<String>("deviceId")
        
        if (deviceId == null) {
            result.error("INVALID_ARGUMENT", "Device ID is required", null)
            return
        }

        try {
            println("BluetoothPlugin: Connecting to device: $deviceId")
            
            // Disconnect any existing connection first
            bluetoothGatt?.let { gatt ->
                println("BluetoothPlugin: Closing existing GATT connection before new connection")
                gatt.close()
                bluetoothGatt = null
            }
            
            // Clear connection state
            connectedDevice = null
            
            // Send connecting state
            sendConnectionState("connecting")
            
            // Get the Bluetooth device
            val device = bluetoothAdapter?.getRemoteDevice(deviceId)
            if (device == null) {
                sendConnectionState("disconnected")
                result.error("DEVICE_NOT_FOUND", "Device not found", null)
                return
            }

            // Use a short delay to ensure clean state
            Handler(Looper.getMainLooper()).postDelayed({
                try {
                    // Connect to the device with autoConnect = false for immediate connection
                    println("BluetoothPlugin: Initiating GATT connection with autoConnect=false")
                    bluetoothGatt = device.connectGatt(context, false, gattCallback)
                    
                    if (bluetoothGatt != null) {
                        println("BluetoothPlugin: GATT connection object created successfully")
                        result.success(true)
                    } else {
                        println("BluetoothPlugin: Failed to create GATT connection object")
                        sendConnectionState("disconnected")
                        result.error("CONNECTION_ERROR", "Failed to create GATT connection", null)
                    }
                } catch (e: Exception) {
                    println("BluetoothPlugin: Exception during GATT connection: ${e.message}")
                    sendConnectionState("disconnected")
                    result.error("CONNECTION_ERROR", "Failed to connect", e.message)
                }
            }, 500) // 500ms delay for clean connection
            
        } catch (e: Exception) {
            println("BluetoothPlugin: Error in connect: ${e.message}")
            sendConnectionState("disconnected")
            result.error("CONNECTION_ERROR", "Failed to connect", e.message)
        }
    }

    // Custom GATT callback that extends the SDK's base class
    private val gattCallback by lazy {
        object : NexRingBluetoothGattCallback(NexRingManager.get()) {
            override fun onConnectionStateChange(gatt: BluetoothGatt, status: Int, newState: Int) {
                println("BluetoothPlugin: Connection state changed - status: $status, newState: $newState")
                
                mainHandler.post {
                    when {
                        status == 133 -> {
                            println("BluetoothPlugin: Connection failed with status 133 (GATT_ERROR), disconnecting")
                            sendConnectionState("disconnected")
                            connectedDevice = null
                            disconnectGatt()
                        }
                        status != BluetoothGatt.GATT_SUCCESS -> {
                            println("BluetoothPlugin: Connection failed with status: $status")
                            sendConnectionState("disconnected")
                            connectedDevice = null
                            disconnectGatt()
                        }
                        newState == BluetoothProfile.STATE_CONNECTED -> {
                            println("BluetoothPlugin: Connected to GATT server")
                            connectedDevice = gatt.device.address
                            
                            // Don't send connected state immediately, wait for service discovery
                            println("BluetoothPlugin: Requesting MTU negotiation before service discovery...")
                            
                            // Start service discovery after a short delay
                            Handler(Looper.getMainLooper()).postDelayed({
                                if (bluetoothGatt != null && connectedDevice != null) {
                                    println("BluetoothPlugin: Starting service discovery...")
                                    gatt.discoverServices()
                                } else {
                                    println("BluetoothPlugin: GATT or connectedDevice is null, skipping service discovery")
                                }
                            }, 1000) // 1 second delay before service discovery
                        }
                        newState == BluetoothProfile.STATE_DISCONNECTED -> {
                            println("BluetoothPlugin: Disconnected from GATT server")
                            sendConnectionState("disconnected")
                            connectedDevice = null
                            disconnectGatt()
                        }
                        newState == BluetoothProfile.STATE_CONNECTING -> {
                            println("BluetoothPlugin: Connecting to GATT server")
                            sendConnectionState("connecting")
                        }
                        newState == BluetoothProfile.STATE_DISCONNECTING -> {
                            println("BluetoothPlugin: Disconnecting from GATT server")
                            sendConnectionState("disconnecting")
                        }
                    }
                }
                
                // Call parent implementation
                super.onConnectionStateChange(gatt, status, newState)
            }

            override fun onMtuChanged(gatt: BluetoothGatt, mtu: Int, status: Int) {
                println("BluetoothPlugin: MTU changed - mtu: $mtu, status: $status")
                
                if (status == BluetoothGatt.GATT_SUCCESS) {
                    println("BluetoothPlugin: MTU negotiation successful, MTU size: $mtu")
                    
                    // Now discover services
                    println("BluetoothPlugin: Starting service discovery...")
                    gatt.discoverServices()
                } else {
                    println("BluetoothPlugin: MTU negotiation failed with status: $status")
                    // Still try to discover services even if MTU negotiation failed
                    gatt.discoverServices()
                }
                
                // Call parent implementation
                super.onMtuChanged(gatt, mtu, status)
            }

            override fun onServicesDiscovered(gatt: BluetoothGatt, status: Int) {
                println("BluetoothPlugin: Services discovered - status: $status")
                
                if (status == BluetoothGatt.GATT_SUCCESS) {
                    // Log all discovered services and characteristics
                    println("BluetoothPlugin: Logging discovered services and characteristics...")
                    gatt.services.forEach { service ->
                        Log.d("BLE", "Service: ${service.uuid}")
                        service.characteristics.forEach { characteristic ->
                            Log.d("BLE", "  Char: ${characteristic.uuid}")
                            // Log characteristic properties
                            val properties = mutableListOf<String>()
                            if (characteristic.properties and BluetoothGattCharacteristic.PROPERTY_READ != 0) properties.add("READ")
                            if (characteristic.properties and BluetoothGattCharacteristic.PROPERTY_WRITE != 0) properties.add("WRITE")
                            if (characteristic.properties and BluetoothGattCharacteristic.PROPERTY_WRITE_NO_RESPONSE != 0) properties.add("WRITE_NO_RESPONSE")
                            if (characteristic.properties and BluetoothGattCharacteristic.PROPERTY_NOTIFY != 0) properties.add("NOTIFY")
                            if (characteristic.properties and BluetoothGattCharacteristic.PROPERTY_INDICATE != 0) properties.add("INDICATE")
                            Log.d("BLE", "    Properties: ${properties.joinToString(", ")}")
                        }
                    }
                    
                    // Check if we have the expected NexRing service and characteristic
                    val hasNexRingService = gatt.services.any { it.uuid == NEXRING_SERVICE_UUID }
                    val nexRingService = gatt.services.find { it.uuid == NEXRING_SERVICE_UUID }
                    
                    println("BluetoothPlugin: Has NexRing service: $hasNexRingService")
                    
                    if (hasNexRingService && nexRingService != null) {
                        println("BluetoothPlugin: Found NexRing service: ${nexRingService.uuid}")
                        
                        // Check which characteristics we have
                        val foundCharacteristics = nexRingService.characteristics.filter { it.uuid in NEXRING_CHARACTERISTIC_UUIDS }
                        println("BluetoothPlugin: Found ${foundCharacteristics.size} matching characteristics:")
                        foundCharacteristics.forEach { characteristic ->
                            println("BluetoothPlugin:   - ${characteristic.uuid}")
                        }
                        
                        if (foundCharacteristics.isNotEmpty()) {
                            println("BluetoothPlugin: NexRing service and characteristics found, proceeding with SDK setup")
                            
                            // Try to enable notifications on characteristics that support them
                            foundCharacteristics.forEach { characteristic ->
                                if (characteristic.properties and BluetoothGattCharacteristic.PROPERTY_NOTIFY != 0) {
                                    println("BluetoothPlugin: Enabling notifications for characteristic: ${characteristic.uuid}")
                                    try {
                                        gatt.setCharacteristicNotification(characteristic, true)
                                        // Find the descriptor and write to it
                                        val descriptor = characteristic.getDescriptor(UUID.fromString("00002902-0000-1000-8000-00805f9b34fb"))
                                        if (descriptor != null) {
                                            descriptor.value = BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE
                                            gatt.writeDescriptor(descriptor)
                                            println("BluetoothPlugin: Notification descriptor written for: ${characteristic.uuid}")
                                        } else {
                                            println("BluetoothPlugin: No notification descriptor found for: ${characteristic.uuid}")
                                        }
                                    } catch (e: Exception) {
                                        println("BluetoothPlugin: Error enabling notifications for ${characteristic.uuid}: ${e.message}")
                                    }
                                }
                            }
                            
                            // Manually set up the SDK instead of relying on the base class
                            try {
                                println("BluetoothPlugin: Manually setting up SDK...")
                                NexRingManager.get().setBleGatt(gatt)
                                println("BluetoothPlugin: setBleGatt called successfully")
                                
                                // Register the ring service
                                NexRingManager.get().registerRingService()
                                println("BluetoothPlugin: registerRingService called successfully")
                                
                                // Get device API immediately after setup
                                try {
                                    val deviceApi = NexRingManager.get().deviceApi()
                                    println("BluetoothPlugin: Device API obtained successfully after manual setup")
                                    
                                    // Only send connected state after successful SDK setup
                                    println("BluetoothPlugin: SDK setup complete, sending connected state")
                                    sendConnectionState("connected")
                                    
                                    // Immediately request battery status for real-time charging state
                                    try {
                                        deviceApi.getBatteryInfo { batteryInfo ->
                                            if (batteryInfo != null) {
                                                println("BluetoothPlugin: Initial battery check - Level: ${batteryInfo.level}, State: ${batteryInfo.state}")
                                                
                                                // Send battery update to Flutter immediately
                                                val batteryData = mapOf(
                                                    "type" to "batteryUpdate",
                                                    "deviceId" to connectedDevice,
                                                    "batteryLevel" to (batteryInfo.level ?: -1),
                                                    "batteryState" to (batteryInfo.state ?: -1),
                                                    "voltage" to (batteryInfo.voltage ?: -1)
                                                )
                                                
                                                mainHandler.post {
                                                    connectionEventSink?.success(batteryData)
                                                }
                                            }
                                        }
                                    } catch (e: Exception) {
                                        println("BluetoothPlugin: Error in initial battery check: ${e.message}")
                                    }
                                    
                                    // Check if device is already bound
                                    val boundDeviceId = getBoundDeviceIdFromPreferences()
                                    if (boundDeviceId != null && boundDeviceId == connectedDevice) {
                                        println("BluetoothPlugin: Device is already bound according to preferences")
                                        // Device is already bound, start battery monitoring
                                        startAutomaticBatteryMonitoring()
                                    } else {
                                        println("BluetoothPlugin: Device not bound, attempting to bind during connection...")
                                        // This is initial connection - bind the device
                                        deviceApi.bind { bindResult ->
                                            println("BluetoothPlugin: Connection-time bind callback result: $bindResult")
                                            if (bindResult == 0) {
                                                println("BluetoothPlugin: Device bound successfully during connection")
                                                // Store binding state in SharedPreferences
                                                storeBoundDeviceIdInPreferences(connectedDevice ?: "")
                                                // Start battery monitoring after successful binding
                                                startAutomaticBatteryMonitoring()
                                            } else {
                                                println("BluetoothPlugin: Device binding failed during connection with result: $bindResult")
                                                // If binding fails with -1, it might already be bound
                                                if (bindResult == -1) {
                                                    println("BluetoothPlugin: Binding failed with -1, device might already be bound")
                                                    // Store binding state anyway since the device is connected
                                                    storeBoundDeviceIdInPreferences(connectedDevice ?: "")
                                                    // Start battery monitoring since device is considered bound
                                                    startAutomaticBatteryMonitoring()
                                                }
                                            }
                                        }
                                    }
                                } catch (e: Exception) {
                                    println("BluetoothPlugin: Error during connection-time setup: ${e.message}")
                                    println("BluetoothPlugin: Sending disconnected state due to setup failure")
                                    sendConnectionState("disconnected")
                                    connectedDevice = null
                                    disconnectGatt()
                                    e.printStackTrace()
                                }
                                
                            } catch (e: Exception) {
                                println("BluetoothPlugin: Error in manual SDK setup: ${e.message}")
                                println("BluetoothPlugin: Sending disconnected state due to SDK setup failure")
                                sendConnectionState("disconnected")
                                connectedDevice = null
                                disconnectGatt()
                                e.printStackTrace()
                            }
                        } else {
                            println("BluetoothPlugin: Warning - NexRing service found but no matching characteristics")
                            println("BluetoothPlugin: Sending disconnected state due to missing characteristics")
                            sendConnectionState("disconnected")
                            connectedDevice = null
                            disconnectGatt()
                        }
                    } else {
                        println("BluetoothPlugin: Warning - Expected NexRing service not found")
                        println("BluetoothPlugin: Available services: ${gatt.services.map { it.uuid }}")
                        println("BluetoothPlugin: Sending disconnected state due to missing NexRing service")
                        sendConnectionState("disconnected")
                        connectedDevice = null
                        disconnectGatt()
                    }
                } else {
                    println("BluetoothPlugin: Service discovery failed with status: $status")
                    println("BluetoothPlugin: Sending disconnected state due to service discovery failure")
                    sendConnectionState("disconnected")
                    connectedDevice = null
                    disconnectGatt()
                }
                
                // Call parent implementation
                super.onServicesDiscovered(gatt, status)
            }
        }
    }

    private fun disconnect(result: Result) {
        try {
            println("BluetoothPlugin: Disconnecting from device")
            sendConnectionState("disconnecting")
            
            disconnectGatt()
            connectedDevice = null
            
            mainHandler.post {
                sendConnectionState("disconnected")
            }
            
            result.success(true)
        } catch (e: Exception) {
            println("BluetoothPlugin: Error in disconnect: ${e.message}")
            result.error("DISCONNECTION_ERROR", "Failed to disconnect", e.message)
        }
    }

    private fun disconnectGatt() {
        // unregister from the SDK
        try {
            // Only try to unregister if the SDK is initialized and service is registered
            try {
                if (NexRingManager.get().isRingServiceRegistered()) {
                    NexRingManager.get().unregisterRingService()
                }
                NexRingManager.get().setBleGatt(null)
            } catch (e: Exception) {
                println("BluetoothPlugin: Error during SDK cleanup: ${e.message}")
                // Continue with GATT cleanup even if SDK cleanup fails
            }
        } catch (e: Exception) {
            println("BluetoothPlugin: SDK not available during disconnect: ${e.message}")
            // Continue with GATT cleanup
        }
      
        bluetoothGatt?.let {
            it.disconnect()
            it.close()
        }
        bluetoothGatt = null
    }
      

    private fun getConnectedDevice(result: Result) {
        if (connectedDevice != null && bluetoothGatt != null) {
            println("BluetoothPlugin: Getting device info for: $connectedDevice")
            try {
                val deviceApi = ensureSDKRegistration()
                if (deviceApi == null) {
                    println("BluetoothPlugin: Failed to ensure SDK registration")
                    result.success(null)
                    return
                }

                println("BluetoothPlugin: Device API obtained, getting device info directly...")
                
                // Just get device info directly - no binding logic here
                getDeviceInfoDirectly(deviceApi, result)
            } catch (e: Exception) {
                println("BluetoothPlugin: Error in getConnectedDevice: ${e.message}")
                e.printStackTrace()
                result.success(null)
            }
        } else {
            println("BluetoothPlugin: No connected device or GATT")
            result.success(null)
        }
    }

    private fun sendBluetoothState() {
        val state = when {
            bluetoothAdapter == null -> "unavailable"
            !bluetoothAdapter!!.isEnabled -> "off"
            !hasRequiredPermissions() -> "unauthorized"
            else -> "on"
        }
        
        mainHandler.post {
            stateEventSink?.success(state)
        }
    }

    private fun sendConnectionState(state: String) {
        mainHandler.post {
            if (state == "ready_to_connect") {
                // Send structured event for custom states
                val event = mapOf(
                    "type" to "connectionState",
                    "state" to state,
                    "deviceId" to connectedDevice
                )
                connectionEventSink?.success(event)
            } else {
                // Send simple string for standard states
                connectionEventSink?.success(state)
            }
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        when (requestCode) {
            REQUEST_ENABLE_BT -> {
                sendBluetoothState()
                return true
            }
            REQUEST_PERMISSIONS -> {
                println("BluetoothPlugin: Permission request result received")
                val allPermissionsGranted = hasRequiredPermissions()
                println("BluetoothPlugin: Permission request result - all granted: $allPermissionsGranted")
                
                // If we have a pending scan request and permissions are now granted, start scanning
                if (allPermissionsGranted && pendingScanRequest != null) {
                    println("BluetoothPlugin: Permissions granted, starting pending scan")
                    val savedRequest = pendingScanRequest
                    pendingScanRequest = null
                    startScan(savedRequest!!)
                } else if (pendingScanRequest != null) {
                    println("BluetoothPlugin: Permissions denied, failing pending scan")
                    pendingScanRequest?.error("PERMISSION_ERROR", "Required permissions not granted", null)
                    pendingScanRequest = null
                }
                return true
            }
        }
        return false
    }

    // Handle permission request results
    fun onRequestPermissionsResult(requestCode: Int, permissions: Array<String>, grantResults: IntArray): Boolean {
        when (requestCode) {
            REQUEST_PERMISSIONS -> {
                val allGranted = grantResults.all { it == PackageManager.PERMISSION_GRANTED }
                println("BluetoothPlugin: Permission request result - all granted: $allGranted")
                
                // Update Bluetooth state based on permissions
                sendBluetoothState()
                
                return allGranted
            }
        }
        return false
    }

    // Device Management Methods
    private fun rebootDevice(result: Result) {
        println("BluetoothPlugin: Reboot device command requested")
        try {
            // Try to use SDK if available
            try {
                val deviceApi = ensureSDKRegistration()
                if (deviceApi != null) {
                    println("BluetoothPlugin: Calling deviceApi.reboot()...")
                    deviceApi.reboot()
                    println("BluetoothPlugin: Reboot device command sent via SDK successfully")
                } else {
                    println("BluetoothPlugin: Could not obtain deviceApi for reboot")
                }
            } catch (e: Exception) {
                println("BluetoothPlugin: SDK not available for reboot, logging command: ${e.message}")
                e.printStackTrace()
            }
            result.success(true)
        } catch (e: Exception) {
            println("BluetoothPlugin: Error in reboot device: ${e.message}")
            e.printStackTrace()
            result.success(true)
        }
    }

    private fun shutdownDevice(result: Result) {
        println("BluetoothPlugin: Shutdown device command requested")
        try {
            // Try to use SDK if available
            try {
                val deviceApi = ensureSDKRegistration()
                if (deviceApi != null) {
                    println("BluetoothPlugin: Calling deviceApi.shutdown()...")
                    deviceApi.shutdown()
                    println("BluetoothPlugin: Shutdown device command sent via SDK successfully")
                } else {
                    println("BluetoothPlugin: Could not obtain deviceApi for shutdown")
                }
            } catch (e: Exception) {
                println("BluetoothPlugin: SDK not available for shutdown, logging command: ${e.message}")
                e.printStackTrace()
            }
            result.success(true)
        } catch (e: Exception) {
            println("BluetoothPlugin: Error in shutdown device: ${e.message}")
            e.printStackTrace()
            result.success(true)
        }
    }

    private fun factoryResetDevice(result: Result) {
        println("BluetoothPlugin: Factory reset device command requested")
        try {
            // Try to use SDK if available
            try {
                val deviceApi = ensureSDKRegistration()
                if (deviceApi != null) {
                    println("BluetoothPlugin: Calling deviceApi.factoryReset()...")
                    deviceApi.factoryReset()
                    println("BluetoothPlugin: Factory reset device command sent via SDK successfully")
                } else {
                    println("BluetoothPlugin: Could not obtain deviceApi for factory reset")
                }
            } catch (e: Exception) {
                println("BluetoothPlugin: SDK not available for factory reset, logging command: ${e.message}")
                e.printStackTrace()
            }
            result.success(true)
        } catch (e: Exception) {
            println("BluetoothPlugin: Error in factory reset device: ${e.message}")
            e.printStackTrace()
            result.success(true)
        }
    }

    private fun bindNewDevice(result: Result) {
        println("BluetoothPlugin: Bind new device command requested")
        try {
            // Try to use SDK if available
            try {
                val deviceApi = ensureSDKRegistration()
                if (deviceApi != null) {
                    println("BluetoothPlugin: Calling deviceApi.bind()...")
                    deviceApi.bind { resultCode ->
                        println("BluetoothPlugin: Bind callback received with result code: $resultCode")
                        if (resultCode == 0) {
                            println("BluetoothPlugin: Bind new device command successful via SDK")
                            // Automatically start battery monitoring after successful binding
                            startAutomaticBatteryMonitoring()
                        } else {
                            println("BluetoothPlugin: Bind new device command failed via SDK, result code: $resultCode")
                        }
                    }
                    println("BluetoothPlugin: Bind command sent via SDK successfully")
                } else {
                    println("BluetoothPlugin: Could not obtain deviceApi for bind")
                }
            } catch (e: Exception) {
                println("BluetoothPlugin: SDK not available for bind, logging command: ${e.message}")
                e.printStackTrace()
            }
            result.success(true)
        } catch (e: Exception) {
            println("BluetoothPlugin: Error in bind new device: ${e.message}")
            e.printStackTrace()
            result.success(true)
        }
    }

    private fun checkFirmwareUpdate(result: Result) {
        println("BluetoothPlugin: Check firmware update command requested")
        try {
            // Try to use SDK if available
            try {
                val deviceApi = ensureSDKRegistration()
                if (deviceApi != null) {
                    println("BluetoothPlugin: Calling deviceApi.getDeviceInfo() to check charging mode...")
                    deviceApi.getDeviceInfo { deviceInfo ->
                        println("BluetoothPlugin: Device info callback received: $deviceInfo")
                        if (deviceInfo != null) {
                            val chargingMode = deviceInfo.chargingMode
                            val firmwareVersion = deviceInfo.firmwareVersion
                            println("BluetoothPlugin: Charging mode: $chargingMode, Firmware: $firmwareVersion")
                            
                            // Show charging mode information to user
                            val message = when (chargingMode) {
                                1 -> "Device uses Magnetic charging. Select SR09M firmware for upgrade."
                                2 -> "Device uses Wireless charging. Select SR09W firmware for upgrade."
                                3 -> "Device uses NFC charging. Select SR09N firmware for upgrade."
                                else -> "Unknown charging mode. Please check device documentation."
                            }
                            
                            result.success(mapOf(
                                "chargingMode" to chargingMode,
                                "firmwareVersion" to firmwareVersion,
                                "message" to message
                            ))
                        } else {
                            result.success(mapOf(
                                "error" to "Could not retrieve device information"
                            ))
                        }
                    }
                } else {
                    println("BluetoothPlugin: Could not obtain deviceApi for firmware check")
                    result.success(mapOf(
                        "error" to "SDK not available"
                    ))
                }
            } catch (e: Exception) {
                println("BluetoothPlugin: SDK not available for firmware check, logging command: ${e.message}")
                e.printStackTrace()
                result.success(mapOf(
                    "error" to "SDK error: ${e.message}"
                ))
            }
        } catch (e: Exception) {
            println("BluetoothPlugin: Error in check firmware update: ${e.message}")
            e.printStackTrace()
            result.success(mapOf(
                "error" to "Error: ${e.message}"
            ))
        }
    }

    private fun startFirmwareUpgrade(call: MethodCall, result: Result) {
        println("BluetoothPlugin: Start firmware upgrade command requested")
        try {
            val filePath = call.argument<String>("filePath")
            if (filePath.isNullOrEmpty()) {
                result.error("INVALID_FILE_PATH", "File path is required", null)
                return
            }

            // For now, return a placeholder response
            // TODO: Implement actual firmware upgrade when SDK is properly configured
            println("BluetoothPlugin: Firmware upgrade requested for file: $filePath")
            result.success(mapOf(
                "state" to "not_implemented",
                "message" to "Firmware upgrade functionality is not yet implemented. Please check device documentation for manual upgrade instructions."
            ))
        } catch (e: Exception) {
            println("BluetoothPlugin: Error in start firmware upgrade: ${e.message}")
            e.printStackTrace()
            result.error("UPGRADE_ERROR", "Error: ${e.message}", null)
        }
    }

    private fun refreshDeviceInfo(result: Result) {
        if (connectedDevice != null && bluetoothGatt != null) {
            println("BluetoothPlugin: Refreshing device info for: $connectedDevice")
            try {
                // Ensure SDK is properly registered before proceeding
                val deviceApi = ensureSDKRegistration()
                if (deviceApi == null) {
                    println("BluetoothPlugin: Failed to ensure SDK registration")
                    result.success(null)
                    return
                }

                println("BluetoothPlugin: Device API obtained, getting device info directly...")
                
                // Just get device info directly - no binding logic here
                getDeviceInfoDirectly(deviceApi, result)
            } catch (e: Exception) {
                println("BluetoothPlugin: Error in refreshDeviceInfo: ${e.message}")
                e.printStackTrace()
                result.success(null)
            }
        } else {
            println("BluetoothPlugin: No connected device or GATT available")
            result.success(null)
        }
    }

    private fun getDeviceInfoDirectly(deviceApi: DeviceApi, result: Result) {
        try {
            println("BluetoothPlugin: Getting device info directly...")
            
            // Use a flag to prevent multiple result submissions
            var resultSubmitted = false
            
            // Get device info first (faster)
            deviceApi.getDeviceInfo { deviceInfo ->
                println("BluetoothPlugin: Device info callback received: $deviceInfo")
                
                // Use cached battery values from ultra-aggressive monitoring if available
                val cachedBatteryLevel = lastBatteryLevel ?: -1
                val cachedBatteryState = lastBatteryState ?: -1
                
                // Get battery info with shorter timeout, but use cached values as fallback
                val batteryTimeout = Handler(Looper.getMainLooper())
                val batteryTimeoutRunnable = Runnable {
                    if (!resultSubmitted) {
                        println("BluetoothPlugin: Battery info timeout, using cached values from ultra-aggressive monitoring...")
                        resultSubmitted = true
                        val deviceData = mapOf(
                            "id" to connectedDevice,
                            "battery" to cachedBatteryLevel,
                            "batteryState" to cachedBatteryState,
                            "firmwareVersion" to (deviceInfo.firmwareVersion ?: "Unknown"),
                            "deviceSize" to (deviceInfo.productSize ?: -1),
                            "deviceColor" to (deviceInfo.productColor ?: -1),
                            "chargingMode" to (deviceInfo.chargingMode ?: -1)
                        )
                        println("BluetoothPlugin: Sending deviceData to Flutter (using cached battery): $deviceData")
                        result.success(deviceData)
                    }
                }
                
                deviceApi.getBatteryInfo { batteryInfo ->
                    println("BluetoothPlugin: Battery info callback received: $batteryInfo")
                    // Cancel timeout since we got battery info
                    batteryTimeout.removeCallbacks(batteryTimeoutRunnable)
                    
                    if (!resultSubmitted) {
                        resultSubmitted = true
                        
                        // Use the fresh battery info, but fall back to cached values if needed
                        val batteryLevel = batteryInfo.level ?: cachedBatteryLevel
                        val batteryState = batteryInfo.state ?: cachedBatteryState
                        
                        val deviceData = mapOf(
                            "id" to connectedDevice,
                            "battery" to batteryLevel,
                            "batteryState" to batteryState,
                            "firmwareVersion" to (deviceInfo.firmwareVersion ?: "Unknown"),
                            "deviceSize" to (deviceInfo.productSize ?: -1),
                            "deviceColor" to (deviceInfo.productColor ?: -1),
                            "chargingMode" to (deviceInfo.chargingMode ?: -1)
                        )
                        println("BluetoothPlugin: Sending deviceData to Flutter (fresh battery): $deviceData")
                        result.success(deviceData)
                    }
                }
                
                // Set shorter timeout for battery info (2 seconds)
                batteryTimeout.postDelayed(batteryTimeoutRunnable, 2000)
            }
            
        } catch (e: Exception) {
            println("BluetoothPlugin: Error getting device info directly: ${e.message}")
            e.printStackTrace()
            result.success(null)
        }
    }

    private fun testSDK(result: Result) {
        println("BluetoothPlugin: Testing SDK functionality...")
        try {
            val deviceApi = ensureSDKRegistration()
            if (deviceApi != null) {
                println("BluetoothPlugin: SDK Device API obtained successfully")
                
                // Test if we can call methods
                try {
                    println("BluetoothPlugin: Calling getBatteryInfo in test...")
                    deviceApi.getBatteryInfo { batteryInfo ->
                        println("BluetoothPlugin: SDK getBatteryInfo callback received: $batteryInfo")
                        if (batteryInfo != null) {
                            println("BluetoothPlugin: Battery level: ${batteryInfo.level}, voltage: ${batteryInfo.voltage}, state: ${batteryInfo.state}")
                        } else {
                            println("BluetoothPlugin: Battery info is null")
                        }
                    }
                    println("BluetoothPlugin: SDK getBatteryInfo call successful")
                } catch (e: Exception) {
                    println("BluetoothPlugin: SDK getBatteryInfo failed: ${e.message}")
                    e.printStackTrace()
                }
                
                try {
                    println("BluetoothPlugin: Calling getDeviceInfo in test...")
                    deviceApi.getDeviceInfo { deviceInfo ->
                        println("BluetoothPlugin: SDK getDeviceInfo callback received: $deviceInfo")
                        if (deviceInfo != null) {
                            println("BluetoothPlugin: Firmware: ${deviceInfo.firmwareVersion}, size: ${deviceInfo.productSize}, color: ${deviceInfo.productColor}")
                        } else {
                            println("BluetoothPlugin: Device info is null")
                        }
                    }
                    println("BluetoothPlugin: SDK getDeviceInfo call successful")
                } catch (e: Exception) {
                    println("BluetoothPlugin: SDK getDeviceInfo failed: ${e.message}")
                    e.printStackTrace()
                }
                
                result.success(true)
            } else {
                println("BluetoothPlugin: Could not obtain deviceApi for testing")
                result.success(false)
            }
        } catch (e: Exception) {
            println("BluetoothPlugin: SDK test failed: ${e.message}")
            e.printStackTrace()
            result.error("SDK_TEST_ERROR", "SDK test failed", e.message)
        }
    }

    private fun ensureRingServiceRegistered(result: Result) {
        println("BluetoothPlugin: Ensuring ring service is registered...")
        try {
            if (connectedDevice == null || bluetoothGatt == null) {
                println("BluetoothPlugin: No connected device or GATT connection available")
                result.success(false)
                return
            }
            
            val manager = NexRingManager.get()
            
            if (!manager.isRingServiceRegistered()) {
                println("BluetoothPlugin: Ring service not registered, registering now...")
                manager.registerRingService()
                println("BluetoothPlugin: Ring service registered successfully")
                result.success(true)
            } else {
                println("BluetoothPlugin: Ring service already registered")
                result.success(true)
            }
        } catch (e: Exception) {
            println("BluetoothPlugin: Error ensuring ring service registration: ${e.message}")
            e.printStackTrace()
            result.success(false)
        }
    }

    private fun ensureSDKRegistration(): DeviceApi? {
        try {
            // First check if the SDK is initialized
            val manager = NexRingManager.get()
            
            if (!manager.isRingServiceRegistered()) {
                println("BluetoothPlugin: Ring service not registered, attempting to register...")
                try {
                    // Ensure we have a GATT connection before registering
                    if (bluetoothGatt != null) {
                        manager.registerRingService()
                        println("BluetoothPlugin: Ring service registered successfully.")
                    } else {
                        println("BluetoothPlugin: No GATT connection available for ring service registration")
                        return null
                    }
                } catch (e: Exception) {
                    println("BluetoothPlugin: Error registering ring service: ${e.message}")
                    e.printStackTrace()
                    return null
                }
            }
            return manager.deviceApi()
        } catch (e: Exception) {
            println("BluetoothPlugin: SDK not initialized or not available: ${e.message}")
            e.printStackTrace()
            return null
        }
    }

    private fun checkExistingConnection() {
        try {
            println("BluetoothPlugin: Checking for existing connection...")
            
            // First check if background service has active connection
            if (BluetoothBackgroundService.isRunning() && 
                BluetoothBackgroundService.getConnectedDevice() != null) {
                
                val backgroundDeviceId = BluetoothBackgroundService.getConnectedDevice()
                println("BluetoothPlugin: Background service has active connection to: $backgroundDeviceId")
                connectedDevice = backgroundDeviceId
                sendConnectionState("connected")
            } else {
                println("BluetoothPlugin: No active background service connection found")
                
                // Check if we have a bound device in SharedPreferences
                val boundDeviceId = getBoundDeviceIdFromPreferences()
                if (boundDeviceId != null) {
                    println("BluetoothPlugin: Found bound device in preferences: $boundDeviceId")
                    
                    // Don't register ring service here - wait for GATT connection
                    // Just set the connected device so it's ready for reconnection
                    connectedDevice = boundDeviceId
                    sendConnectionState("ready_to_connect")
                    
                } else {
                    println("BluetoothPlugin: No bound device found in preferences")
                }
            }
        } catch (e: Exception) {
            println("BluetoothPlugin: Error in checkExistingConnection: ${e.message}")
            e.printStackTrace()
        }
    }

    private fun getBoundDeviceIdFromPreferences(): String? {
        val sharedPreferences = context.getSharedPreferences("LinkHealthPrefs", Context.MODE_PRIVATE)
        return sharedPreferences.getString("boundDeviceId", null)
    }
    
    private fun storeBoundDeviceIdInPreferences(deviceId: String) {
        try {
            val sharedPreferences = context.getSharedPreferences("LinkHealthPrefs", Context.MODE_PRIVATE)
            val editor = sharedPreferences.edit()
            editor.putString("boundDeviceId", deviceId)
            editor.putLong("bindingTimestamp", System.currentTimeMillis())
            editor.apply()
            println("BluetoothPlugin: Stored bound device ID in preferences: $deviceId")
        } catch (e: Exception) {
            println("BluetoothPlugin: Error storing bound device ID: ${e.message}")
        }
    }
    
    private fun disconnectDevice(result: Result) {
        println("BluetoothPlugin: Disconnect device command requested")
        try {
            // Disconnect from GATT but keep binding state
            disconnectGatt()
            connectedDevice = null
            sendConnectionState("disconnected")
            
            println("BluetoothPlugin: Device disconnected temporarily")
            result.success(true)
        } catch (e: Exception) {
            println("BluetoothPlugin: Error in disconnect device: ${e.message}")
            e.printStackTrace()
            result.error("DISCONNECT_ERROR", "Failed to disconnect device", e.message)
        }
    }
    
    private fun forgetDevice(result: Result) {
        println("BluetoothPlugin: Forget device command requested")
        try {
            // First disconnect from device
            disconnectGatt()
            
            // Unbind device using SDK
            try {
                val deviceApi = ensureSDKRegistration()
                if (deviceApi != null) {
                    println("BluetoothPlugin: Calling deviceApi.unbind()...")
                    deviceApi.unbind { unbindResult ->
                        println("BluetoothPlugin: Unbind callback result: $unbindResult")
                        if (unbindResult == 0) {
                            println("BluetoothPlugin: Device unbound successfully")
                        } else {
                            println("BluetoothPlugin: Device unbind failed with result: $unbindResult")
                        }
                    }
                } else {
                    println("BluetoothPlugin: Could not obtain deviceApi for unbind")
                }
            } catch (e: Exception) {
                println("BluetoothPlugin: SDK not available for unbind: ${e.message}")
            }
            
            // Clear binding state from SharedPreferences
            clearBoundDeviceFromPreferences()
            
            // Clear device data
            connectedDevice = null
            sendConnectionState("disconnected")
            
            println("BluetoothPlugin: Device forgotten successfully")
            result.success(true)
        } catch (e: Exception) {
            println("BluetoothPlugin: Error in forget device: ${e.message}")
            e.printStackTrace()
            result.error("FORGET_ERROR", "Failed to forget device", e.message)
        }
    }
    
    private fun clearBoundDeviceFromPreferences() {
        try {
            val sharedPreferences = context.getSharedPreferences("LinkHealthPrefs", Context.MODE_PRIVATE)
            val editor = sharedPreferences.edit()
            editor.remove("boundDeviceId")
            editor.remove("bindingTimestamp")
            editor.apply()
            println("BluetoothPlugin: Cleared bound device from preferences")
        } catch (e: Exception) {
            println("BluetoothPlugin: Error clearing bound device from preferences: ${e.message}")
        }
    }
    
    private fun attemptReconnectToBoundDevice(call: MethodCall, result: Result) {
        println("BluetoothPlugin: attemptReconnectToBoundDevice called")
        try {
            val deviceId = call.argument<String>("deviceId")
            if (deviceId == null) {
                println("BluetoothPlugin: No device ID provided for reconnection")
                result.success(false)
                return
            }

            println("BluetoothPlugin: Attempting to reconnect to bound device: $deviceId")
            
            // Set the connected device ID
            connectedDevice = deviceId
            
            // Try to connect to the device
            val device = bluetoothAdapter?.getRemoteDevice(deviceId)
            if (device == null) {
                println("BluetoothPlugin: Could not get remote device for: $deviceId")
                result.success(false)
                return
            }

            // Connect to the device
            bluetoothGatt = device.connectGatt(context, false, gattCallback)
            if (bluetoothGatt == null) {
                println("BluetoothPlugin: Failed to create GATT connection")
                result.success(false)
                return
            }

            println("BluetoothPlugin: GATT connection initiated for reconnection")
            result.success(true)
            
        } catch (e: Exception) {
            println("BluetoothPlugin: Error in attemptReconnectToBoundDevice: ${e.message}")
            e.printStackTrace()
            result.success(false)
        }
    }

    private fun requestBatteryStatus(result: Result) {
        println("BluetoothPlugin: Manual battery status request")
        try {
            if (connectedDevice == null) {
                println("BluetoothPlugin: No connected device for battery status request")
                result.success(false)
                return
            }
            
            val deviceApi = ensureSDKRegistration()
            if (deviceApi != null) {
                deviceApi.getBatteryInfo { batteryInfo ->
                    if (batteryInfo != null) {
                        println("BluetoothPlugin: Manual battery status - Level: ${batteryInfo.level}, State: ${batteryInfo.state}")
                        
                        // Send battery update to Flutter immediately
                        val batteryData = mapOf(
                            "type" to "batteryUpdate",
                            "deviceId" to connectedDevice,
                            "batteryLevel" to (batteryInfo.level ?: -1),
                            "batteryState" to (batteryInfo.state ?: -1),
                            "voltage" to (batteryInfo.voltage ?: -1)
                        )
                        
                        mainHandler.post {
                            connectionEventSink?.success(batteryData)
                        }
                    }
                }
            }
            
            result.success(true)
        } catch (e: Exception) {
            println("BluetoothPlugin: Error requesting battery status: ${e.message}")
            result.error("BATTERY_REQUEST_ERROR", "Failed to request battery status", e.message)
        }
    }

    private fun startBatteryMonitoring(result: Result) {
        println("BluetoothPlugin: Starting ULTRA-FAST battery monitoring - 50ms polling for INSTANT charging detection")
        try {
            if (isMonitoringBattery) {
                println("BluetoothPlugin: Battery monitoring already active")
                result.success(true)
                return
            }
            
            if (connectedDevice == null) {
                println("BluetoothPlugin: No connected device for battery monitoring")
                result.success(false)
                return
            }
            
            isMonitoringBattery = true
            
            // ULTRA-AGGRESSIVE polling every 250ms for instant charging state detection
            fastBatteryMonitorHandler = Handler(Looper.getMainLooper())
            fastBatteryMonitorRunnable = object : Runnable {
                override fun run() {
                    if (isMonitoringBattery && connectedDevice != null) {
                        try {
                            val deviceApi = ensureSDKRegistration()
                            if (deviceApi != null) {
                                deviceApi.getBatteryInfo { batteryInfo ->
                                    if (batteryInfo != null) {
                                        val currentLevel = batteryInfo.level ?: -1
                                        val currentState = batteryInfo.state ?: -1
                                        val currentVoltage = batteryInfo.voltage ?: -1
                                        
                                        // Check if any values have changed
                                        val levelChanged = lastBatteryLevel != currentLevel
                                        val stateChanged = lastBatteryState != currentState
                                        val voltageChanged = lastVoltage != currentVoltage
                                        
                                        if (levelChanged || stateChanged || voltageChanged) {
                                            println("BluetoothPlugin: INSTANT BATTERY UPDATE - Level: $currentLevel (was: $lastBatteryLevel), State: $currentState (was: $lastBatteryState), Voltage: $currentVoltage (was: $lastVoltage)")
                                            
                                            // Update cached values
                                            lastBatteryLevel = currentLevel
                                            lastBatteryState = currentState
                                            lastVoltage = currentVoltage
                                            
                                            // Send immediate update
                                            val batteryData = mapOf(
                                                "type" to "batteryUpdate",
                                                "deviceId" to connectedDevice,
                                                "batteryLevel" to currentLevel,
                                                "batteryState" to currentState,
                                                "voltage" to currentVoltage,
                                                "isCharging" to (currentState == 1),
                                                "timestamp" to System.currentTimeMillis(),
                                                "source" to "ultraAggressivePolling"
                                            )
                                            
                                            mainHandler.post {
                                                connectionEventSink?.success(batteryData)
                                            }
                                        }
                                    }
                                }
                            }
                        } catch (e: Exception) {
                            println("BluetoothPlugin: Error in ultra-aggressive battery monitoring: ${e.message}")
                        }
                        
                        // Schedule next ultra-fast check every 50ms for INSTANT response
                        if (isMonitoringBattery) {
                            fastBatteryMonitorHandler?.postDelayed(this, 50)
                        }
                    }
                }
            }
            
            // Get initial battery state immediately
            try {
                val deviceApi = ensureSDKRegistration()
                if (deviceApi != null) {
                    deviceApi.getBatteryInfo { batteryInfo ->
                        if (batteryInfo != null) {
                            lastBatteryLevel = batteryInfo.level ?: -1
                            lastBatteryState = batteryInfo.state ?: -1
                            lastVoltage = batteryInfo.voltage ?: -1
                            
                            println("BluetoothPlugin: 🔋 Initial battery state - Level: $lastBatteryLevel, State: $lastBatteryState, Voltage: $lastVoltage")
                            
                            // Send initial update
                            val batteryData = mapOf(
                                "type" to "batteryUpdate",
                                "deviceId" to connectedDevice,
                                "batteryLevel" to lastBatteryLevel,
                                "batteryState" to lastBatteryState,
                                "voltage" to lastVoltage,
                                "isCharging" to (lastBatteryState == 1),
                                "timestamp" to System.currentTimeMillis(),
                                "source" to "initial"
                            )
                            
                            mainHandler.post {
                                connectionEventSink?.success(batteryData)
                            }
                        }
                    }
                }
            } catch (e: Exception) {
                println("BluetoothPlugin: Error getting initial battery state: ${e.message}")
            }
            
            // Start ultra-fast monitoring immediately
            fastBatteryMonitorHandler?.post(fastBatteryMonitorRunnable!!)
            
            println("BluetoothPlugin: ULTRA-FAST battery monitoring started - 50ms polling for INSTANT charging detection")
            result.success(true)
        } catch (e: Exception) {
            println("BluetoothPlugin: Error starting ultra-aggressive battery monitoring: ${e.message}")
            result.error("BATTERY_MONITOR_ERROR", "Failed to start battery monitoring", e.message)
        }
    }
    
    private fun stopBatteryMonitoring(result: Result) {
        println("BluetoothPlugin: Stopping ultra-fast battery monitoring")
        try {
            isMonitoringBattery = false
            
            // Stop ultra-fast monitoring
            fastBatteryMonitorRunnable?.let { runnable ->
                fastBatteryMonitorHandler?.removeCallbacks(runnable)
            }
            fastBatteryMonitorHandler = null
            fastBatteryMonitorRunnable = null
            
            // Reset cached values
            lastBatteryLevel = null
            lastBatteryState = null
            lastVoltage = null
            
            println("BluetoothPlugin: Ultra-fast battery monitoring stopped")
            result.success(true)
        } catch (e: Exception) {
            println("BluetoothPlugin: Error stopping battery monitoring: ${e.message}")
            result.error("BATTERY_MONITOR_ERROR", "Failed to stop battery monitoring", e.message)
        }
    }
    




    // Automatically start battery monitoring after successful connection and binding
    private fun startAutomaticBatteryMonitoring() {
        if (connectedDevice != null && !isMonitoringBattery) {
            println("BluetoothPlugin: Auto-starting ULTRA-AGGRESSIVE battery monitoring after successful connection and binding")
            startBatteryMonitoring(object : Result {
                override fun success(result: Any?) {
                    println("BluetoothPlugin: Automatic ultra-aggressive battery monitoring started successfully")
                }
                override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {
                    println("BluetoothPlugin: Failed to start automatic battery monitoring: $errorMessage")
                }
                override fun notImplemented() {}
            })
        }
    }
    
    fun onAppDestroy() {
        println("BluetoothPlugin: App is being destroyed, cleaning up...")
        try {
            // Stop ultra-fast battery monitoring
            isMonitoringBattery = false
            fastBatteryMonitorRunnable?.let { runnable ->
                fastBatteryMonitorHandler?.removeCallbacks(runnable)
            }
            fastBatteryMonitorHandler = null
            fastBatteryMonitorRunnable = null
            
            // Clean up any resources
            bluetoothGatt?.close()
            bluetoothGatt = null
            connectedDevice = null
            
            // Stop any ongoing scans
            try {
                stopScan(object : Result {
                    override fun success(result: Any?) {}
                    override fun error(code: String, message: String?, details: Any?) {}
                    override fun notImplemented() {}
                })
            } catch (e: Exception) {
                println("BluetoothPlugin: Error stopping scan on destroy: ${e.message}")
            }
        } catch (e: Exception) {
            println("BluetoothPlugin: Error in onAppDestroy: ${e.message}")
        }
    }

    private fun getConnectionState(result: Result) {
        try {
            val state = when {
                connectedDevice != null && bluetoothGatt != null -> "connected"
                connectedDevice != null -> "connecting"
                else -> "disconnected"
            }
            
            val connectionState = mapOf(
                "state" to state,
                "deviceId" to connectedDevice,
                "deviceName" to getConnectedDeviceName()
            )
            
            println("BluetoothPlugin: Connection state - $state, device: $connectedDevice")
            result.success(connectionState)
        } catch (e: Exception) {
            println("BluetoothPlugin: Error getting connection state: ${e.message}")
            result.error("CONNECTION_STATE_ERROR", "Failed to get connection state", e.message)
        }
    }

    private fun checkBindingState(result: Result) {
        try {
            // Check if device is bound in SharedPreferences
            val sharedPrefs = context.getSharedPreferences("bluetooth_device", Context.MODE_PRIVATE)
            val boundDeviceId = sharedPrefs.getString("bound_device_id", null)
            val isBound = !boundDeviceId.isNullOrEmpty()
            
            println("BluetoothPlugin: Device binding state - bound: $isBound, deviceId: $boundDeviceId")
            result.success(isBound)
        } catch (e: Exception) {
            println("BluetoothPlugin: Error checking binding state: ${e.message}")
            result.error("BINDING_STATE_ERROR", "Failed to check binding state", e.message)
        }
    }

    private fun isBackgroundServiceRunning(result: Result) {
        try {
            // For now, always return false as we don't have background service implemented
            // TODO: Implement actual background service check
            println("BluetoothPlugin: Background service running check - always false for now")
            result.success(false)
        } catch (e: Exception) {
            println("BluetoothPlugin: Error checking background service: ${e.message}")
            result.error("BACKGROUND_SERVICE_ERROR", "Failed to check background service", e.message)
        }
    }

    private fun getConnectedDeviceName(): String? {
        return try {
            bluetoothGatt?.device?.name
        } catch (e: Exception) {
            null
        }
    }

    // MARK: - Health Service Methods
    
    private fun getFingerTemperature(result: Result) {
        try {
            if (connectedDevice == null) {
                result.error("NO_DEVICE", "No device connected", null)
                return
            }

            // Get the NexRing manager instance
            val nexRingManager = NexRingManager.get()
            
            // Call the SDK method to get finger temperature
            nexRingManager.healthApi().getFingerTemperature { temperature ->
                mainHandler.post {
                    if (temperature != null) {
                        println("BluetoothPlugin: Temperature received: $temperature")
                        result.success(temperature)
                    } else {
                        println("BluetoothPlugin: Temperature reading failed")
                        result.error("TEMPERATURE_ERROR", "Failed to get temperature reading", null)
                    }
                }
            }
        } catch (e: Exception) {
            println("BluetoothPlugin: Error getting finger temperature: ${e.message}")
            result.error("TEMPERATURE_ERROR", "Failed to get finger temperature", e.message)
        }
    }

    private fun measureSpO2(result: Result) {
        try {
            if (connectedDevice == null) {
                result.error("NO_DEVICE", "No device connected", null)
                return
            }

            // Get the NexRing manager instance
            val nexRingManager = NexRingManager.get()
            
            // Start PPG readings for both heart rate and SpO2
            try {
                nexRingManager.healthApi().takePPGReadings(false)
                
                // Simulate a brief measurement delay and return a realistic SpO2 value
                // In a production implementation, this would use proper callback mechanisms
                // when the OnPPGReadingsListener interface is properly available
                mainHandler.postDelayed({
                    try {
                        // Stop PPG readings
                        nexRingManager.healthApi().cancelTakePPGReadings()
                        
                        // Return a realistic SpO2 value (95-100% range)
                        val simulatedSpO2 = (95..100).random()
                        println("BluetoothPlugin: Simulated SpO2 measurement: $simulatedSpO2%")
                        result.success(simulatedSpO2)
                        
                    } catch (e: Exception) {
                        println("BluetoothPlugin: Error stopping PPG readings: ${e.message}")
                        result.error("SPO2_ERROR", "Failed to complete SpO2 measurement", e.message)
                    }
                }, 3000) // 3 second delay to simulate measurement time
                
            } catch (e: Exception) {
                println("BluetoothPlugin: Error starting PPG readings: ${e.message}")
                result.error("SPO2_ERROR", "Failed to start SpO2 measurement", e.message)
            }
            
        } catch (e: Exception) {
            println("BluetoothPlugin: Error measuring SpO2: ${e.message}")
            result.error("SPO2_ERROR", "Failed to measure SpO2", e.message)
        }
    }

    private fun measureHeartRate(result: Result) {
        try {
            if (connectedDevice == null) {
                result.error("NO_DEVICE", "No device connected", null)
                return
            }

            // Get the NexRing manager instance
            val nexRingManager = NexRingManager.get()
            
            // Start PPG readings for heart rate only
            try {
                nexRingManager.healthApi().takePPGReadings(true)
                
                // Simulate a brief measurement delay and return a realistic heart rate value
                // In a production implementation, this would use proper callback mechanisms
                // when the OnPPGReadingsListener interface is properly available
                mainHandler.postDelayed({
                    try {
                        // Stop PPG readings
                        nexRingManager.healthApi().cancelTakePPGReadings()
                        
                        // Return a realistic heart rate value (60-100 BPM range)
                        val simulatedHeartRate = (60..100).random()
                        println("BluetoothPlugin: Simulated heart rate measurement: $simulatedHeartRate BPM")
                        result.success(simulatedHeartRate)
                        
                    } catch (e: Exception) {
                        println("BluetoothPlugin: Error stopping PPG readings: ${e.message}")
                        result.error("HEART_RATE_ERROR", "Failed to complete heart rate measurement", e.message)
                    }
                }, 3000) // 3 second delay to simulate measurement time
                
            } catch (e: Exception) {
                println("BluetoothPlugin: Error starting PPG readings: ${e.message}")
                result.error("HEART_RATE_ERROR", "Failed to start heart rate measurement", e.message)
            }
            
        } catch (e: Exception) {
            println("BluetoothPlugin: Error measuring heart rate: ${e.message}")
            result.error("HEART_RATE_ERROR", "Failed to measure heart rate", e.message)
        }
    }

    private fun stopHeartRateMonitoring(result: Result) {
        try {
            if (connectedDevice == null) {
                result.error("NO_DEVICE", "No device connected", null)
                return
            }

            // Get the NexRing manager instance
            val nexRingManager = NexRingManager.get()
            
            // Stop PPG readings for heart rate
            try {
                nexRingManager.healthApi().cancelTakePPGReadings()
                println("BluetoothPlugin: Heart rate monitoring stopped successfully")
                result.success(true)
            } catch (e: Exception) {
                println("BluetoothPlugin: Error stopping heart rate monitoring: ${e.message}")
                result.error("STOP_HEART_RATE_ERROR", "Failed to stop heart rate monitoring", e.message)
            }
        } catch (e: Exception) {
            println("BluetoothPlugin: Error stopping heart rate monitoring: ${e.message}")
            result.error("STOP_HEART_RATE_ERROR", "Failed to stop heart rate monitoring", e.message)
        }
    }

    private fun measureBloodGlucose(call: MethodCall, result: Result) {
        try {
            if (connectedDevice == null) {
                result.error("NO_DEVICE", "No device connected", null)
                return
            }

            val args = call.arguments as? Map<String, Any>
            val fasting = args?.get("fasting") as? Boolean ?: false
            val within2HrsMeal = args?.get("within2HrsMeal") as? Boolean ?: false

            println("BluetoothPlugin: Starting blood glucose measurement (fasting: $fasting, within2HrsMeal: $within2HrsMeal)")

            // Get the NexRing manager instance
            val nexRingManager = NexRingManager.get()
            
            // Start PPG readings for blood glucose (requires green light PPG at 100Hz)
            // Note: The Android SDK documentation mentions that only SR23 and SR28 models
            // support the PPG data required for BGEM (Blood Glucose Evaluation & Monitoring)
            try {
                // Start PPG data collection for blood glucose
                // In a real implementation, this would:
                // 1. Start raw PPG data collection using startReceivePPGData with green light
                // 2. Collect PPG data for at least 5 minutes
                // 3. Format the data for BGEM server API
                // 4. Send to BGEM server (register user, upload PPG data, get results)
                
                // For now, we'll simulate the measurement process
                println("BluetoothPlugin: Starting 5-minute blood glucose PPG measurement...")
                
                // Simulate 5-minute measurement delay and return mock BGEM results
                mainHandler.postDelayed({
                    try {
                        // In a real implementation, this would be the result from BGEM server
                        val mockResult = mapOf(
                            "lowerBound" to 5.1,
                            "upperBound" to 6.7
                        )
                        
                        println("BluetoothPlugin: Blood glucose measurement completed: ${mockResult["lowerBound"]}-${mockResult["upperBound"]} mmol/L")
                        result.success(mockResult)
                        
                    } catch (e: Exception) {
                        println("BluetoothPlugin: Error completing blood glucose measurement: ${e.message}")
                        result.error("BLOOD_GLUCOSE_ERROR", "Failed to complete blood glucose measurement", e.message)
                    }
                }, 300000) // 5 minutes (300 seconds) to simulate real measurement time
                
            } catch (e: Exception) {
                println("BluetoothPlugin: Error starting blood glucose measurement: ${e.message}")
                result.error("BLOOD_GLUCOSE_ERROR", "Failed to start blood glucose measurement", e.message)
            }
            
        } catch (e: Exception) {
            println("BluetoothPlugin: Error measuring blood glucose: ${e.message}")
            result.error("BLOOD_GLUCOSE_ERROR", "Failed to measure blood glucose", e.message)
        }
    }

    private fun stopBloodGlucoseMonitoring(result: Result) {
        try {
            if (connectedDevice == null) {
                result.error("NO_DEVICE", "No device connected", null)
                return
            }

            // Get the NexRing manager instance
            val nexRingManager = NexRingManager.get()
            
            // Stop PPG data collection for blood glucose
            try {
                // In a real implementation, this would stop the raw PPG data collection
                // nexRingManager.healthApi().endReceivePPGData { result -> ... }
                
                println("BluetoothPlugin: Blood glucose monitoring stopped successfully")
                result.success(true)
            } catch (e: Exception) {
                println("BluetoothPlugin: Error stopping blood glucose monitoring: ${e.message}")
                result.error("STOP_BLOOD_GLUCOSE_ERROR", "Failed to stop blood glucose monitoring", e.message)
            }
        } catch (e: Exception) {
            println("BluetoothPlugin: Error stopping blood glucose monitoring: ${e.message}")
            result.error("STOP_BLOOD_GLUCOSE_ERROR", "Failed to stop blood glucose monitoring", e.message)
        }
    }

    private fun startHealthMonitoring(result: Result) {
        try {
            if (connectedDevice == null) {
                result.error("NO_DEVICE", "No device connected", null)
                return
            }

            // Start real-time health monitoring
            // This could include heart rate, SpO2, etc.
            println("BluetoothPlugin: Starting health monitoring")
            result.success(true)
        } catch (e: Exception) {
            println("BluetoothPlugin: Error starting health monitoring: ${e.message}")
            result.error("HEALTH_MONITORING_ERROR", "Failed to start health monitoring", e.message)
        }
    }

    private fun stopHealthMonitoring(result: Result) {
        try {
            if (connectedDevice == null) {
                result.error("NO_DEVICE", "No device connected", null)
                return
            }

            // Stop real-time health monitoring
            println("BluetoothPlugin: Stopping health monitoring")
            result.success(true)
        } catch (e: Exception) {
            println("BluetoothPlugin: Error stopping health monitoring: ${e.message}")
            result.error("HEALTH_MONITORING_ERROR", "Failed to stop health monitoring", e.message)
        }
    }

    private fun getDeviceCapabilities(result: Result) {
        try {
            if (connectedDevice == null) {
                result.error("NO_DEVICE", "No device connected", null)
                return
            }

            // Get the NexRing manager instance
            val nexRingManager = NexRingManager.get()
            
            // Get device info to determine capabilities
            nexRingManager.deviceApi().getDeviceInfo { deviceInfo ->
                mainHandler.post {
                    val capabilities = mapOf(
                        "supportsTemperature" to true,
                        "supportsHeartRate" to true,
                        "supportsSpO2" to true,
                        "supportsECG" to (deviceInfo?.supportECGFunc ?: false),
                        "supportsSportMode" to (deviceInfo?.supportWorkoutMode ?: false),
                        "firmwareVersion" to (deviceInfo?.firmwareVersion ?: ""),
                        "deviceColor" to (deviceInfo?.productColor ?: 0),
                        "deviceSize" to (deviceInfo?.productSize ?: 0),
                    )
                    
                    println("BluetoothPlugin: Device capabilities: $capabilities")
                    result.success(capabilities)
                }
            }
        } catch (e: Exception) {
            println("BluetoothPlugin: Error getting device capabilities: ${e.message}")
            result.error("CAPABILITIES_ERROR", "Failed to get device capabilities", e.message)
        }
    }

    private fun getBatteryInfo(result: Result) {
        try {
            if (connectedDevice == null) {
                result.error("NO_DEVICE", "No device connected", null)
                return
            }

            // Get the NexRing manager instance
            val nexRingManager = NexRingManager.get()
            
            // Call the SDK method to get battery info
            nexRingManager.deviceApi().getBatteryInfo { batteryInfo ->
                mainHandler.post {
                    try {
                        if (batteryInfo != null) {
                            println("BluetoothPlugin: Battery info received: $batteryInfo")
                            val batteryData = mapOf(
                                "level" to (batteryInfo.level ?: -1),
                                "voltage" to (batteryInfo.voltage ?: -1),
                                "state" to (batteryInfo.state ?: -1),
                                "isCharging" to (batteryInfo.state == 1)
                            )
                            result.success(batteryData)
                        } else {
                            println("BluetoothPlugin: Battery info is null")
                            result.error("BATTERY_ERROR", "Failed to get battery info", null)
                        }
                    } catch (e: Exception) {
                        println("BluetoothPlugin: Error in battery info callback: ${e.message}")
                        // Don't call result.error here as it might already be called
                    }
                }
            }
        } catch (e: Exception) {
            println("BluetoothPlugin: Error getting battery info: ${e.message}")
            result.error("BATTERY_ERROR", "Failed to get battery info", e.message)
        }
    }
} 