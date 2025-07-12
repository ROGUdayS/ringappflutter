package com.example.linkhealth

import android.Manifest
import android.app.Activity
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothGatt
import android.bluetooth.BluetoothGattCallback
import android.bluetooth.BluetoothGattCharacteristic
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
        
        // NexRing service UUIDs (these might need to be updated based on actual device)
        private val NEXRING_SERVICE_UUID = UUID.fromString("0000fff0-0000-1000-8000-00805f9b34fb")
        private val NEXRING_CHARACTERISTIC_UUID = UUID.fromString("0000fff1-0000-1000-8000-00805f9b34fb")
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
            
            // Send connecting state
            sendConnectionState("connecting")
            
            // Get the Bluetooth device
            val device = bluetoothAdapter?.getRemoteDevice(deviceId)
            if (device == null) {
                sendConnectionState("disconnected")
                result.error("DEVICE_NOT_FOUND", "Device not found", null)
                return
            }

            // Connect to the device
            bluetoothGatt = device.connectGatt(context, false, gattCallback)
            
            result.success(true)
        } catch (e: Exception) {
            println("BluetoothPlugin: Error in connect: ${e.message}")
            sendConnectionState("disconnected")
            result.error("CONNECTION_ERROR", "Failed to connect", e.message)
        }
    }

    private val gattCallback = object : BluetoothGattCallback() {
        override fun onConnectionStateChange(gatt: BluetoothGatt, status: Int, newState: Int) {
            println("BluetoothPlugin: Connection state changed - status: $status, newState: $newState")
            
            mainHandler.post {
                when (newState) {
                    BluetoothProfile.STATE_CONNECTED -> {
                        println("BluetoothPlugin: Connected to GATT server")
                        connectedDevice = gatt.device.address
                        sendConnectionState("connected")
                        
                        // Discover services
                        gatt.discoverServices()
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
        }

        override fun onServicesDiscovered(gatt: BluetoothGatt, status: Int) {
            println("BluetoothPlugin: Services discovered - status: $status")
            
            if (status == BluetoothGatt.GATT_SUCCESS) {
                // Services discovered successfully
                // You can now interact with the device using NexRing SDK
                try {
                    // For now, we'll store basic device info without using DeviceInfo class
                    // This can be enhanced later when we understand the SDK better
                    println("BluetoothPlugin: Device connected successfully")
                    
                } catch (e: Exception) {
                    println("BluetoothPlugin: Error handling device connection: ${e.message}")
                }
            }
        }

        override fun onCharacteristicRead(gatt: BluetoothGatt, characteristic: BluetoothGattCharacteristic, status: Int) {
            // Handle characteristic read
        }

        override fun onCharacteristicWrite(gatt: BluetoothGatt, characteristic: BluetoothGattCharacteristic, status: Int) {
            // Handle characteristic write
        }

        override fun onCharacteristicChanged(gatt: BluetoothGatt, characteristic: BluetoothGattCharacteristic) {
            // Handle characteristic changes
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
        bluetoothGatt?.let { gatt ->
            gatt.disconnect()
            gatt.close()
            bluetoothGatt = null
        }
    }

    private fun getConnectedDevice(result: Result) {
        if (connectedDevice != null) {
            val deviceInfo = mapOf(
                "id" to connectedDevice,
                "name" to "Connected Device", // We'll get this from the GATT connection
                "battery" to 85 // Default battery level for now
            )
            result.success(deviceInfo)
        } else {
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
} 