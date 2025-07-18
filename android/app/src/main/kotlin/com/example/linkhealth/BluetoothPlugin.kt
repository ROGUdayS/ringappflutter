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
import android.content.SharedPreferences
import android.preference.PreferenceManager
import android.app.Application
import io.flutter.plugin.common.BinaryMessenger

class BluetoothPlugin : FlutterPlugin, MethodCallHandler, PluginRegistry.ActivityResultListener, ActivityAware {
    private lateinit var context: Context
    private lateinit var methodChannel: MethodChannel
    private lateinit var stateChannel: EventChannel
    private lateinit var scanChannel: EventChannel
    private lateinit var connectionChannel: EventChannel
    
    // Bluetooth components
    private var bluetoothAdapter: BluetoothAdapter? = null
    private var bluetoothLeScanner: BluetoothLeScanner? = null
    private var isScanning = false
    private var connectedDevice: String? = null
    private var bluetoothGatt: BluetoothGatt? = null
    private val mainHandler = Handler(Looper.getMainLooper())
    
    // Activity for permission requests
    private var activity: Activity? = null

    // Stream sinks
    private var stateEventSink: EventChannel.EventSink? = null
    private var scanEventSink: EventChannel.EventSink? = null
    private var connectionEventSink: EventChannel.EventSink? = null
    
    // Auto-reconnection variables
    private var isAutoReconnecting = false
    private var autoReconnectAttempts = 0
    private val maxAutoReconnectAttempts = 5
    private val autoReconnectDelayMs = 3000L // 3 seconds
    private var autoReconnectRunnable: Runnable? = null
    private lateinit var sharedPreferences: SharedPreferences
    
    // Persistent connection management
    private val PREF_LAST_CONNECTED_DEVICE = "last_connected_device"
    private val PREF_AUTO_RECONNECT_ENABLED = "auto_reconnect_enabled"
    private val PREF_CONNECTION_STATE = "connection_state"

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
        sharedPreferences = PreferenceManager.getDefaultSharedPreferences(context)
        setupChannels(binding.binaryMessenger)
        initializeBluetooth()
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        methodChannel.setMethodCallHandler(null)
        stateChannel.setStreamHandler(null)
        scanChannel.setStreamHandler(null)
        connectionChannel.setStreamHandler(null)
        
