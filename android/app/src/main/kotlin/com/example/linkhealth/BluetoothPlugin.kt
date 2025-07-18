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
            "testSDK" -> testSDK(result)
            "startBackgroundService" -> startBackgroundService(call, result)
            "stopBackgroundService" -> stopBackgroundService(result)
            "isBackgroundServiceRunning" -> isBackgroundServiceRunning(result)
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

        if (Build.VERSION.SDK_INT >= 33) {
            // Android 13+ (API 33+): Need Bluetooth, location, and notification permissions
            val permissions = arrayOf(
                Manifest.permission.BLUETOOTH_SCAN,
                Manifest.permission.BLUETOOTH_CONNECT,
                Manifest.permission.ACCESS_FINE_LOCATION,
                Manifest.permission.POST_NOTIFICATIONS
            )

            val permissionsToRequest = mutableListOf<String>()
            for (permission in permissions) {
                if (ContextCompat.checkSelfPermission(context, permission) != PackageManager.PERMISSION_GRANTED) {
                    permissionsToRequest.add(permission)
                }
            }

            if (permissionsToRequest.isNotEmpty()) {
                // Request permissions through activity
                println("BluetoothPlugin: Requesting permissions (Android 13+): ${permissionsToRequest.joinToString()}")
                ActivityCompat.requestPermissions(
                    activity!!,
                    permissionsToRequest.toTypedArray(),
                    REQUEST_PERMISSIONS
                )
                result.success(false) // Will be updated when permissions are granted
            } else {
                println("BluetoothPlugin: All permissions already granted (Android 13+)")
                result.success(true)
            }
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            // Android 12 (API 31-32): Need Bluetooth and location permissions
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
                println("BluetoothPlugin: Requesting permissions (Android 12): ${permissionsToRequest.joinToString()}")
                ActivityCompat.requestPermissions(
                    activity!!,
                    permissionsToRequest.toTypedArray(),
                    REQUEST_PERMISSIONS
                )
                result.success(false) // Will be updated when permissions are granted
            } else {
                println("BluetoothPlugin: All permissions already granted (Android 12)")
                result.success(true)
            }
        } else {
            // For Android < 12, only location permission is needed
            val locationPermission = Manifest.permission.ACCESS_FINE_LOCATION
            if (ContextCompat.checkSelfPermission(context, locationPermission) != PackageManager.PERMISSION_GRANTED) {
                println("BluetoothPlugin: Requesting location permission (Android < 12)")
                ActivityCompat.requestPermissions(
                    activity!!,
                    arrayOf(locationPermission),
                    REQUEST_PERMISSIONS
                )
                result.success(false)
            } else {
                println("BluetoothPlugin: Location permission already granted (Android < 12)")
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

        if (Build.VERSION.SDK_INT >= 33) {
            // Android 13+ (API 33+): Need Bluetooth, location, and notification permissions
            val permissions = arrayOf(
                Manifest.permission.BLUETOOTH_SCAN,
                Manifest.permission.BLUETOOTH_CONNECT,
                Manifest.permission.ACCESS_FINE_LOCATION,
                Manifest.permission.POST_NOTIFICATIONS
            )

            val permissionsToRequest = mutableListOf<String>()
            for (permission in permissions) {
                if (ContextCompat.checkSelfPermission(context, permission) != PackageManager.PERMISSION_GRANTED) {
                    permissionsToRequest.add(permission)
                }
            }

            if (permissionsToRequest.isNotEmpty()) {
                // Request permissions through activity
                println("BluetoothPlugin: Force requesting permissions (Android 13+): ${permissionsToRequest.joinToString()}")
                ActivityCompat.requestPermissions(
                    activity!!,
                    permissionsToRequest.toTypedArray(),
                    REQUEST_PERMISSIONS
                )
                result.success(false) // Will be updated when permissions are granted
            } else {
                println("BluetoothPlugin: All permissions already granted (Android 13+)")
                result.success(true)
            }
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            // Android 12 (API 31-32): Need Bluetooth and location permissions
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
                println("BluetoothPlugin: Force requesting permissions (Android 12): ${permissionsToRequest.joinToString()}")
                ActivityCompat.requestPermissions(
                    activity!!,
                    permissionsToRequest.toTypedArray(),
                    REQUEST_PERMISSIONS
                )
                result.success(false) // Will be updated when permissions are granted
            } else {
                println("BluetoothPlugin: All permissions already granted (Android 12)")
                result.success(true)
            }
        } else {
            // For Android < 12, only location permission is needed
            val locationPermission = Manifest.permission.ACCESS_FINE_LOCATION
            if (ContextCompat.checkSelfPermission(context, locationPermission) != PackageManager.PERMISSION_GRANTED) {
                println("BluetoothPlugin: Force requesting location permission (Android < 12)")
                ActivityCompat.requestPermissions(
                    activity!!,
                    arrayOf(locationPermission),
                    REQUEST_PERMISSIONS
                )
                result.success(false)
            } else {
                println("BluetoothPlugin: Location permission already granted (Android < 12)")
                result.success(true)
            }
        }
    }

    private fun hasRequiredPermissions(): Boolean {
        return if (Build.VERSION.SDK_INT >= 33) {
            // Android 13+ (API 33+): Need Bluetooth, location, and notification permissions
            val permissions = arrayOf(
                Manifest.permission.BLUETOOTH_SCAN,
                Manifest.permission.BLUETOOTH_CONNECT,
                Manifest.permission.ACCESS_FINE_LOCATION,
                Manifest.permission.POST_NOTIFICATIONS
            )
            permissions.all { permission ->
                ContextCompat.checkSelfPermission(context, permission) == PackageManager.PERMISSION_GRANTED
            }
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            // Android 12 (API 31-32): Need Bluetooth and location permissions
            val permissions = arrayOf(
                Manifest.permission.BLUETOOTH_SCAN,
                Manifest.permission.BLUETOOTH_CONNECT,
                Manifest.permission.ACCESS_FINE_LOCATION
            )
            permissions.all { permission ->
                ContextCompat.checkSelfPermission(context, permission) == PackageManager.PERMISSION_GRANTED
            }
        } else {
            // For Android < 12, only location permission is needed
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
            
            // Check if background service is running and stop it first
            if (BluetoothBackgroundService.isRunning()) {
                println("BluetoothPlugin: Background service is running, stopping it before connecting")
                val intent = Intent(context, BluetoothBackgroundService::class.java).apply {
                    action = BluetoothBackgroundService.ACTION_STOP_SERVICE
                }
                context.stopService(intent)
                
                // Wait a bit for the service to stop
                Thread.sleep(1000)
            }
            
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

    // Custom GATT callback that extends the SDK's base class
    private val gattCallback by lazy {
        object : NexRingBluetoothGattCallback(NexRingManager.get()) {
            override fun onConnectionStateChange(gatt: BluetoothGatt, status: Int, newState: Int) {
                println("BluetoothPlugin: Connection state changed - status: $status, newState: $newState")
                
                mainHandler.post {
                    when (newState) {
                        BluetoothProfile.STATE_CONNECTED -> {
                            println("BluetoothPlugin: Connected to GATT server")
                            connectedDevice = gatt.device.address
                            sendConnectionState("connected")
                            
                            // Request MTU negotiation before service discovery
                            println("BluetoothPlugin: Requesting MTU negotiation...")
                            gatt.requestMtu(512)
                        }
                        BluetoothProfile.STATE_DISCONNECTED -> {
                            println("BluetoothPlugin: Disconnected from GATT server")
                            sendConnectionState("disconnected")
                            connectedDevice = null
                            disconnectGatt()
                        }
                        BluetoothProfile.STATE_CONNECTING -> {
                            sendConnectionState("connecting")
                        }
                        BluetoothProfile.STATE_DISCONNECTING -> {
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
                                
                                // Wait a bit for the SDK to initialize
                                Handler(Looper.getMainLooper()).postDelayed({
                                    try {
                                        val deviceApi = NexRingManager.get().deviceApi()
                                        println("BluetoothPlugin: Device API obtained successfully after manual setup")
                                        
                                        // Test the connection with a simple API call
                                        deviceApi.getBatteryInfo { batteryInfo ->
                                            println("BluetoothPlugin: Initial battery info callback received: $batteryInfo")
                                            if (batteryInfo != null) {
                                                println("BluetoothPlugin: Battery level: ${batteryInfo.level}, voltage: ${batteryInfo.voltage}")
                                            } else {
                                                println("BluetoothPlugin: Battery info is null")
                                            }
                                        }
                                    } catch (e: Exception) {
                                        println("BluetoothPlugin: Error getting device API after manual setup: ${e.message}")
                                        e.printStackTrace()
                                    }
                                }, 2000) // 2 second delay
                                
                            } catch (e: Exception) {
                                println("BluetoothPlugin: Error in manual SDK setup: ${e.message}")
                                e.printStackTrace()
                            }
                        } else {
                            println("BluetoothPlugin: Warning - NexRing service found but no matching characteristics")
                        }
                    } else {
                        println("BluetoothPlugin: Warning - Expected NexRing service not found")
                        println("BluetoothPlugin: Available services: ${gatt.services.map { it.uuid }}")
                    }
                } else {
                    println("BluetoothPlugin: Service discovery failed with status: $status")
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

                println("BluetoothPlugin: Device API obtained, checking bind state first...")
                
                // First check if device is already bound
                println("BluetoothPlugin: About to call getBindState...")
                
                // Add timeout for bind state check
                val bindStateTimeout = Handler(Looper.getMainLooper())
                val bindStateTimeoutRunnable = Runnable {
                    println("BluetoothPlugin: Bind state check timeout, proceeding with bind attempt...")
                    // Timeout occurred, try to bind anyway
                    deviceApi.bind { bindResult ->
                        println("BluetoothPlugin: Bind callback result: $bindResult")
                        when (bindResult) {
                            0 -> {
                                println("BluetoothPlugin: Bind successful (0), getting device info...")
                                // Delay before getting info
                                Handler(Looper.getMainLooper()).postDelayed({
                                    getDeviceInfoDirectly(deviceApi, result)
                                }, 2000) // 2 second delay after bind
                            }
                            -1 -> {
                                println("BluetoothPlugin: Bind failed with result -1 (likely device not ready or wrong service)")
                                // Try to get device info without binding as fallback
                                Handler(Looper.getMainLooper()).postDelayed({
                                    getDeviceInfoDirectly(deviceApi, result)
                                }, 1000) // 1 second delay
                            }
                            else -> {
                                println("BluetoothPlugin: Bind failed with unknown result $bindResult, trying to get device info without bind...")
                                // Try to get device info without binding as fallback
                                Handler(Looper.getMainLooper()).postDelayed({
                                    getDeviceInfoDirectly(deviceApi, result)
                                }, 1000) // 1 second delay
                            }
                        }
                    }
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
                                deviceApi.bind { bindResult ->
                                    println("BluetoothPlugin: Bind callback result: $bindResult")
                                    if (bindResult == 0) {
                                        println("BluetoothPlugin: Bind successful, getting device info...")
                                        // Delay before getting info
                                        Handler(Looper.getMainLooper()).postDelayed({
                                            getDeviceInfoDirectly(deviceApi, result)
                                        }, 2000) // 2 second delay after bind
                                    } else {
                                        println("BluetoothPlugin: Bind failed with result $bindResult, trying to get device info without bind...")
                                        // Try to get device info without binding as fallback
                                        Handler(Looper.getMainLooper()).postDelayed({
                                            getDeviceInfoDirectly(deviceApi, result)
                                        }, 1000) // 1 second delay
                                    }
                                }
                            }
                        }
                    }
                    println("BluetoothPlugin: getBindState call completed")
                } catch (e: Exception) {
                    println("BluetoothPlugin: Error calling getBindState: ${e.message}")
                    e.printStackTrace()
                    // Cancel timeout and proceed with bind attempt
                    bindStateTimeout.removeCallbacks(bindStateTimeoutRunnable)
                    bindStateTimeoutRunnable.run()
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
                    deviceApi.bind { bindResult ->
                        println("BluetoothPlugin: Bind callback result: $bindResult")
                        when (bindResult) {
                            0 -> {
                                println("BluetoothPlugin: Bind successful (0), getting device info...")
                                // Delay before getting info
                                Handler(Looper.getMainLooper()).postDelayed({
                                    getDeviceInfoDirectly(deviceApi, result)
                                }, 2000) // 2 second delay after bind
                            }
                            -1 -> {
                                println("BluetoothPlugin: Bind failed with result -1 (likely device not ready or wrong service)")
                                // Try to get device info without binding as fallback
                                Handler(Looper.getMainLooper()).postDelayed({
                                    getDeviceInfoDirectly(deviceApi, result)
                                }, 1000) // 1 second delay
                            }
                            else -> {
                                println("BluetoothPlugin: Bind failed with unknown result $bindResult, trying to get device info without bind...")
                                // Try to get device info without binding as fallback
                                Handler(Looper.getMainLooper()).postDelayed({
                                    getDeviceInfoDirectly(deviceApi, result)
                                }, 1000) // 1 second delay
                            }
                        }
                    }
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
                                // Device is not bound, try to bind first with retry mechanism
                                attemptBindWithRetry(deviceApi, result, 3) // Retry up to 3 times
                            }
                        }
                    }
                    println("BluetoothPlugin: getBindState call completed")
                } catch (e: Exception) {
                    println("BluetoothPlugin: Error calling getBindState: ${e.message}")
                    e.printStackTrace()
                    // Cancel timeout and proceed with bind attempt
                    bindStateTimeout.removeCallbacks(bindStateTimeoutRunnable)
                    bindStateTimeoutRunnable.run()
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
                        "firmwareVersion" to (deviceInfo.firmwareVersion ?: "Unknown"),
                        "deviceSize" to (deviceInfo.productSize ?: -1),
                        "deviceColor" to (deviceInfo.productColor ?: -1),
                        "chargingMode" to (deviceInfo.chargingMode ?: -1)
                    )
                        println("BluetoothPlugin: Sending deviceData to Flutter (battery timeout): $deviceData")
                        result.success(deviceData)
                    }
                }
            }
            
            deviceApi.getBatteryInfo { batteryInfo ->
                println("BluetoothPlugin: Battery info callback received: $batteryInfo")
                // Cancel timeout since we got battery info
                batteryTimeout.removeCallbacks(batteryTimeoutRunnable)
                
                if (!resultSubmitted) {
                    deviceApi.getDeviceInfo { deviceInfo ->
                        println("BluetoothPlugin: Device info callback received: $deviceInfo")
                        if (!resultSubmitted) {
                            resultSubmitted = true
                                                val deviceData = mapOf(
                        "id" to connectedDevice,
                        "battery" to (batteryInfo.level ?: -1),
                        "batteryState" to (batteryInfo.state ?: -1),
                        "firmwareVersion" to (deviceInfo.firmwareVersion ?: "Unknown"),
                        "deviceSize" to (deviceInfo.productSize ?: -1),
                        "deviceColor" to (deviceInfo.productColor ?: -1),
                        "chargingMode" to (deviceInfo.chargingMode ?: -1)
                    )
                            println("BluetoothPlugin: Sending deviceData to Flutter: $deviceData")
                            result.success(deviceData)
                        }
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

    private fun attemptBindWithRetry(deviceApi: DeviceApi, result: Result, retryCount: Int) {
        println("BluetoothPlugin: Attempting bind (attempt ${4 - retryCount}/3)")
        
        deviceApi.bind { bindResult ->
            println("BluetoothPlugin: Bind callback result: $bindResult")
            when (bindResult) {
                0 -> {
                    println("BluetoothPlugin: Bind successful (0), getting device info...")
                    // Delay before getting info
                    Handler(Looper.getMainLooper()).postDelayed({
                        getDeviceInfoDirectly(deviceApi, result)
                    }, 2000) // 2 second delay after bind
                }
                -1 -> {
                    if (retryCount > 1) {
                        println("BluetoothPlugin: Bind failed with result -1, retrying in 2 seconds...")
                        // Wait 2 seconds before retrying
                        Handler(Looper.getMainLooper()).postDelayed({
                            attemptBindWithRetry(deviceApi, result, retryCount - 1)
                        }, 2000)
                    } else {
                        println("BluetoothPlugin: Bind failed after all retries, trying to get device info without bind...")
                        // Try to get device info without binding as fallback
                        Handler(Looper.getMainLooper()).postDelayed({
                            getDeviceInfoDirectly(deviceApi, result)
                        }, 1000) // 1 second delay
                    }
                }
                else -> {
                    println("BluetoothPlugin: Bind failed with unknown result $bindResult, trying to get device info without bind...")
                    // Try to get device info without binding as fallback
                    Handler(Looper.getMainLooper()).postDelayed({
                        getDeviceInfoDirectly(deviceApi, result)
                    }, 1000) // 1 second delay
                }
            }
        }
    }

    private fun ensureSDKRegistration(): DeviceApi? {
        try {
            // First check if the SDK is initialized
            val manager = NexRingManager.get()
            
            if (!manager.isRingServiceRegistered()) {
                println("BluetoothPlugin: Ring service not registered, attempting to register...")
                try {
                    manager.registerRingService()
                    println("BluetoothPlugin: Ring service registered successfully.")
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
    
    // Background Service Methods
    private fun startBackgroundService(call: MethodCall, result: Result) {
        try {
            val deviceId = call.argument<String>("deviceId")
            val deviceName = call.argument<String>("deviceName")
            
            if (deviceId == null) {
                result.error("INVALID_ARGUMENT", "Device ID is required", null)
                return
            }
            
            println("BluetoothPlugin: Starting background service for device: $deviceId")
            
            val intent = Intent(context, BluetoothBackgroundService::class.java).apply {
                action = BluetoothBackgroundService.ACTION_START_SERVICE
                putExtra(BluetoothBackgroundService.EXTRA_DEVICE_ID, deviceId)
                putExtra(BluetoothBackgroundService.EXTRA_DEVICE_NAME, deviceName)
            }
            
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
            
            result.success(true)
        } catch (e: Exception) {
            println("BluetoothPlugin: Error starting background service: ${e.message}")
            result.error("SERVICE_START_ERROR", "Failed to start background service", e.message)
        }
    }
    
    private fun stopBackgroundService(result: Result) {
        try {
            println("BluetoothPlugin: Stopping background service")
            
            val intent = Intent(context, BluetoothBackgroundService::class.java).apply {
                action = BluetoothBackgroundService.ACTION_STOP_SERVICE
            }
            
            context.stopService(intent)
            result.success(true)
        } catch (e: Exception) {
            println("BluetoothPlugin: Error stopping background service: ${e.message}")
            result.error("SERVICE_STOP_ERROR", "Failed to stop background service", e.message)
        }
    }
    
    private fun isBackgroundServiceRunning(result: Result) {
        try {
            val isRunning = BluetoothBackgroundService.isRunning()
            println("BluetoothPlugin: Background service running: $isRunning")
            result.success(isRunning)
        } catch (e: Exception) {
            println("BluetoothPlugin: Error checking background service status: ${e.message}")
            result.error("SERVICE_CHECK_ERROR", "Failed to check background service status", e.message)
        }
    }
} 