        // Clean up Bluetooth connections
        disconnectGatt()
        stopAutoReconnect()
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
            "testSDK" -> testSDK(result)
            "setAutoReconnectEnabled" -> setAutoReconnectEnabled(call.argument<Boolean>("enabled") ?: true)
            "isAutoReconnectEnabled" -> result.success(sharedPreferences.getBoolean(PREF_AUTO_RECONNECT_ENABLED, true))
            "startForegroundService" -> {
                val intent = Intent(context, ForegroundBluetoothService::class.java)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(intent)
                } else {
                    context.startService(intent)
                }
                result.success(true)
            }
            "stopForegroundService" -> {
                val intent = Intent(context, ForegroundBluetoothService::class.java)
                context.stopService(intent)
                result.success(true)
            }
            "isForegroundServiceRunning" -> {
                val isRunning = sharedPreferences.getBoolean(ForegroundBluetoothService.PREF_SERVICE_RUNNING, false)
                result.success(isRunning)
            }
            "getServiceConnectionState" -> {
                val state = sharedPreferences.getString(ForegroundBluetoothService.PREF_CONNECTION_STATE, "disconnected")
                result.success(state)
            }
            "getServiceConnectedDevice" -> {
                val device = sharedPreferences.getString(ForegroundBluetoothService.PREF_LAST_CONNECTED_DEVICE, null)
                result.success(device)
            }
            "connectViaService" -> {
                val deviceId = call.argument<String>("deviceId")
                if (deviceId != null) {
                    val intent = Intent(context, ForegroundBluetoothService::class.java).apply {
                        action = ForegroundBluetoothService.ACTION_CONNECT
                        putExtra("deviceId", deviceId)
                    }
                    context.startService(intent)
                    result.success(true)
                } else {
                    result.error("INVALID_ARGUMENT", "Device ID is required", null)
                }
            }
            "disconnectViaService" -> {
                val intent = Intent(context, ForegroundBluetoothService::class.java).apply {
                    action = ForegroundBluetoothService.ACTION_DISCONNECT
                }
                context.startService(intent)
                result.success(true)
            }
            "getBackgroundHealthData" -> {
                val heartRate = sharedPreferences.getInt("last_heart_rate", -1)
                val spo2 = sharedPreferences.getInt("last_spo2", -1)
                val hrv = sharedPreferences.getInt("last_hrv", -1)
                val timestamp = sharedPreferences.getLong("last_heart_rate_timestamp", 0)
                
                val data = mapOf(
                    "heartRate" to heartRate,
                    "spo2" to spo2,
                    "hrv" to hrv,
                    "timestamp" to timestamp
                )
                result.success(data)
            }
            "getBackgroundSleepData" -> {
                val startTs = sharedPreferences.getLong("last_sleep_start", 0)
                val endTs = sharedPreferences.getLong("last_sleep_end", 0)
                val duration = sharedPreferences.getLong("last_sleep_duration", 0)
                val efficiency = sharedPreferences.getFloat("last_sleep_efficiency", 0.0f)
                val hr = sharedPreferences.getFloat("last_sleep_hr", 0.0f)
                val hrv = sharedPreferences.getFloat("last_sleep_hrv", 0.0f)
                
                val data = mapOf(
                    "startTs" to startTs,
                    "endTs" to endTs,
                    "duration" to duration,
                    "efficiency" to efficiency,
                    "hr" to hr,
                    "hrv" to hrv
                )
                result.success(data)
            }
            "startPPGReadings" -> startPPGReadings(call, result)
            "stopPPGReadings" -> stopPPGReadings(result)
            "startWorkoutMode" -> startWorkoutMode(call, result)
            "stopWorkoutMode" -> stopWorkoutMode(result)
            "syncDeviceData" -> syncDeviceData(result)
            "getSleepData" -> getSleepData(call, result)
            "getWorkoutData" -> getWorkoutData(call, result)
            "getStepsData" -> getStepsData(call, result)
            "setHealthMeasurementDuration" -> setHealthMeasurementDuration(call, result)
            "getHealthMeasurementDuration" -> getHealthMeasurementDuration(result)
            "setPPGParams" -> setPPGParams(call, result)
            "getPPGParams" -> getPPGParams(result)
            "getFingerTemperature" -> getFingerTemperature(result)
            "syncTimestamp" -> syncTimestamp(result)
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

            // Check if we should auto-reconnect to the last device
            checkForAutoReconnect()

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
            println("BluetoothPlugin: Missing required permissions")
            result.error("PERMISSION_ERROR", "Missing required Bluetooth permissions", null)
            return
        }

        if (isScanning) {
            println("BluetoothPlugin: Already scanning")
            result.success(true)
            return
        }

        try {
            isScanning = true
            println("BluetoothPlugin: Starting real device scan")
            
            // Configure scan settings
            val scanSettings = ScanSettings.Builder()
                .setScanMode(ScanSettings.SCAN_MODE_LOW_LATENCY)
                .build()

            // Start scanning
            bluetoothLeScanner?.startScan(null, scanSettings, scanCallback)
            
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
            
            // Log all discovered devices for debugging
            println("BluetoothPlugin: Discovered device: ${device.address} - ${device.name ?: "Unknown"} - RSSI: $rssi")
            
            // Check if this is a NexRing device by name or address pattern
            val deviceName = device.name ?: ""
            val deviceAddress = device.address
            
            // Show devices that match NexRing patterns
            val isNexRingDevice = deviceName.startsWith("SR09") || 
                                 deviceName.startsWith("SR09_") ||
                                 deviceAddress.startsWith("EC:EA:") ||
                                 (scanRecord != null && scanRecord.bytes.matchFromAdvertisementData())
            
            if (isNexRingDevice) {
                println("BluetoothPlugin: Found NexRing device: $deviceName ($deviceAddress)")
                
                try {
                    // Try to parse device information using NexRing SDK
                    val deviceInfo = if (scanRecord != null) {
                        scanRecord.bytes.parseScanRecord()
                    } else {
                        // Create default device info if scan record is null
                        null
                    }
                    
                    mainHandler.post {
                        val deviceMap = mapOf(
                            "id" to device.address,
                            "name" to deviceName,
                            "rssi" to rssi,
                            "isConnectable" to true,
                            "color" to (deviceInfo?.color ?: -1),
                            "size" to (deviceInfo?.size ?: -1),
                            "batteryState" to (deviceInfo?.batteryState ?: -1),
                            "batteryLevel" to (deviceInfo?.batteryLevel ?: -1),
                            "generation" to (deviceInfo?.generation ?: -1)
                        )
                        
                        println("BluetoothPlugin: Sending device to Flutter: $deviceMap")
                        scanEventSink?.success(listOf(deviceMap))
                    }
                } catch (e: Exception) {
                    println("BluetoothPlugin: Error parsing device info: ${e.message}")
                    // Fallback to basic device info
                    mainHandler.post {
                        val deviceMap = mapOf(
                            "id" to device.address,
                            "name" to deviceName,
                            "rssi" to rssi,
                            "isConnectable" to true
                        )
                        println("BluetoothPlugin: Sending basic device info to Flutter: $deviceMap")
                        scanEventSink?.success(listOf(deviceMap))
                    }
                }
            } else {
                println("BluetoothPlugin: Ignoring non-NexRing device: $deviceName ($deviceAddress)")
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
            
            // Send connecting state
            sendConnectionState("connecting")
            
            // Get the Bluetooth device
            val device = bluetoothAdapter?.getRemoteDevice(deviceId)
            if (device == null) {
                sendConnectionState("disconnected")
                result.error("DEVICE_NOT_FOUND", "Device not found", null)
                return
            }

            // Connect to the device with autoConnect = true for better stability
            bluetoothGatt = device.connectGatt(context, true, gattCallback)
            
            result.success(true)
        } catch (e: Exception) {
            println("BluetoothPlugin: Error in connect: ${e.message}")
            sendConnectionState("disconnected")
            result.error("CONNECTION_ERROR", "Failed to connect", e.message)
        }
    }

    // Enhanced GATT callback to handle SDK reinitialization after reconnection
    private val gattCallback = object : BluetoothGattCallback() {
        override fun onConnectionStateChange(gatt: BluetoothGatt, status: Int, newState: Int) {
            println("BluetoothPlugin: Connection state changed - status: $status, newState: $newState")
            
            when (newState) {
                BluetoothProfile.STATE_CONNECTED -> {
                    println("BluetoothPlugin: Connected to GATT server")
                    connectedDevice = gatt.device.address
                    saveConnectedDevice(connectedDevice!!)
                    stopAutoReconnect()
                    sendConnectionState("connected")
                    
                    // Request MTU negotiation for better data transfer
                    println("BluetoothPlugin: Requesting MTU negotiation...")
                    gatt.requestMtu(512)
                }
                BluetoothProfile.STATE_DISCONNECTED -> {
                    println("BluetoothPlugin: Disconnected from GATT server")
                    connectedDevice = null
                    clearConnectedDevice()
                    sendConnectionState("disconnected")
                    
                    // Check if auto-reconnect is enabled and start reconnection
                    val autoReconnectEnabled = sharedPreferences.getBoolean(PREF_AUTO_RECONNECT_ENABLED, true)
                    if (autoReconnectEnabled && gatt.device.address != null) {
                        println("BluetoothPlugin: Auto-reconnect enabled, starting reconnection...")
                        startAutoReconnect(gatt.device.address)
                    }
                }
            }
        }

        override fun onMtuChanged(gatt: BluetoothGatt, mtu: Int, status: Int) {
            println("BluetoothPlugin: MTU changed - mtu: $mtu, status: $status")
            if (status == BluetoothGatt.GATT_SUCCESS) {
                println("BluetoothPlugin: MTU negotiation successful, MTU size: $mtu")
                // Start service discovery after MTU negotiation
                println("BluetoothPlugin: Starting service discovery...")
                gatt.discoverServices()
            } else {
                println("BluetoothPlugin: MTU negotiation failed, proceeding with service discovery...")
                gatt.discoverServices()
            }
        }

        override fun onServicesDiscovered(gatt: BluetoothGatt, status: Int) {
            println("BluetoothPlugin: Services discovered - status: $status")
            if (status == BluetoothGatt.GATT_SUCCESS) {
                println("BluetoothPlugin: Logging discovered services and characteristics...")
                
                // Log all services and characteristics for debugging
                for (service in gatt.services) {
                    println("BLE: Service: ${service.uuid}")
                    for (characteristic in service.characteristics) {
                        println("BLE:   Char: ${characteristic.uuid}")
                        println("BLE:     Properties: ${characteristic.properties}")
                    }
                }
                
                // Check if we have the NexRing service
                val nexRingService = gatt.getService(NEXRING_SERVICE_UUID)
                val hasNexRingService = nexRingService != null
                println("BluetoothPlugin: Has NexRing service: $hasNexRingService")
                
                if (hasNexRingService) {
                    println("BluetoothPlugin: Found NexRing service: ${nexRingService!!.uuid}")
                    
                    // Log all characteristics in the NexRing service
                    val matchingCharacteristics = mutableListOf<BluetoothGattCharacteristic>()
                    for (characteristic in nexRingService.characteristics) {
                        if (NEXRING_CHARACTERISTIC_UUIDS.contains(characteristic.uuid)) {
                            matchingCharacteristics.add(characteristic)
                            println("BluetoothPlugin:   - ${characteristic.uuid}")
                        }
                    }
                    println("BluetoothPlugin: Found ${matchingCharacteristics.size} matching characteristics:")
                    
                    // Enable notifications for the notification characteristic
                    val notificationChar = nexRingService.getCharacteristic(
                        UUID.fromString("5f78df94-798c-46f5-990a-b3eb6a065c88")
                    )
                    if (notificationChar != null) {
                        println("BluetoothPlugin: Enabling notifications for characteristic: ${notificationChar.uuid}")
                        gatt.setCharacteristicNotification(notificationChar, true)
                        
                        // Write to the descriptor to enable notifications
                        val descriptor = notificationChar.getDescriptor(
                            UUID.fromString("00002902-0000-1000-8000-00805f9b34fb")
                        )
                        if (descriptor != null) {
                            descriptor.value = BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE
                            gatt.writeDescriptor(descriptor)
                            println("BluetoothPlugin: Notification descriptor written for: ${notificationChar.uuid}")
                        }
                    }
                    
                    // Manually set up the SDK with the GATT connection
                    println("BluetoothPlugin: Manually setting up SDK...")
                    try {
                        // Use reflection to call refresh() method
                        val refreshMethod = gatt.javaClass.getMethod("refresh")
                        refreshMethod.invoke(gatt)
                        println("BluetoothPlugin: GATT refresh called successfully")
                    } catch (e: Exception) {
                        println("BluetoothPlugin: Error calling GATT refresh: ${e.message}")
                    }
                    
                    // Set up the SDK with the GATT connection
                    try {
                        val manager = NexRingManager.get()
                        manager.setBleGatt(gatt)
                        println("BluetoothPlugin: setBleGatt called successfully")
                        
                        // Register the ring service
                        manager.registerRingService()
                        println("BluetoothPlugin: registerRingService called successfully")
                        
                        // Wait a bit for the service to be registered
                        Handler(Looper.getMainLooper()).postDelayed({
                            try {
                                val deviceApi = manager.deviceApi()
                                if (deviceApi != null) {
                                    println("BluetoothPlugin: Device API obtained successfully after manual setup")
                                    // Send connection event to Flutter
                                    sendConnectionEvent("device_ready", mapOf<String, Any>(
                                        "deviceId" to (connectedDevice ?: ""),
                                        "sdkReady" to true
                                    ))
                                } else {
                                    println("BluetoothPlugin: Device API is null after manual setup")
                                }
                            } catch (e: Exception) {
                                println("BluetoothPlugin: Error getting device API after setup: ${e.message}")
                            }
                        }, 2000) // 2 second delay
                        
                    } catch (e: Exception) {
                        println("BluetoothPlugin: Error setting up SDK: ${e.message}")
                        e.printStackTrace()
                    }
                } else {
                    println("BluetoothPlugin: NexRing service not found")
                }
            } else {
                println("BluetoothPlugin: Service discovery failed with status: $status")
            }
        }

        override fun onCharacteristicChanged(gatt: BluetoothGatt, characteristic: BluetoothGattCharacteristic, value: ByteArray) {
            // Handle characteristic changes (notifications from the device)
            println("BluetoothPlugin: Characteristic changed: ${characteristic.uuid}")
            println("BluetoothPlugin: Value: ${value.contentToString()}")
            
            // Forward to SDK if it's a NexRing characteristic
            try {
                val manager = NexRingManager.get()
                if (manager.isRingServiceRegistered()) {
                    // The SDK should handle the characteristic changes automatically
                    println("BluetoothPlugin: SDK should handle characteristic change")
                }
            } catch (e: Exception) {
                println("BluetoothPlugin: Error handling characteristic change: ${e.message}")
            }
        }
    }

    private fun disconnect(result: Result) {
        try {
            println("BluetoothPlugin: Disconnecting from device")
            sendConnectionState("disconnecting")
            
            // Stop any auto-reconnection attempts
            stopAutoReconnect()
            
            disconnectGatt()
            connectedDevice = null
            clearConnectedDevice()
            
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

                println("BluetoothPlugin: Device API obtained, checking bind state first...")
                
                // First check if device is already bound
                println("BluetoothPlugin: About to call getBindState...")
                
                // Add timeout for bind state check
                val bindStateTimeout = Handler(Looper.getMainLooper())
                val bindStateTimeoutRunnable = Runnable {
                    println("BluetoothPlugin: Bind state check timeout, proceeding with bind attempt...")
                    // Timeout occurred, try to bind anyway
                    attemptBindAndGetInfo(deviceApi, result)
                }
                
                try {
                    deviceApi.getBindState { isBound ->
                        println("BluetoothPlugin: Bind state check callback received: $isBound")
                        // Cancel timeout since we got a response
                        bindStateTimeout.removeCallbacks(bindStateTimeoutRunnable)
                        
                        mainHandler.post {
                            if (isBound == true) {
                                println("BluetoothPlugin: Device is already bound, getting info directly...")
                                // Device is already bound, get info directly
                                getDeviceInfoDirectly(deviceApi, result)
                            } else {
                                println("BluetoothPlugin: Device is not bound, attempting to bind...")
                                // Device is not bound, try to bind first
                                attemptBindAndGetInfo(deviceApi, result)
                            }
                        }
                    }
                    println("BluetoothPlugin: getBindState call completed")
                } catch (e: Exception) {
                    println("BluetoothPlugin: Error calling getBindState: ${e.message}")
                    e.printStackTrace()
                    // Cancel timeout and proceed with bind attempt
                    bindStateTimeout.removeCallbacks(bindStateTimeoutRunnable)
                    attemptBindAndGetInfo(deviceApi, result)
                }
                
                // Set timeout for bind state check (3 seconds)
                bindStateTimeout.postDelayed(bindStateTimeoutRunnable, 3000)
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
            connectionEventSink?.success(state)
            println("BluetoothPlugin: Connection state sent to Flutter: $state")
        }
    }

    private fun sendConnectionEvent(event: String, data: Map<String, Any>) {
        val eventData = mapOf(
            "event" to event,
            "data" to data
        )
        mainHandler.post {
            connectionEventSink?.success(eventData)
            println("BluetoothPlugin: Connection event sent to Flutter: $eventData")
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        when (requestCode) {
            REQUEST_ENABLE_BT -> {
                sendBluetoothState()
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

                println("BluetoothPlugin: Device API obtained, checking bind state first...")
                
                // First check if device is already bound
                println("BluetoothPlugin: About to call getBindState...")
                
                // Add timeout for bind state check
                val bindStateTimeout = Handler(Looper.getMainLooper())
                val bindStateTimeoutRunnable = Runnable {
                    println("BluetoothPlugin: Bind state check timeout, proceeding with bind attempt...")
                    // Timeout occurred, try to bind anyway
                    attemptBindAndGetInfo(deviceApi, result)
                }
                
                try {
                    deviceApi.getBindState { isBound ->
                        println("BluetoothPlugin: Bind state check callback received: $isBound")
                        // Cancel timeout since we got a response
                        bindStateTimeout.removeCallbacks(bindStateTimeoutRunnable)
                        
                        mainHandler.post {
                            if (isBound == true) {
                                println("BluetoothPlugin: Device is already bound, getting info directly...")
                                // Device is already bound, get info directly
                                getDeviceInfoDirectly(deviceApi, result)
                            } else {
                                println("BluetoothPlugin: Device is not bound, attempting to bind...")
                                // Device is not bound, try to bind first
                                attemptBindAndGetInfo(deviceApi, result)
                            }
                        }
                    }
                    println("BluetoothPlugin: getBindState call completed")
                } catch (e: Exception) {
                    println("BluetoothPlugin: Error calling getBindState: ${e.message}")
                    e.printStackTrace()
                    // Cancel timeout and proceed with bind attempt
                    bindStateTimeout.removeCallbacks(bindStateTimeoutRunnable)
                    attemptBindAndGetInfo(deviceApi, result)
                }
                
                // Set timeout for bind state check (3 seconds)
                bindStateTimeout.postDelayed(bindStateTimeoutRunnable, 3000)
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

    private fun attemptBindAndGetInfo(deviceApi: DeviceApi, result: Result) {
        // Try to bind with retry logic
        var bindAttempts = 0
        val maxBindAttempts = 3
        
        fun tryBind() {
            bindAttempts++
            println("BluetoothPlugin: Bind attempt $bindAttempts/$maxBindAttempts")
            
            deviceApi.bind { bindResult ->
                println("BluetoothPlugin: Bind callback result: $bindResult")
                when (bindResult) {
                    0 -> {
                        println("BluetoothPlugin: Bind successful (0), getting device info...")
                        // Delay before getting info to allow device to stabilize
                        Handler(Looper.getMainLooper()).postDelayed({
                            getDeviceInfoDirectly(deviceApi, result)
                        }, 3000) // 3 second delay after bind
                    }
                    -1 -> {
                        println("BluetoothPlugin: Bind failed with result -1")
                        if (bindAttempts < maxBindAttempts) {
                            // Retry after a delay
                            Handler(Looper.getMainLooper()).postDelayed({
                                tryBind()
                            }, 2000) // 2 second delay before retry
                        } else {
                            println("BluetoothPlugin: Bind failed after $maxBindAttempts attempts, trying to get device info without bind...")
                            // Try to get device info without binding as fallback
                            Handler(Looper.getMainLooper()).postDelayed({
                                getDeviceInfoDirectly(deviceApi, result)
                            }, 1000) // 1 second delay
                        }
                    }
                    else -> {
                        println("BluetoothPlugin: Bind failed with unknown result $bindResult")
                        if (bindAttempts < maxBindAttempts) {
                            // Retry after a delay
                            Handler(Looper.getMainLooper()).postDelayed({
                                tryBind()
                            }, 2000) // 2 second delay before retry
                        } else {
                            println("BluetoothPlugin: Bind failed after $maxBindAttempts attempts, trying to get device info without bind...")
                            // Try to get device info without binding as fallback
                            Handler(Looper.getMainLooper()).postDelayed({
                                getDeviceInfoDirectly(deviceApi, result)
                            }, 1000) // 1 second delay
                        }
                    }
                }
            }
        }
        
        tryBind()
    }

    private fun getDeviceInfoDirectly(deviceApi: DeviceApi, result: Result) {
        try {
            println("BluetoothPlugin: Getting device info directly...")
            
            // Use a flag to prevent multiple result submissions
            var resultSubmitted = false
            
            // Add timeout for battery info
            val batteryTimeout = Handler(Looper.getMainLooper())
            val batteryTimeoutRunnable = Runnable {
                if (!resultSubmitted) {
                    println("BluetoothPlugin: Battery info timeout, trying device info...")
                    resultSubmitted = true
                    deviceApi.getDeviceInfo { deviceInfo ->
                        println("BluetoothPlugin: Device info callback received: $deviceInfo")
                        val deviceData = mapOf(
                            "id" to connectedDevice,
                            "battery" to -1,
                            "batteryState" to -1,
                            "firmwareVersion" to (deviceInfo?.firmwareVersion ?: "Unknown"),
                            "deviceSize" to (deviceInfo?.productSize ?: -1),
                            "deviceColor" to (deviceInfo?.productColor ?: -1),
                            "chargingMode" to (deviceInfo?.chargingMode ?: -1)
                        )
                        println("BluetoothPlugin: Sending deviceData to Flutter (battery timeout): $deviceData")
                        result.success(deviceData)
                    }
                }
            }
            
            // Try to get battery info first
            try {
                deviceApi.getBatteryInfo { batteryInfo ->
                    println("BluetoothPlugin: Battery info callback received: $batteryInfo")
                    // Cancel timeout since we got battery info
                    batteryTimeout.removeCallbacks(batteryTimeoutRunnable)
                    
                    if (!resultSubmitted) {
                        // Now get device info
                        try {
                            deviceApi.getDeviceInfo { deviceInfo ->
                                println("BluetoothPlugin: Device info callback received: $deviceInfo")
                                if (!resultSubmitted) {
                                    resultSubmitted = true
                                    val deviceData = mapOf(
                                        "id" to connectedDevice,
                                        "battery" to (batteryInfo?.level ?: -1),
                                        "batteryState" to (batteryInfo?.state ?: -1),
                                        "firmwareVersion" to (deviceInfo?.firmwareVersion ?: "Unknown"),
                                        "deviceSize" to (deviceInfo?.productSize ?: -1),
                                        "deviceColor" to (deviceInfo?.productColor ?: -1),
                                        "chargingMode" to (deviceInfo?.chargingMode ?: -1)
                                    )
                                    println("BluetoothPlugin: Sending deviceData to Flutter: $deviceData")
                                    result.success(deviceData)
                                }
                            }
                        } catch (e: Exception) {
                            println("BluetoothPlugin: Error getting device info: ${e.message}")
                            if (!resultSubmitted) {
                                resultSubmitted = true
                                val deviceData = mapOf(
                                    "id" to connectedDevice,
                                    "battery" to (batteryInfo?.level ?: -1),
                                    "batteryState" to (batteryInfo?.state ?: -1),
                                    "firmwareVersion" to "Unknown",
                                    "deviceSize" to -1,
                                    "deviceColor" to -1,
                                    "chargingMode" to -1
                                )
                                println("BluetoothPlugin: Sending partial deviceData to Flutter: $deviceData")
                                result.success(deviceData)
                            }
                        }
                    }
                }
            } catch (e: Exception) {
                println("BluetoothPlugin: Error getting battery info: ${e.message}")
                // If battery info fails, try device info directly
                try {
                    deviceApi.getDeviceInfo { deviceInfo ->
                        println("BluetoothPlugin: Device info callback received: $deviceInfo")
                        if (!resultSubmitted) {
                            resultSubmitted = true
                            val deviceData = mapOf(
                                "id" to connectedDevice,
                                "battery" to -1,
                                "batteryState" to -1,
                                "firmwareVersion" to (deviceInfo?.firmwareVersion ?: "Unknown"),
                                "deviceSize" to (deviceInfo?.productSize ?: -1),
                                "deviceColor" to (deviceInfo?.productColor ?: -1),
                                "chargingMode" to (deviceInfo?.chargingMode ?: -1)
                            )
                            println("BluetoothPlugin: Sending deviceData to Flutter (no battery): $deviceData")
                            result.success(deviceData)
                        }
                    }
                } catch (e2: Exception) {
                    println("BluetoothPlugin: Error getting device info: ${e2.message}")
                    if (!resultSubmitted) {
                        resultSubmitted = true
                        val deviceData = mapOf(
                            "id" to connectedDevice,
                            "battery" to -1,
                            "batteryState" to -1,
                            "firmwareVersion" to "Unknown",
                            "deviceSize" to -1,
                            "deviceColor" to -1,
                            "chargingMode" to -1
                        )
                        println("BluetoothPlugin: Sending fallback deviceData to Flutter: $deviceData")
                        result.success(deviceData)
                    }
                }
            }
            
            // Set timeout for battery info
            batteryTimeout.postDelayed(batteryTimeoutRunnable, 5000) // 5 second timeout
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

    private fun ensureSDKRegistration(): DeviceApi? {
        try {
            // First check if the SDK is initialized
            val manager = NexRingManager.get()
            
            // Always try to register the ring service to ensure it's properly set up
            println("BluetoothPlugin: Ensuring ring service is registered...")
            try {
                manager.registerRingService()
                println("BluetoothPlugin: Ring service registered successfully.")
                
                // Add a small delay to allow the service to stabilize
                Thread.sleep(500)
            } catch (e: Exception) {
                println("BluetoothPlugin: Error registering ring service: ${e.message}")
                e.printStackTrace()
                // Don't return null immediately, try to get the device API anyway
            }
            
            // Try to get the device API
            val deviceApi = manager.deviceApi()
            if (deviceApi != null) {
                println("BluetoothPlugin: Device API obtained successfully")
                return deviceApi
            } else {
                println("BluetoothPlugin: Device API is null, trying to reinitialize...")
                
                // Try to reinitialize the SDK
                try {
                    NexRingManager.init(context.applicationContext as Application)
                    Thread.sleep(1000) // Wait for initialization
                    
                    val newManager = NexRingManager.get()
                    newManager.registerRingService()
                    Thread.sleep(500)
                    
                    val newDeviceApi = newManager.deviceApi()
                    if (newDeviceApi != null) {
                        println("BluetoothPlugin: Device API obtained after reinitialization")
                        return newDeviceApi
                    }
                } catch (e: Exception) {
                    println("BluetoothPlugin: Error reinitializing SDK: ${e.message}")
                    e.printStackTrace()
                }
                
                return null
            }
        } catch (e: Exception) {
            println("BluetoothPlugin: SDK not initialized or not available: ${e.message}")
            e.printStackTrace()
            
            // Try to reinitialize the entire SDK
            try {
                println("BluetoothPlugin: Attempting to reinitialize SDK...")
                NexRingManager.init(context.applicationContext as Application)
                Thread.sleep(1000)
                
                val manager = NexRingManager.get()
                manager.registerRingService()
                Thread.sleep(500)
                
                val deviceApi = manager.deviceApi()
                if (deviceApi != null) {
                    println("BluetoothPlugin: Device API obtained after full reinitialization")
                    return deviceApi
                }
            } catch (reinitException: Exception) {
                println("BluetoothPlugin: Error in full SDK reinitialization: ${reinitException.message}")
                reinitException.printStackTrace()
            }
            
            return null
        }
    }

    private fun ensureHealthApiRegistration(): HealthApi? {
        try {
            val manager = NexRingManager.get()
            if (manager.isRingServiceRegistered()) {
                val healthApi = manager.healthApi()
                if (healthApi != null) {
                    println("BluetoothPlugin: Health API obtained successfully")
                    return healthApi
                }
            }
            println("BluetoothPlugin: Health API not available")
            return null
        } catch (e: Exception) {
            println("BluetoothPlugin: Error getting Health API: ${e.message}")
            e.printStackTrace()
            return null
        }
    }

    private fun ensureSleepApiRegistration(): SleepApi? {
        try {
            val manager = NexRingManager.get()
            if (manager.isRingServiceRegistered()) {
                val sleepApi = manager.sleepApi()
                if (sleepApi != null) {
                    println("BluetoothPlugin: Sleep API obtained successfully")
                    return sleepApi
                }
            }
            println("BluetoothPlugin: Sleep API not available")
            return null
        } catch (e: Exception) {
            println("BluetoothPlugin: Error getting Sleep API: ${e.message}")
            e.printStackTrace()
            return null
        }
    }

    private fun ensureSettingsApiRegistration(): SettingsApi? {
        try {
            val manager = NexRingManager.get()
            if (manager.isRingServiceRegistered()) {
                val settingsApi = manager.settingsApi()
                if (settingsApi != null) {
                    println("BluetoothPlugin: Settings API obtained successfully")
                    return settingsApi
                }
            }
            println("BluetoothPlugin: Settings API not available")
            return null
        } catch (e: Exception) {
            println("BluetoothPlugin: Error getting Settings API: ${e.message}")
            e.printStackTrace()
            return null
        }
    }



    private fun initializeBluetooth() {
        try {
            val bluetoothManager = context.getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager
            bluetoothAdapter = bluetoothManager.adapter
            
            // Initialize NexRing SDK
            NexRingManager.init(context.applicationContext as Application)
            
            // Check if we should auto-reconnect to the last device
            checkForAutoReconnect()
            
            sendBluetoothState()
        } catch (e: Exception) {
            println("BluetoothPlugin: Error initializing Bluetooth: ${e.message}")
        }
    }

    private fun checkForAutoReconnect() {
        val autoReconnectEnabled = sharedPreferences.getBoolean(PREF_AUTO_RECONNECT_ENABLED, true)
        val lastConnectedDevice = sharedPreferences.getString(PREF_LAST_CONNECTED_DEVICE, null)
        
        if (autoReconnectEnabled && lastConnectedDevice != null && bluetoothAdapter?.isEnabled == true) {
            println("BluetoothPlugin: Auto-reconnect enabled, attempting to reconnect to: $lastConnectedDevice")
            startAutoReconnect(lastConnectedDevice)
        }
    }

    private fun startAutoReconnect(deviceId: String) {
        if (isAutoReconnecting) {
            println("BluetoothPlugin: Auto-reconnect already in progress")
            return
        }
        
        isAutoReconnecting = true
        autoReconnectAttempts = 0
        
        autoReconnectRunnable = object : Runnable {
            override fun run() {
                if (autoReconnectAttempts >= maxAutoReconnectAttempts) {
                    println("BluetoothPlugin: Auto-reconnect failed after $maxAutoReconnectAttempts attempts")
                    stopAutoReconnect()
                    return
                }
                
                autoReconnectAttempts++
                println("BluetoothPlugin: Auto-reconnect attempt $autoReconnectAttempts/$maxAutoReconnectAttempts")
                
                // Try to connect
                try {
                    val device = bluetoothAdapter?.getRemoteDevice(deviceId)
                    if (device != null) {
                        bluetoothGatt = device.connectGatt(context, true, gattCallback)
                        sendConnectionState("connecting")
                    } else {
                        println("BluetoothPlugin: Device not found for auto-reconnect: $deviceId")
                        stopAutoReconnect()
                    }
                } catch (e: Exception) {
                    println("BluetoothPlugin: Error in auto-reconnect attempt: ${e.message}")
                    // Schedule next attempt
                    mainHandler.postDelayed(this, autoReconnectDelayMs)
                }
            }
        }
        
        mainHandler.post(autoReconnectRunnable!!)
    }

    private fun stopAutoReconnect() {
        isAutoReconnecting = false
        autoReconnectAttempts = 0
        autoReconnectRunnable?.let {
            mainHandler.removeCallbacks(it)
            autoReconnectRunnable = null
        }
    }

    private fun saveConnectedDevice(deviceId: String) {
        sharedPreferences.edit()
            .putString(PREF_LAST_CONNECTED_DEVICE, deviceId)
            .putString(PREF_CONNECTION_STATE, "connected")
            .apply()
    }

    private fun clearConnectedDevice() {
        sharedPreferences.edit()
            .remove(PREF_LAST_CONNECTED_DEVICE)
            .putString(PREF_CONNECTION_STATE, "disconnected")
            .apply()
    }

    private fun setAutoReconnectEnabled(enabled: Boolean) {
        sharedPreferences.edit()
            .putBoolean(PREF_AUTO_RECONNECT_ENABLED, enabled)
            .apply()
        println("BluetoothPlugin: Auto-reconnect enabled: $enabled")
    }

    private fun startPPGReadings(call: MethodCall, result: Result) {
        println("BluetoothPlugin: Start PPG readings command requested")
        try {
            val onlyHr = call.argument<Boolean>("onlyHr") ?: false

            val healthApi = ensureHealthApiRegistration()
            if (healthApi != null) {
                println("BluetoothPlugin: Starting PPG readings (onlyHr: $onlyHr)...")
                healthApi.takePPGReadings(onlyHr)
                println("BluetoothPlugin: PPG readings started successfully.")
                result.success(true)
            } else {
                println("BluetoothPlugin: Could not obtain healthApi for PPG readings")
                result.success(false)
            }
        } catch (e: Exception) {
            println("BluetoothPlugin: Error in startPPGReadings: ${e.message}")
            e.printStackTrace()
            result.error("PPG_ERROR", "Error starting PPG readings", e.message)
        }
    }

    private fun stopPPGReadings(result: Result) {
        println("BluetoothPlugin: Stop PPG readings command requested")
        try {
            val healthApi = ensureHealthApiRegistration()
            if (healthApi != null) {
                println("BluetoothPlugin: Stopping PPG readings...")
                healthApi.cancelTakePPGReadings()
                println("BluetoothPlugin: PPG readings stopped successfully.")
                result.success(true)
            } else {
                println("BluetoothPlugin: Could not obtain healthApi for PPG readings")
                result.success(false)
            }
        } catch (e: Exception) {
            println("BluetoothPlugin: Error in stopPPGReadings: ${e.message}")
            e.printStackTrace()
            result.error("PPG_ERROR", "Error stopping PPG readings", e.message)
        }
    }

    private fun startWorkoutMode(call: MethodCall, result: Result) {
        println("BluetoothPlugin: Start workout mode command requested")
        try {
            val interval = call.argument<Int>("interval") ?: 30 // Default to 30 seconds
            val duration = call.argument<Int>("duration") ?: 60 // Default to 60 minutes
            val isRunning = call.argument<Boolean>("isRunning") ?: false

            val healthApi = ensureHealthApiRegistration()
            if (healthApi != null) {
                println("BluetoothPlugin: Starting workout mode (interval: $interval, duration: $duration, isRunning: $isRunning)...")
                healthApi.startWorkoutMode(interval, duration, isRunning) { resultCode ->
                    println("BluetoothPlugin: Workout mode start result: $resultCode")
                    if (resultCode == 0) {
                        println("BluetoothPlugin: Workout mode started successfully.")
                        result.success(true)
                    } else {
                        println("BluetoothPlugin: Workout mode start failed with code: $resultCode")
                        result.success(false)
                    }
                }
            } else {
                println("BluetoothPlugin: Could not obtain healthApi for workout mode")
                result.success(false)
            }
        } catch (e: Exception) {
            println("BluetoothPlugin: Error in startWorkoutMode: ${e.message}")
            e.printStackTrace()
            result.error("WORKOUT_ERROR", "Error starting workout mode", e.message)
        }
    }

    private fun stopWorkoutMode(result: Result) {
        println("BluetoothPlugin: Stop workout mode command requested")
        try {
            val healthApi = ensureHealthApiRegistration()
            if (healthApi != null) {
                println("BluetoothPlugin: Stopping workout mode...")
                healthApi.endWorkoutMode { resultCode ->
                    println("BluetoothPlugin: Workout mode stop result: $resultCode")
                    if (resultCode == 0) {
                        println("BluetoothPlugin: Workout mode stopped successfully.")
                        result.success(true)
                    } else {
                        println("BluetoothPlugin: Workout mode stop failed with code: $resultCode")
                        result.success(false)
                    }
                }
            } else {
                println("BluetoothPlugin: Could not obtain healthApi for workout mode")
                result.success(false)
            }
        } catch (e: Exception) {
            println("BluetoothPlugin: Error in stopWorkoutMode: ${e.message}")
            e.printStackTrace()
            result.error("WORKOUT_ERROR", "Error stopping workout mode", e.message)
        }
    }

    private fun syncDeviceData(result: Result) {
        println("BluetoothPlugin: Sync device data command requested")
        try {
            val sleepApi = ensureSleepApiRegistration()
            if (sleepApi != null) {
                println("BluetoothPlugin: Starting device data sync...")
                sleepApi.syncDataFromDev()
                println("BluetoothPlugin: Device data sync initiated successfully.")
                result.success(true)
            } else {
                println("BluetoothPlugin: Could not obtain sleepApi for sync device data")
                result.success(false)
            }
        } catch (e: Exception) {
            println("BluetoothPlugin: Error in syncDeviceData: ${e.message}")
            e.printStackTrace()
            result.error("SYNC_ERROR", "Error syncing device data", e.message)
        }
    }

    private fun getSleepData(call: MethodCall, result: Result) {
        println("BluetoothPlugin: Get sleep data command requested")
        try {
            val btMac = call.argument<String>("btMac") ?: connectedDevice ?: ""
            val calendar = Calendar.getInstance()
            calendar.timeInMillis = call.argument<Long>("timestamp") ?: System.currentTimeMillis()

            val sleepApi = ensureSleepApiRegistration()
            if (sleepApi != null) {
                println("BluetoothPlugin: Getting sleep data for device: $btMac, date: ${calendar.time}")
                sleepApi.getSleepDataByDate(btMac, calendar) { sleepDataList ->
                    println("BluetoothPlugin: Sleep data callback received: $sleepDataList")
                    if (sleepDataList != null && sleepDataList.isNotEmpty()) {
                        // Convert sleep data to map format for Flutter
                        val sleepDataMap = sleepDataList.map { sleepData ->
                            mapOf(
                                "startTs" to sleepData.startTs,
                                "endTs" to sleepData.endTs,
                                "duration" to sleepData.duration,
                                "efficiency" to sleepData.efficiency,
                                "hr" to sleepData.hr,
                                "hrv" to sleepData.hrv,
                                "rr" to sleepData.rr,
                                "spo2" to sleepData.spo2,
                                "hrDip" to sleepData.hrDip,
                                "isNap" to sleepData.isNap
                            )
                        }
                        result.success(mapOf("sleepData" to sleepDataMap))
                    } else {
                        result.success(mapOf("error" to "No sleep data found"))
                    }
                }
            } else {
                println("BluetoothPlugin: Could not obtain sleepApi for get sleep data")
                result.success(mapOf("error" to "SDK not available"))
            }
        } catch (e: Exception) {
            println("BluetoothPlugin: Error in getSleepData: ${e.message}")
            e.printStackTrace()
            result.error("SLEEP_ERROR", "Error getting sleep data", e.message)
        }
    }

    private fun getWorkoutData(call: MethodCall, result: Result) {
        println("BluetoothPlugin: Get workout data command requested")
        try {
            val btMac = call.argument<String>("btMac") ?: connectedDevice ?: ""
            val startTs = call.argument<Long>("startTs") ?: 0L
            val endTs = call.argument<Long>("endTs") ?: System.currentTimeMillis()

            val sleepApi = ensureSleepApiRegistration()
            if (sleepApi != null) {
                println("BluetoothPlugin: Getting workout data for device: $btMac, startTs: $startTs, endTs: $endTs")
                sleepApi.getWorkoutData(btMac, startTs, endTs) { workoutDataResult ->
                    println("BluetoothPlugin: Workout data callback received: $workoutDataResult")
                    if (workoutDataResult != null) {
                        val (statistics, workoutDataList) = workoutDataResult
                        val workoutDataMap = workoutDataList.map { workoutData ->
                            mapOf(
                                "ts" to workoutData.ts,
                                "hr" to workoutData.hr,
                                "steps" to workoutData.steps
                            )
                        }
                        val statisticsMap = mapOf(
                            "avg" to statistics.avg,
                            "max" to statistics.max,
                            "min" to statistics.min
                        )
                        result.success(mapOf(
                            "statistics" to statisticsMap,
                            "workoutData" to workoutDataMap
                        ))
                    } else {
                        result.success(mapOf("error" to "No workout data found"))
                    }
                }
            } else {
                println("BluetoothPlugin: Could not obtain sleepApi for get workout data")
                result.success(mapOf("error" to "SDK not available"))
            }
        } catch (e: Exception) {
            println("BluetoothPlugin: Error in getWorkoutData: ${e.message}")
            e.printStackTrace()
            result.error("WORKOUT_ERROR", "Error getting workout data", e.message)
        }
    }

    private fun getStepsData(call: MethodCall, result: Result) {
        println("BluetoothPlugin: Get steps data command requested")
        try {
            val btMac = call.argument<String>("btMac") ?: connectedDevice ?: ""
            val startTs = call.argument<Long>("startTs") ?: 0L
            val endTs = call.argument<Long>("endTs") ?: System.currentTimeMillis()

            val sleepApi = ensureSleepApiRegistration()
            if (sleepApi != null) {
                println("BluetoothPlugin: Getting steps data for device: $btMac, startTs: $startTs, endTs: $endTs")
                sleepApi.getStepsList(btMac, startTs, endTs) { stepsDataList ->
                    println("BluetoothPlugin: Steps data callback received: $stepsDataList")
                    if (stepsDataList != null) {
                        val stepsDataMap = stepsDataList.map { intData ->
                            mapOf(
                                "ts" to intData.ts,
                                "value" to intData.value
                            )
                        }
                        result.success(mapOf("stepsData" to stepsDataMap))
                    } else {
                        result.success(mapOf("error" to "No steps data found"))
                    }
                }
            } else {
                println("BluetoothPlugin: Could not obtain sleepApi for get steps data")
                result.success(mapOf("error" to "SDK not available"))
            }
        } catch (e: Exception) {
            println("BluetoothPlugin: Error in getStepsData: ${e.message}")
            e.printStackTrace()
            result.error("STEPS_ERROR", "Error getting steps data", e.message)
        }
    }

    private fun setHealthMeasurementDuration(call: MethodCall, result: Result) {
        println("BluetoothPlugin: Set health measurement duration command requested")
        try {
            val duration = call.argument<Long>("duration") ?: 30L
            val settingsApi = ensureSettingsApiRegistration()
            if (settingsApi != null) {
                println("BluetoothPlugin: Setting health measurement duration to $duration seconds...")
                settingsApi.setHealthMeasurementDuration(duration) { resultCode ->
                    println("BluetoothPlugin: Health measurement duration set result: $resultCode")
                    if (resultCode == 0) {
                        println("BluetoothPlugin: Health measurement duration set successfully.")
                        result.success(true)
                    } else {
                        println("BluetoothPlugin: Health measurement duration set failed with code: $resultCode")
                        result.success(false)
                    }
                }
            } else {
                println("BluetoothPlugin: Could not obtain settingsApi for set health measurement duration")
                result.success(false)
            }
        } catch (e: Exception) {
            println("BluetoothPlugin: Error in setHealthMeasurementDuration: ${e.message}")
            e.printStackTrace()
            result.error("HEALTH_DURATION_ERROR", "Error setting health measurement duration", e.message)
        }
    }

    private fun getHealthMeasurementDuration(result: Result) {
        println("BluetoothPlugin: Get health measurement duration command requested")
        try {
            val settingsApi = ensureSettingsApiRegistration()
            if (settingsApi != null) {
                println("BluetoothPlugin: Getting health measurement duration...")
                settingsApi.getHealthMeasurementDuration { duration ->
                    println("BluetoothPlugin: Health measurement duration callback received: $duration")
                    result.success(duration)
                }
            } else {
                println("BluetoothPlugin: Could not obtain settingsApi for get health measurement duration")
                result.success(0) // Default to 0 if SDK not available
            }
        } catch (e: Exception) {
            println("BluetoothPlugin: Error in getHealthMeasurementDuration: ${e.message}")
            e.printStackTrace()
            result.error("HEALTH_DURATION_ERROR", "Error getting health measurement duration", e.message)
        }
    }

    private fun setPPGParams(call: MethodCall, result: Result) {
        println("BluetoothPlugin: Set PPG params command requested")
        try {
            val outputRawData = call.argument<Boolean>("outputRawData") ?: false
            val samplingRateCode = call.argument<Int>("samplingRateCode") ?: 3 // Default to 200sps

            val settingsApi = ensureSettingsApiRegistration()
            if (settingsApi != null) {
                println("BluetoothPlugin: Setting PPG params (outputRawData: $outputRawData, samplingRateCode: $samplingRateCode)...")
                settingsApi.setPPGParams(outputRawData, samplingRateCode) { resultCode ->
                    println("BluetoothPlugin: PPG params set result: $resultCode")
                    if (resultCode == 0) {
                        println("BluetoothPlugin: PPG params set successfully.")
                        result.success(true)
                    } else {
                        println("BluetoothPlugin: PPG params set failed with code: $resultCode")
                        result.success(false)
                    }
                }
            } else {
                println("BluetoothPlugin: Could not obtain settingsApi for set PPG params")
                result.success(false)
            }
        } catch (e: Exception) {
            println("BluetoothPlugin: Error in setPPGParams: ${e.message}")
            e.printStackTrace()
            result.error("PPG_PARAMS_ERROR", "Error setting PPG params", e.message)
        }
    }

    private fun getPPGParams(result: Result) {
        println("BluetoothPlugin: Get PPG params command requested")
        try {
            val settingsApi = ensureSettingsApiRegistration()
            if (settingsApi != null) {
                println("BluetoothPlugin: Getting PPG params...")
                settingsApi.getPPGParams { params ->
                    println("BluetoothPlugin: PPG params callback received: $params")
                    if (params != null) {
                        val (outputRawData, samplingRateCode) = params
                        result.success(mapOf(
                            "outputRawData" to outputRawData,
                            "samplingRateCode" to samplingRateCode
                        ))
                    } else {
                        result.success(mapOf("error" to "Could not retrieve PPG params"))
                    }
                }
            } else {
                println("BluetoothPlugin: Could not obtain settingsApi for get PPG params")
                result.success(mapOf("error" to "SDK not available"))
            }
        } catch (e: Exception) {
            println("BluetoothPlugin: Error in getPPGParams: ${e.message}")
            e.printStackTrace()
            result.error("PPG_PARAMS_ERROR", "Error getting PPG params", e.message)
        }
    }

    private fun getFingerTemperature(result: Result) {
        println("BluetoothPlugin: Get finger temperature command requested")
        try {
            val deviceApi = ensureSDKRegistration()
            if (deviceApi != null) {
                println("BluetoothPlugin: Calling deviceApi.getFingerTemperature()...")
                deviceApi.getFingerTemperature { temperature ->
                    println("BluetoothPlugin: Finger temperature callback received: $temperature")
                    if (temperature != null) {
                        result.success(temperature)
                    } else {
                        result.success(0.0f) // Default to 0.0 if not available
                    }
                }
            } else {
                println("BluetoothPlugin: Could not obtain deviceApi for get finger temperature")
                result.success(0.0f) // Default to 0.0 if SDK not available
            }
        } catch (e: Exception) {
            println("BluetoothPlugin: Error in getFingerTemperature: ${e.message}")
            e.printStackTrace()
            result.error("FINGER_TEMP_ERROR", "Error getting finger temperature", e.message)
        }
    }

    private fun syncTimestamp(result: Result) {
        println("BluetoothPlugin: Sync timestamp command requested")
        try {
            val deviceApi = ensureSDKRegistration()
            if (deviceApi != null) {
                println("BluetoothPlugin: Calling deviceApi.syncTimestamp()...")
                deviceApi.syncTimestamp { success ->
                    println("BluetoothPlugin: Timestamp sync callback received: $success")
                    if (success) {
                        println("BluetoothPlugin: Timestamp synced successfully.")
                        result.success(true)
                    } else {
                        println("BluetoothPlugin: Timestamp sync failed.")
                        result.success(false)
                    }
                }
            } else {
                println("BluetoothPlugin: Could not obtain deviceApi for sync timestamp")
                result.success(false)
            }
        } catch (e: Exception) {
            println("BluetoothPlugin: Error in syncTimestamp: ${e.message}")
            e.printStackTrace()
            result.error("TIMESTAMP_ERROR", "Error syncing timestamp", e.message)
        }
    }
} 