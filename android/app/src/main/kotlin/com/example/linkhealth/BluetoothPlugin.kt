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

class BluetoothPlugin : FlutterPlugin, MethodCallHandler, PluginRegistry.ActivityResultListener, ActivityAware, OnPPGReadingsListener {
    private lateinit var context: Context
    private lateinit var methodChannel: MethodChannel
    private lateinit var stateChannel: EventChannel
    private lateinit var scanChannel: EventChannel
    private lateinit var connectionChannel: EventChannel
    private lateinit var nexringEventsChannel: EventChannel

    private var bluetoothAdapter: BluetoothAdapter? = null
    private var bluetoothLeScanner: BluetoothLeScanner? = null
    private var isScanning = false
    private var connectedDevice: String? = null
    private var bluetoothGatt: BluetoothGatt? = null
    private var workoutStartTimestamp: Long? = null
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

    // Protection against multiple simultaneous calls
    private var isGettingTemperature = false
    private var isMeasuringSpO2 = false
    private var isMeasuringHeartRate = false
    
    // PPG measurement result callbacks
    private var pendingSpO2Result: Result? = null
    private var pendingHeartRateResult: Result? = null
    private var spo2TimeoutRunnable: Runnable? = null
    private var heartRateTimeoutRunnable: Runnable? = null
    
    // Device generation/model cache for PPG API selection
    private var cachedDeviceGeneration: Int? = null
    private var cachedProductModel: Byte? = null
    
    // Enhanced PPG data accumulation for heart rate
    private val heartRatePPGBuffer = mutableListOf<Int>()
    private var heartRateDataStartTime: Long = 0

    // Event channel streams
    private var stateEventSink: EventChannel.EventSink? = null
    private var scanEventSink: EventChannel.EventSink? = null
    private var connectionEventSink: EventChannel.EventSink? = null
    private var nexringEventsEventSink: EventChannel.EventSink? = null
    
    // OEM Authentication Manager
    private lateinit var oemAuthenticationManager: OemAuthenticationManager
    
    // Auto-reconnection properties
    private var isAutoReconnecting = false
    private var autoReconnectAttempts = 0
    private val maxReconnectAttempts = 5
    private var reconnectDelay = 2000L // Start with 2 seconds
    private var reconnectHandler: Handler? = null
    private var reconnectRunnable: Runnable? = null
    private var lastConnectedDevice: String? = null
    private var retrieveDataInProgress = false
    private var hasRepliedToSync = false
    
    // Sync operation lock to prevent multiple simultaneous syncs
    private var isSyncOperationInProgress = false
    private var currentSyncResult: Result? = null

    // Health measurement interval properties
    private var currentMeasurementInterval: Long = 600 // Default 10 minutes in seconds

    companion object {
        private const val METHOD_CHANNEL = "bluetooth_service"
        private const val STATE_CHANNEL = "bluetooth_state"
        private const val SCAN_CHANNEL = "bluetooth_scan"
        private const val CONNECTION_CHANNEL = "bluetooth_connection"
        private const val NEXRING_EVENTS_CHANNEL = "nexring_events"
        
        private const val REQUEST_ENABLE_BT = 1
        private const val REQUEST_PERMISSIONS = 2
        
        // Sync state constants
        private const val LOAD_DATA_STATE_START = 0
        private const val LOAD_DATA_STATE_PROGRESSING = 1
        private const val LOAD_DATA_STATE_COMPLETED = 2
        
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
        
        // Initialize OEM Authentication Manager
        oemAuthenticationManager = OemAuthenticationManager()
        oemAuthenticationManager.setListener(object : OemAuthenticationManager.OemAuthenticationListener {
            override fun onAuthenticationSuccess() {
                Log.i("BluetoothPlugin", "OEM authentication successful")
                // Proceed with timestamp sync after successful authentication
                performTimestampSyncAfterAuthentication()
            }
            
            override fun onAuthenticationFailed(errorCode: Int, errorMessage: String) {
                Log.e("BluetoothPlugin", "OEM authentication failed: $errorMessage")
                // Handle authentication failure
                handleOemAuthenticationFailure(errorCode, errorMessage)
            }
            
            override fun onAuthenticationNotRequired() {
                Log.i("BluetoothPlugin", "OEM authentication not required")
                // Complete device setup without authentication
                completeDeviceSetupWithoutAuthentication()
            }
            
            override fun onAuthenticationProgress(step: Int, message: String) {
                Log.d("BluetoothPlugin", "OEM authentication progress - Step $step: $message")
                // Send progress updates to Flutter if needed
                sendOemAuthenticationProgress(step, message)
            }
        })
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        methodChannel.setMethodCallHandler(null)
        stateChannel.setStreamHandler(null)
        scanChannel.setStreamHandler(null)
        connectionChannel.setStreamHandler(null)
        nexringEventsChannel.setStreamHandler(null)
        
        // Clean up Bluetooth connections
        disconnectGatt()
    }
    
    // MARK: - OEM Authentication Helper Methods
    
    /**
     * Perform timestamp sync after successful OEM authentication or when authentication is not required
     */
    private fun performTimestampSyncAfterAuthentication() {
        try {
            Log.i("BluetoothPlugin", "Performing timestamp sync after authentication...")
            val currentTimestamp = System.currentTimeMillis()
            
            NexRingManager.get().settingsApi().timestampSync(currentTimestamp) { syncResult ->
                if (syncResult == 0) {
                    Log.i("BluetoothPlugin", "Timestamp sync successful after authentication")
                    // Continue with device setup after successful timestamp sync
                    completeDeviceSetupAfterAuthentication()
                } else {
                    Log.w("BluetoothPlugin", "Timestamp sync failed after authentication: $syncResult")
                    // Still continue with device setup as authentication was successful
                    completeDeviceSetupAfterAuthentication()
                }
            }
        } catch (e: Exception) {
            Log.e("BluetoothPlugin", "Error during timestamp sync after authentication: ${e.message}")
            // Still continue with device setup as authentication was successful
            completeDeviceSetupAfterAuthentication()
        }
    }
    
    /**
     * Complete device setup after successful OEM authentication and timestamp sync
     */
    private fun completeDeviceSetupAfterAuthentication() {
        try {
            Log.i("BluetoothPlugin", "Completing device setup after authentication...")
            
            // Get device API
            val deviceApi = NexRingManager.get().deviceApi()
            Log.i("BluetoothPlugin", "Device API obtained successfully after authentication")
            
            // Send connected state after successful SDK setup
            Log.i("BluetoothPlugin", "SDK setup complete, sending connected state")
            sendConnectionState("connected")
            
            // Note: PPG listener is already set up in the class implementation
            Log.i("BluetoothPlugin", "PPG readings listener already set up in class")
            
            // Trigger app launch workflow after SDK is ready (equivalent to onBleReady)
            triggerAppLaunchWorkflow()
            
            // Device is now ready for use
            sendDeviceReadyEvent()
            
        } catch (e: Exception) {
            Log.e("BluetoothPlugin", "Error during device setup after authentication: ${e.message}")
            e.printStackTrace()
        }
    }
    
    /**
     * Complete device setup when OEM authentication is not required
     */
    private fun completeDeviceSetupWithoutAuthentication() {
        try {
            Log.i("BluetoothPlugin", "Completing device setup without authentication...")
            
            // Get device API
            val deviceApi = NexRingManager.get().deviceApi()
            Log.i("BluetoothPlugin", "Device API obtained successfully without authentication")
            
            // Send connected state after successful SDK setup
            Log.i("BluetoothPlugin", "SDK setup complete, sending connected state")
            sendConnectionState("connected")
            
            // Note: PPG listener is already set up in the class implementation
            Log.i("BluetoothPlugin", "PPG readings listener already set up in class")
            
            // Trigger app launch workflow after SDK is ready (equivalent to onBleReady)
            triggerAppLaunchWorkflow()
            
            // Device is now ready for use
            sendDeviceReadyEvent()
            
        } catch (e: Exception) {
            Log.e("BluetoothPlugin", "Error during device setup without authentication: ${e.message}")
            e.printStackTrace()
        }
    }
    
    /**
     * Handle OEM authentication failure
     */
    private fun handleOemAuthenticationFailure(errorCode: Int, errorMessage: String) {
        Log.e("BluetoothPlugin", "OEM authentication failed - Code: $errorCode, Message: $errorMessage")
        
        // Send authentication failure event to Flutter on main thread
        mainHandler.post {
            try {
                val failureData = mapOf(
                    "errorCode" to errorCode,
                    "errorMessage" to errorMessage,
                    "timestamp" to System.currentTimeMillis()
                )
                
                nexringEventsEventSink?.success(mapOf(
                    "type" to "oem_authentication_failed",
                    "data" to failureData
                ))
            } catch (e: Exception) {
                Log.e("BluetoothPlugin", "Error sending OEM authentication failure event: ${e.message}")
            }
        }
        
        // Optionally disconnect the device if authentication fails
        // disconnectGatt()
    }
    
    /**
     * Send OEM authentication progress updates to Flutter
     */
    private fun sendOemAuthenticationProgress(step: Int, message: String) {
        // Ensure we're on the main thread when sending events to Flutter
        mainHandler.post {
            try {
                val progressData = mapOf(
                    "step" to step,
                    "message" to message,
                    "stepDescription" to oemAuthenticationManager.getStepDescription(step),
                    "timestamp" to System.currentTimeMillis()
                )
                
                nexringEventsEventSink?.success(mapOf(
                    "type" to "oem_authentication_progress",
                    "data" to progressData
                ))
            } catch (e: Exception) {
                Log.e("BluetoothPlugin", "Error sending OEM authentication progress: ${e.message}")
            }
        }
    }
    
    /**
     * Send device ready event to Flutter
     */
    private fun sendDeviceReadyEvent() {
        Log.i("BluetoothPlugin", "Device is ready for use")
        
        // Ensure we're on the main thread when sending events to Flutter
        mainHandler.post {
            try {
                nexringEventsEventSink?.success(mapOf(
                    "type" to "device_ready",
                    "data" to mapOf(
                        "timestamp" to System.currentTimeMillis(),
                        "authenticated" to oemAuthenticationManager.isAuthenticated()
                    )
                ))
            } catch (e: Exception) {
                Log.e("BluetoothPlugin", "Error sending device ready event: ${e.message}")
            }
        }
    }
    
    /**
     * Manually check OEM authentication status for debugging
     */
    fun checkOemAuthenticationStatusManually() {
        try {
            Log.i("BluetoothPlugin", "=== OEM AUTHENTICATION STATUS CHECK ===")
            Log.i("BluetoothPlugin", "Checking if NexRingManager is available...")
            
            if (NexRingManager.get() == null) {
                Log.e("BluetoothPlugin", "❌ NexRingManager is NULL - SDK not initialized!")
                return
            }
            
            Log.i("BluetoothPlugin", "✅ NexRingManager is available")
            Log.i("BluetoothPlugin", "Checking if SecurityApi is available...")
            
            val securityApi = NexRingManager.get().securityApi()
            if (securityApi == null) {
                Log.e("BluetoothPlugin", "❌ SecurityApi is NULL - cannot check OEM status!")
                return
            }
            
            Log.i("BluetoothPlugin", "✅ SecurityApi is available")
            Log.i("BluetoothPlugin", "Calling checkOemAuthenticationStatus...")
            
            // Set a timeout for the OEM status check
            val timeoutHandler = Handler(Looper.getMainLooper())
            val timeoutRunnable = Runnable {
                Log.e("BluetoothPlugin", "❌ OEM authentication status check TIMEOUT - no response from SDK!")
                mainHandler.post {
                    try {
                        nexringEventsEventSink?.success(mapOf(
                            "type" to "oem_authentication_status_timeout",
                            "data" to mapOf(
                                "message" to "OEM authentication status check timed out - SDK not responding",
                                "timestamp" to System.currentTimeMillis()
                            )
                        ))
                    } catch (e: Exception) {
                        Log.e("BluetoothPlugin", "Error sending OEM timeout event: ${e.message}")
                    }
                }
            }
            
            // Set 10 second timeout
            timeoutHandler.postDelayed(timeoutRunnable, 10000)
            
            securityApi.checkOemAuthenticationStatus { isEnabled ->
                // Cancel timeout since we got a response
                timeoutHandler.removeCallbacks(timeoutRunnable)
                
                Log.i("BluetoothPlugin", "=== OEM AUTHENTICATION STATUS RESULT ===")
                Log.i("BluetoothPlugin", "SDK Response: isEnabled = $isEnabled")
                
                if (isEnabled) {
                    Log.w("BluetoothPlugin", "⚠️ OEM authentication IS REQUIRED on this device!")
                    Log.w("BluetoothPlugin", "⚠️ Core measurement functionalities may not work without authentication!")
                    Log.w("BluetoothPlugin", "⚠️ Device will be in restricted mode until authenticated!")
                    
                    // Send warning to Flutter
                    mainHandler.post {
                        try {
                            nexringEventsEventSink?.success(mapOf(
                                "type" to "oem_authentication_required",
                                "data" to mapOf(
                                    "message" to "OEM authentication is required on this device",
                                    "isRequired" to true,
                                    "timestamp" to System.currentTimeMillis()
                                )
                            ))
                        } catch (e: Exception) {
                            Log.e("BluetoothPlugin", "Error sending OEM authentication required event: ${e.message}")
                        }
                    }
                } else {
                    Log.i("BluetoothPlugin", "✅ OEM authentication is NOT required on this device")
                    Log.i("BluetoothPlugin", "✅ Device should work normally without authentication")
                    
                    // Send success to Flutter
                    mainHandler.post {
                        try {
                            nexringEventsEventSink?.success(mapOf(
                                "type" to "oem_authentication_not_required",
                                "data" to mapOf(
                                    "message" to "OEM authentication is not required on this device",
                                    "isRequired" to false,
                                    "timestamp" to System.currentTimeMillis()
                                )
                            ))
                        } catch (e: Exception) {
                            Log.e("BluetoothPlugin", "Error sending OEM not required event: ${e.message}")
                        }
                    }
                }
                
                Log.i("BluetoothPlugin", "=== OEM STATUS CHECK COMPLETED ===")
            }
            
        } catch (e: Exception) {
            Log.e("BluetoothPlugin", "❌ EXCEPTION during OEM authentication status check: ${e.message}")
            e.printStackTrace()
            
            // Send error to Flutter
            mainHandler.post {
                try {
                    nexringEventsEventSink?.success(mapOf(
                        "type" to "oem_authentication_status_error",
                        "data" to mapOf(
                            "message" to "Exception during OEM status check: ${e.message}",
                            "error" to e.message,
                            "timestamp" to System.currentTimeMillis()
                        )
                    ))
                } catch (e2: Exception) {
                    Log.e("BluetoothPlugin", "Error sending OEM error event: ${e2.message}")
                }
            }
        }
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

        nexringEventsChannel = EventChannel(messenger, NEXRING_EVENTS_CHANNEL)
        nexringEventsChannel.setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                nexringEventsEventSink = events
                println("BluetoothPlugin: NexRing events channel listener attached")
            }

            override fun onCancel(arguments: Any?) {
                nexringEventsEventSink = null
                println("BluetoothPlugin: NexRing events channel listener cancelled")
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
            "startHealthMonitoring" -> startHealthMonitoring(result)
            "stopHealthMonitoring" -> stopHealthMonitoring(result)
            "getDeviceCapabilities" -> getDeviceCapabilities(result)
            "getBatteryInfo" -> getBatteryInfo(result)
            "requestBatteryStatus" -> requestBatteryStatus(result)
            "resetMeasurementFlags" -> resetMeasurementFlags(result)
            "startWorkoutMode" -> startWorkoutMode(call, result)
            "endWorkoutMode" -> endWorkoutMode(result)
            "forceEndWorkoutMode" -> forceEndWorkoutMode(result)
            "getWorkoutData" -> getWorkoutData(call, result)
            "syncWorkoutData" -> syncWorkoutData(result)
            "syncAllDataFromDevice" -> {
                println("BluetoothPlugin: syncAllDataFromDevice method called")
                syncAllDataFromDevice(result)
            }
            "timestampSync" -> {
                println("BluetoothPlugin: timestampSync method called")
                timestampSync(result)
            }
            "setupAutomaticDataSync" -> {
                println("BluetoothPlugin: setupAutomaticDataSync method called")
                setupAutomaticDataSync(result)
            }
            "setAutoReconnection" -> setAutoReconnection(call, result)
            "getHealthMeasurementDuration" -> getHealthMeasurementDuration(result)
            "setHealthMeasurementDuration" -> setHealthMeasurementDuration(call.arguments as Int, result)
            "getSpOMeasurementParam" -> getSpoMeasurementParam(result)
            "setSpOMeasurementParam" -> setSpoMeasurementParam(call, result)
            "getHeartRateHistory" -> getHeartRateHistory(call, result)
            "getTemperatureHistory" -> getTemperatureHistory(call, result)
            "measureBloodGlucose" -> measureBloodGlucose(result) // legacy one-shot (demo)
            "startBloodGlucosePPG" -> startBloodGlucosePPG(result)
            "endBloodGlucosePPG" -> endBloodGlucosePPG(result)
            "getDeviceSN" -> getDeviceSN(result)
            "checkOemAuthenticationStatus" -> {
                checkOemAuthenticationStatusManually()
                result.success("OEM authentication status check initiated")
            }
            "getOemAuthenticationStatus" -> {
                val status = mapOf(
                    "isAuthenticated" to oemAuthenticationManager.isAuthenticated(),
                    "isAuthenticationInProgress" to oemAuthenticationManager.isAuthenticationInProgress(),
                    "currentStep" to oemAuthenticationManager.getCurrentStep(),
                    "stepDescription" to oemAuthenticationManager.getStepDescription(oemAuthenticationManager.getCurrentStep())
                )
                result.success(status)
            }
            else -> result.notImplemented()
        }
    }

    private var isCollectingBGEMPPG = false

    // --- BGEM blood glucose: simplified flow returning a demo result (legacy) ---
    private fun measureBloodGlucose(result: Result) {
        try {
            println("BluetoothPlugin: measureBloodGlucose called")

            if (connectedDevice == null) {
                result.error("BGEM_ERROR", "No device connected", null)
                return
            }

            // Start receiving PPG data tailored for BGEM per docs (GREEN, 100Hz)
            NexRingManager.get().healthApi().startReceivePPGData(
                PPG_LED_GREEN,
                true,
                PPG_SPS_100,
                { startCode ->
                    println("BluetoothPlugin: BGEM PPG start result: $startCode")
                },
                { sensorValues ->
                    // In production, accumulate PPG and upload to server for glucose
                    // Here we end collection quickly and return a demo value
                    try {
                        NexRingManager.get().healthApi().endReceivePPGData { endCode ->
                            println("BluetoothPlugin: BGEM PPG ended with: $endCode")
                        }
                    } catch (_: Exception) {}

                    // Demo: return a mid-range glucose value
                    mainHandler.post {
                        result.success(105)
                    }
                },
                { status ->
                    val (isWorn, isBrightnessAdjusting) = status
                    println("BluetoothPlugin: BGEM status - worn: $isWorn, adj: $isBrightnessAdjusting")
                }
            )
        } catch (e: Exception) {
            println("BluetoothPlugin: Error in measureBloodGlucose: ${e.message}")
            result.error("BGEM_ERROR", "Exception during BGEM measurement", e.message)
        }
    }

    // --- BGEM PPG streaming start ---
    private fun startBloodGlucosePPG(result: Result) {
        try {
            println("BluetoothPlugin: startBloodGlucosePPG called")
            if (connectedDevice == null) {
                result.error("BGEM_ERROR", "No device connected", null)
                return
            }
            if (isCollectingBGEMPPG) {
                println("BluetoothPlugin: BGEM PPG is already collecting")
                result.success(true)
                return
            }

            isCollectingBGEMPPG = true

            // Prefer BGEM-optimized API if present; fallback to generic PPG GREEN@100Hz
            var started = false
            try {
                val method = NexRingManager.get().healthApi()::class.java.methods.firstOrNull { it.name == "startReceivePPGDataForBGEM" }
                if (method != null) {
                    println("BluetoothPlugin: Using startReceivePPGDataForBGEM API")
                    // Signature: ( (Int)->Unit , (IntArray)->Unit , ((Boolean,Boolean))->Unit )
                    @Suppress("UNCHECKED_CAST")
                    method.invoke(
                        NexRingManager.get().healthApi(),
                        { code: Int -> println("BluetoothPlugin: BGEM start result: $code") },
                        { values: IntArray ->
                            if (!isCollectingBGEMPPG) return@invoke
                            sendNexRingEvent(mapOf(
                                "type" to "bgemPpg",
                                "ppg" to values.toList(),
                                "timestamp" to System.currentTimeMillis()
                            ))
                        },
                        { status: Pair<Boolean, Boolean> ->
                            sendNexRingEvent(mapOf(
                                "type" to "bgemStatus",
                                "worn" to status.first,
                                "adjusting" to status.second,
                            ))
                        }
                    )
                    started = true
                }
            } catch (e: Exception) {
                println("BluetoothPlugin: startReceivePPGDataForBGEM not available: ${e.message}")
            }

            if (!started) {
                println("BluetoothPlugin: Falling back to startReceivePPGData GREEN@100Hz")
                NexRingManager.get().healthApi().startReceivePPGData(
                    PPG_LED_GREEN,
                    true,
                    PPG_SPS_100,
                    { code -> println("BluetoothPlugin: BGEM fallback start result: $code") },
                    { sensorValues ->
                        if (!isCollectingBGEMPPG) return@startReceivePPGData
                        sendNexRingEvent(mapOf(
                            "type" to "bgemPpg",
                            "ppg" to sensorValues.toList(),
                            "timestamp" to System.currentTimeMillis()
                        ))
                    },
                    { status ->
                        val (isWorn, isAdjusting) = status
                        sendNexRingEvent(mapOf(
                            "type" to "bgemStatus",
                            "worn" to isWorn,
                            "adjusting" to isAdjusting,
                        ))
                    }
                )
            }

            result.success(true)
        } catch (e: Exception) {
            println("BluetoothPlugin: Error in startBloodGlucosePPG: ${e.message}")
            isCollectingBGEMPPG = false
            result.error("BGEM_ERROR", "Failed to start BGEM PPG", e.message)
        }
    }

    // --- BGEM PPG streaming end ---
    private fun endBloodGlucosePPG(result: Result) {
        try {
            println("BluetoothPlugin: endBloodGlucosePPG called")
            if (!isCollectingBGEMPPG) {
                result.success(true)
                return
            }

            isCollectingBGEMPPG = false

            var ended = false
            try {
                val method = NexRingManager.get().healthApi()::class.java.methods.firstOrNull { it.name == "endReceivePPGDataForBGEM" }
                if (method != null) {
                    println("BluetoothPlugin: Using endReceivePPGDataForBGEM API")
                    @Suppress("UNCHECKED_CAST")
                    method.invoke(NexRingManager.get().healthApi(), { code: Int ->
                        println("BluetoothPlugin: endReceivePPGDataForBGEM result: $code")
                    })
                    ended = true
                }
            } catch (e: Exception) {
                println("BluetoothPlugin: endReceivePPGDataForBGEM not available: ${e.message}")
            }

            if (!ended) {
                NexRingManager.get().healthApi().endReceivePPGData { code ->
                    println("BluetoothPlugin: endReceivePPGData result: $code")
                }
            }

            result.success(true)
        } catch (e: Exception) {
            println("BluetoothPlugin: Error in endBloodGlucosePPG: ${e.message}")
            result.error("BGEM_ERROR", "Failed to end BGEM PPG", e.message)
        }
    }

    private fun getDeviceSN(result: Result) {
        try {
            println("BluetoothPlugin: getDeviceSN called")
            if (connectedDevice == null) {
                result.error("SN_ERROR", "No device connected", null)
                return
            }
            val responded = java.util.concurrent.atomic.AtomicBoolean(false)
            NexRingManager.get().deviceApi().getSN { sn ->
                // Ensure single reply on UI thread
                mainHandler.post {
                    if (responded.compareAndSet(false, true)) {
                        println("BluetoothPlugin: Device SN: $sn")
                        result.success(sn)
                    } else {
                        println("BluetoothPlugin: getDeviceSN callback invoked multiple times; ignoring duplicate")
                    }
                }
            }
        } catch (e: Exception) {
            println("BluetoothPlugin: Error getting SN: ${e.message}")
            result.error("SN_ERROR", "Failed to get device SN", e.message)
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
                            
                            // Stop auto-reconnection if it was active
                            if (isAutoReconnecting) {
                                println("BluetoothPlugin: Connection successful, stopping auto-reconnection")
                                stopAutoReconnection()
                            }
                            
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
                            
                            // Store the last connected device for reconnection
                            if (connectedDevice != null) {
                                lastConnectedDevice = connectedDevice
                                println("BluetoothPlugin: Stored device for reconnection: $lastConnectedDevice")
                            }
                            
                            sendConnectionState("disconnected")
                            connectedDevice = null
                            disconnectGatt()
                            
                            // Start auto-reconnection
                            mainHandler.postDelayed({
                                startAutoReconnection()
                            }, 1000) // Wait 1 second before starting reconnection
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
                                
                                // Start OEM authentication process after ring service registration
                                println("BluetoothPlugin: Starting OEM authentication process...")
                                oemAuthenticationManager.startAuthentication()
                                
                                // Note: The rest of the setup will continue after OEM authentication completes
                                // via the OemAuthenticationManager listener callbacks
                            } catch (e: Exception) {
                                println("BluetoothPlugin: Error in manual SDK setup")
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
                        println("BluetoothPlugin: Available services: " + gatt.services.map { it.uuid })
                        println("BluetoothPlugin: Sending disconnected state due to missing NexRing service")
                        sendConnectionState("disconnected")
                        connectedDevice = null
                        disconnectGatt()
                    }
                } else {
                    println("BluetoothPlugin: Service discovery failed with status: " + status)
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
            println("BluetoothPlugin: Error in disconnect: " + e.message)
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
                println("BluetoothPlugin: Error during SDK cleanup: " + e.message)
                // Continue with GATT cleanup even if SDK cleanup fails
            }
        } catch (e: Exception) {
            println("BluetoothPlugin: SDK not available during disconnect: " + e.message)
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
                        updateDeviceInfo(deviceInfo)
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
                updateDeviceInfo(deviceInfo)
                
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
                            "chargingMode" to (deviceInfo.chargingMode ?: -1),
                            "productModel" to (deviceInfo.productModel ?: -1)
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
                            "chargingMode" to (deviceInfo.chargingMode ?: -1),
                            "productModel" to (deviceInfo.productModel ?: -1)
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
                        updateDeviceInfo(deviceInfo)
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
        println("BluetoothPlugin: Starting battery monitoring - 5 second polling for reasonable updates")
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
            
            // Reasonable polling every 5 seconds to reduce device activity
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
                                            println("BluetoothPlugin: Battery update - Level: $currentLevel (was: $lastBatteryLevel), State: $currentState (was: $lastBatteryState), Voltage: $currentVoltage (was: $lastVoltage)")
                                            
                                            // Update cached values
                                            lastBatteryLevel = currentLevel
                                            lastBatteryState = currentState
                                            lastVoltage = currentVoltage
                                            
                                            // Send update
                                            val batteryData = mapOf(
                                                "type" to "batteryUpdate",
                                                "deviceId" to connectedDevice,
                                                "batteryLevel" to currentLevel,
                                                "batteryState" to currentState,
                                                "voltage" to currentVoltage,
                                                "isCharging" to (currentState == 1),
                                                "timestamp" to System.currentTimeMillis(),
                                                "source" to "periodicPolling"
                                            )
                                            
                                            mainHandler.post {
                                                connectionEventSink?.success(batteryData)
                                            }
                                        }
                                    }
                                }
                            }
                        } catch (e: Exception) {
                            println("BluetoothPlugin: Error in battery monitoring: ${e.message}")
                        }
                        
                        // Schedule next check every 5 seconds for reasonable updates
                        if (isMonitoringBattery) {
                            fastBatteryMonitorHandler?.postDelayed(this, 5000)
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
            
            println("BluetoothPlugin: Battery monitoring started - 5 second polling for reasonable updates")
            result.success(true)
        } catch (e: Exception) {
            println("BluetoothPlugin: Error starting battery monitoring: ${e.message}")
            result.error("BATTERY_MONITOR_ERROR", "Failed to start battery monitoring", e.message)
        }
    }
    
    private fun stopBatteryMonitoring(result: Result) {
        println("BluetoothPlugin: Stopping battery monitoring")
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
            
            println("BluetoothPlugin: Battery monitoring stopped")
            result.success(true)
        } catch (e: Exception) {
            println("BluetoothPlugin: Error stopping battery monitoring: ${e.message}")
            result.error("BATTERY_MONITOR_ERROR", "Failed to stop battery monitoring", e.message)
        }
    }
    




    // Automatically start battery monitoring after successful connection and binding
    private fun startAutomaticBatteryMonitoring() {
        if (connectedDevice != null && !isMonitoringBattery) {
            println("BluetoothPlugin: Auto-starting battery monitoring after successful connection and binding")
            startBatteryMonitoring(object : Result {
                override fun success(result: Any?) {
                    println("BluetoothPlugin: Automatic battery monitoring started successfully")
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
        println("BluetoothPlugin: ===== TEMPERATURE MEASUREMENT START =====")
        println("BluetoothPlugin: Current state - isGettingTemperature: $isGettingTemperature")
        println("BluetoothPlugin: Connected device: $connectedDevice")
        
        // Prevent multiple simultaneous calls
        if (isGettingTemperature) {
            println("BluetoothPlugin: Temperature measurement already in progress")
            result.error("ALREADY_MEASURING", "Temperature measurement already in progress", null)
            return
        }

        try {
            if (connectedDevice == null) {
                println("BluetoothPlugin: ERROR - No device connected")
                result.error("NO_DEVICE", "No device connected", null)
                return
            }
            
            // Check device connection status
            println("BluetoothPlugin: Checking device connection status...")
            val bluetoothManager = context.getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager
            val adapter = bluetoothManager.adapter
            val device = adapter.getRemoteDevice(connectedDevice)
            val connectionState = bluetoothManager.getConnectionState(device, BluetoothProfile.GATT)
            println("BluetoothPlugin: Device connection state: $connectionState (2=CONNECTED, 0=DISCONNECTED, 1=CONNECTING, 3=DISCONNECTING)")
            
            if (connectionState != BluetoothProfile.STATE_CONNECTED) {
                println("BluetoothPlugin: ERROR - Device not properly connected, state: $connectionState")
                result.error("DEVICE_NOT_CONNECTED", "Device not properly connected", null)
                return
            }
            
            println("BluetoothPlugin: Device connection verified successfully")

            println("BluetoothPlugin: Setting isGettingTemperature = true")
            isGettingTemperature = true

            // Set a timeout to reset the flag if the measurement takes too long
            val timeoutRunnable = Runnable {
                if (isGettingTemperature) {
                    println("BluetoothPlugin: Temperature measurement timed out, resetting flag")
                    isGettingTemperature = false
                }
            }
            mainHandler.postDelayed(timeoutRunnable, 12000) // 12 second timeout
            println("BluetoothPlugin: Set 12-second timeout for temperature measurement")

            // Get the NexRing manager instance
            println("BluetoothPlugin: Getting NexRing manager instance...")
            val nexRingManager = NexRingManager.get()
            println("BluetoothPlugin: NexRing manager obtained successfully")
            
            // Check if ring service is registered
            println("BluetoothPlugin: Checking if ring service is registered...")
            val isRegistered = nexRingManager.isRingServiceRegistered()
            println("BluetoothPlugin: Ring service registered: $isRegistered")
            
            if (!isRegistered) {
                println("BluetoothPlugin: WARNING - Ring service not registered, attempting to register...")
                try {
                    nexRingManager.registerRingService()
                    println("BluetoothPlugin: Ring service registration attempted")
                } catch (e: Exception) {
                    println("BluetoothPlugin: ERROR - Failed to register ring service: ${e.message}")
                }
            }
            
            // Get the health API
            println("BluetoothPlugin: Getting health API...")
            val healthApi = nexRingManager.healthApi()
            println("BluetoothPlugin: Health API obtained successfully")
            
            // Check if device is in any measurement state
            println("BluetoothPlugin: Checking device measurement state...")
            try {
                val isTakingPPG = healthApi.isTakingPPGReadings()
                println("BluetoothPlugin: Device is taking PPG readings: $isTakingPPG")
                
                if (isTakingPPG) {
                    println("BluetoothPlugin: WARNING - Device is currently taking PPG readings, this might interfere with temperature measurement")
                    // Try to cancel any ongoing PPG readings
                    try {
                        healthApi.cancelTakePPGReadings()
                        println("BluetoothPlugin: Cancelled ongoing PPG readings")
                        // Give a small delay for the cancellation to take effect
                        Thread.sleep(500)
                    } catch (e: Exception) {
                        println("BluetoothPlugin: ERROR - Failed to cancel PPG readings: ${e.message}")
                    }
                }
            } catch (e: Exception) {
                println("BluetoothPlugin: WARNING - Could not check PPG reading state: ${e.message}")
            }
            
            // Check device battery and charging state
            println("BluetoothPlugin: Checking device battery state...")
            try {
                val deviceApi = nexRingManager.deviceApi()
                deviceApi.getBatteryInfo { batteryInfo ->
                    if (batteryInfo != null) {
                        println("BluetoothPlugin: Device battery - Level: ${batteryInfo.level}%, State: ${batteryInfo.state}, Voltage: ${batteryInfo.voltage}mV")
                        if (batteryInfo.state == 1) {
                            println("BluetoothPlugin: WARNING - Device is charging, this might affect temperature readings")
                        }
                    } else {
                        println("BluetoothPlugin: WARNING - Could not get battery info")
                    }
                }
            } catch (e: Exception) {
                println("BluetoothPlugin: WARNING - Could not check battery state: ${e.message}")
            }
            
            // Call the SDK method to get finger temperature
            println("BluetoothPlugin: Calling getFingerTemperature() on health API...")
            val startTime = System.currentTimeMillis()
            
            // Add a small delay to ensure device is ready for measurement
            println("BluetoothPlugin: Adding 200ms delay to ensure device readiness...")
            Thread.sleep(200)
            
            healthApi.getFingerTemperature { temperature ->
                val endTime = System.currentTimeMillis()
                val duration = endTime - startTime
                println("BluetoothPlugin: getFingerTemperature callback received after ${duration}ms")
                
                mainHandler.post {
                    try {
                        // Remove the timeout callback since we got a response
                        mainHandler.removeCallbacks(timeoutRunnable)
                        println("BluetoothPlugin: Removed timeout callback")
                        
                        if (temperature != null) {
                            println("BluetoothPlugin: SUCCESS - Temperature received: $temperature")
                            result.success(temperature)
                        } else {
                            println("BluetoothPlugin: ERROR - Temperature reading returned null")
                            result.error("TEMPERATURE_ERROR", "Failed to get temperature reading", null)
                        }
                    } finally {
                        println("BluetoothPlugin: Setting isGettingTemperature = false")
                        isGettingTemperature = false
                        println("BluetoothPlugin: ===== TEMPERATURE MEASUREMENT END =====")
                    }
                }
            }
            
            println("BluetoothPlugin: getFingerTemperature() call initiated, waiting for callback...")
            
        } catch (e: Exception) {
            println("BluetoothPlugin: ERROR - Exception in getFingerTemperature: ${e.message}")
            e.printStackTrace()
            result.error("TEMPERATURE_ERROR", "Failed to get finger temperature", e.message)
            isGettingTemperature = false
            println("BluetoothPlugin: ===== TEMPERATURE MEASUREMENT END (ERROR) =====")
        }
    }

    private fun measureSpO2(result: Result) {
        println("BluetoothPlugin: ===== SPO2 MEASUREMENT START =====")
        
        // Prevent multiple simultaneous calls
        if (isMeasuringSpO2) {
            println("BluetoothPlugin: SpO2 measurement already in progress")
            result.error("ALREADY_MEASURING", "SpO2 measurement already in progress", null)
            return
        }

        try {
            if (connectedDevice == null) {
                result.error("NO_DEVICE", "No device connected", null)
                return
            }

            val healthApi = NexRingManager.get().healthApi()
            
            // Check if PPG readings are already running and stop them first (like demo app)
            if (healthApi.isTakingPPGReadings()) {
                println("BluetoothPlugin: PPG readings already running, stopping first...")
                healthApi.cancelTakePPGReadings()
                healthApi.setOnPGReadingsListener(null)
                
                // Wait longer for the readings to actually stop
                var attempts = 0
                while (healthApi.isTakingPPGReadings() && attempts < 10) {
                    Thread.sleep(200)
                    attempts++
                    println("BluetoothPlugin: Waiting for PPG readings to stop... attempt $attempts")
                }
                
                if (healthApi.isTakingPPGReadings()) {
                    println("BluetoothPlugin: WARNING: PPG readings still active after stop attempts")
                } else {
                    println("BluetoothPlugin: PPG readings successfully stopped")
                }
            }

            isMeasuringSpO2 = true
            pendingSpO2Result = result
            
            // Choose approach based on device generation
            if (isThirdGenerationDevice()) {
                println("BluetoothPlugin: Third generation device detected - using enhanced PPG API with dual-LED")
                startEnhancedSpO2Measurement(healthApi)
            } else {
                println("BluetoothPlugin: Legacy device - using standard takePPGReadings(false)")
                startLegacySpO2Measurement(healthApi)
            }
            
        } catch (e: Exception) {
            println("BluetoothPlugin: Error measuring SpO2: ${e.message}")
            
            // Clean up any PPG readings that might be running
            try {
                val healthApi = NexRingManager.get().healthApi()
                repeat(3) { attempt ->
                    if (healthApi.isTakingPPGReadings()) {
                        healthApi.cancelTakePPGReadings()
                        println("BluetoothPlugin: SpO2 error cleanup - PPG cancel attempt ${attempt + 1}")
                        Thread.sleep(100)
                    }
                }
                healthApi.setOnPGReadingsListener(null)
                println("BluetoothPlugin: PPG listener cleared after SpO2 error")
            } catch (cleanupError: Exception) {
                println("BluetoothPlugin: Error during SpO2 error cleanup: ${cleanupError.message}")
            }
            
            // Cancel timeout
            spo2TimeoutRunnable?.let { runnable ->
                mainHandler.removeCallbacks(runnable)
                spo2TimeoutRunnable = null
            }
            
            result.error("SPO2_ERROR", "Failed to measure SpO2", e.message)
            isMeasuringSpO2 = false
            pendingSpO2Result = null
            println("BluetoothPlugin: ===== SPO2 MEASUREMENT END (ERROR) =====")
        }
    }

    private fun startLegacySpO2Measurement(healthApi: HealthApi) {
        // Initialize enhanced SpO2 measurement state for dual-LED data collection
        enhancedSpO2BufferRed.clear()
        enhancedSpO2BufferInfrared.clear()
        enhancedSpO2Phase = 0
        enhancedSpO2StartTime = System.currentTimeMillis()
        
        // Set a timeout to reset the flag if the measurement takes too long
        spo2TimeoutRunnable = Runnable {
            println("BluetoothPlugin: SpO2 timeout runnable triggered - checking state...")
            if (isMeasuringSpO2 && pendingSpO2Result != null) {
                println("BluetoothPlugin: SpO2 measurement timed out, resetting flag")
                pendingSpO2Result?.error("TIMEOUT", "SpO2 measurement timed out", null)
                pendingSpO2Result = null
                isMeasuringSpO2 = false
                spo2TimeoutRunnable = null
                
                // Stop PPG readings
                try {
                    repeat(3) { attempt ->
                        if (healthApi.isTakingPPGReadings()) {
                            healthApi.cancelTakePPGReadings()
                            println("BluetoothPlugin: SpO2 timeout - PPG cancel attempt ${attempt + 1}")
                            Thread.sleep(100)
                        }
                    }
                    healthApi.setOnPGReadingsListener(null)
                    println("BluetoothPlugin: PPG readings stopped and listener cleared on SpO2 timeout")
                } catch (e: Exception) {
                    println("BluetoothPlugin: Error stopping PPG readings on timeout: ${e.message}")
                }
            } else {
                println("BluetoothPlugin: SpO2 timeout runnable called but measurement not active")
            }
        }
        mainHandler.postDelayed(spo2TimeoutRunnable!!, 20000) // 20 second timeout for dual-LED measurement

        // Ensure we have a clean state before starting
        println("BluetoothPlugin: Setting up PPG listener for SpO2 measurement...")
        healthApi.setOnPGReadingsListener(this)
        
        // Add a small delay to ensure listener is registered
        Thread.sleep(100)
        
        // Verify the device is ready for PPG readings
        println("BluetoothPlugin: Checking if device is ready for PPG readings...")
        
        // For SpO2 measurement, we use the legacy takePPGReadings(false) API
        // With enhanced PPG params enabled, this will provide dual-LED raw data
        // through onOutputRawData(ir: Int, red: Int) callback
        println("BluetoothPlugin: Starting legacy PPG readings for SpO2 measurement (dual-LED)")
        
        try {
            // Use legacy API for SpO2 - with enhanced params, this provides dual-LED raw data
            healthApi.takePPGReadings(false)  // false = SpO2 + Heart Rate, true = Heart Rate only
            println("BluetoothPlugin: takePPGReadings(false) called successfully for SpO2")
        } catch (e: Exception) {
            println("BluetoothPlugin: Error calling SpO2 PPG readings: ${e.message}")
            
            // Clean up any PPG readings that might have started despite the error
            try {
                println("BluetoothPlugin: Cleaning up PPG readings after SpO2 error...")
                repeat(3) { attempt ->
                    if (healthApi.isTakingPPGReadings()) {
                        healthApi.cancelTakePPGReadings()
                        println("BluetoothPlugin: PPG cleanup attempt ${attempt + 1}")
                        Thread.sleep(100)
                    }
                }
                healthApi.setOnPGReadingsListener(null)
                println("BluetoothPlugin: PPG listener cleared after error")
            } catch (cleanupError: Exception) {
                println("BluetoothPlugin: Error during PPG cleanup: ${cleanupError.message}")
            }
            
            // Cancel timeout
            spo2TimeoutRunnable?.let { runnable ->
                mainHandler.removeCallbacks(runnable)
                spo2TimeoutRunnable = null
            }
            
            pendingSpO2Result?.error("SPO2_ERROR", "Failed to start PPG readings: ${e.message}", null)
            pendingSpO2Result = null
            isMeasuringSpO2 = false
            return
        }
        
        println("BluetoothPlugin: SpO2 measurement initiated, waiting for dual-LED raw data...")
        
        // Start a timer to check data collection progress and process when ready
        startSpO2DataProcessingTimer()
    }
    
    private fun startSpO2DataProcessingTimer() {
        // Check every 500ms if we have enough data to calculate SpO2
        val dataCheckRunnable = object : Runnable {
            override fun run() {
                if (!isMeasuringSpO2) return
                
                val currentTime = System.currentTimeMillis()
                val elapsedTime = currentTime - enhancedSpO2StartTime
                
                println("BluetoothPlugin: SpO2 data check - RED: ${enhancedSpO2BufferRed.size}, IR: ${enhancedSpO2BufferInfrared.size}, elapsed: ${elapsedTime}ms")
                
                // Check if we have enough data from both LEDs (100 samples for reliable calculation)
                if (enhancedSpO2BufferRed.size >= 100 && enhancedSpO2BufferInfrared.size >= 100) {
                    println("BluetoothPlugin: Sufficient dual-LED data collected (${enhancedSpO2BufferRed.size} RED, ${enhancedSpO2BufferInfrared.size} IR), calculating SpO2")
                    
                    // Calculate SpO2 from the collected data
                    val calculatedSpO2 = calculateSpO2FromEnhancedData(enhancedSpO2BufferRed, enhancedSpO2BufferInfrared)
                    
                    if (calculatedSpO2 > 0) {
                        println("BluetoothPlugin: Dual-LED SpO2 calculated: $calculatedSpO2%")
                        
                        // Complete the SpO2 measurement
                        mainHandler.post {
                            if (isMeasuringSpO2 && pendingSpO2Result != null) {
                                pendingSpO2Result?.success(calculatedSpO2)
                                pendingSpO2Result = null
                                isMeasuringSpO2 = false
                                
                                // Stop PPG readings and clean up
                                try {
                                    val healthApi = NexRingManager.get().healthApi()
                                    if (healthApi.isTakingPPGReadings()) {
                                        healthApi.cancelTakePPGReadings()
                                        println("BluetoothPlugin: PPG readings stopped after successful SpO2 calculation")
                                    }
                                    healthApi.setOnPGReadingsListener(null)
                                    println("BluetoothPlugin: PPG listener cleared after successful SpO2 calculation")
                                } catch (e: Exception) {
                                    println("BluetoothPlugin: Error stopping PPG readings: ${e.message}")
                                }
                                
                                // Reset measurement state
                                enhancedSpO2BufferRed.clear()
                                enhancedSpO2BufferInfrared.clear()
                                enhancedSpO2Phase = 0
                                enhancedSpO2StartTime = 0
                                
                                // Cancel timeout
                                spo2TimeoutRunnable?.let { runnable ->
                                    mainHandler.removeCallbacks(runnable)
                                    spo2TimeoutRunnable = null
                                }
                                
                                println("BluetoothPlugin: ===== SPO2 MEASUREMENT END (SUCCESS) =====")
                            }
                        }
                    } else {
                        println("BluetoothPlugin: Enhanced SpO2 calculation failed")
                        
                        // Stop PPG readings and clean up even on failure
                        try {
                            val healthApi = NexRingManager.get().healthApi()
                            if (healthApi.isTakingPPGReadings()) {
                                healthApi.cancelTakePPGReadings()
                                println("BluetoothPlugin: PPG readings stopped after failed SpO2 calculation")
                            }
                            healthApi.setOnPGReadingsListener(null)
                            println("BluetoothPlugin: PPG listener cleared after failed SpO2 calculation")
                        } catch (e: Exception) {
                            println("BluetoothPlugin: Error stopping PPG readings: ${e.message}")
                        }
                        
                        pendingSpO2Result?.error("SPO2_ERROR", "Enhanced SpO2 calculation failed", null)
                        pendingSpO2Result = null
                        isMeasuringSpO2 = false
                    }
                } else if (elapsedTime < 15000) { // Continue checking for up to 15 seconds
                    // Schedule next check
                    mainHandler.postDelayed(this, 500)
                } else {
                    println("BluetoothPlugin: SpO2 data collection timeout - insufficient data")
                    
                    // Stop PPG readings and clean up on timeout
                    try {
                        val healthApi = NexRingManager.get().healthApi()
                        if (healthApi.isTakingPPGReadings()) {
                            healthApi.cancelTakePPGReadings()
                            println("BluetoothPlugin: PPG readings stopped after timeout")
                        }
                        healthApi.setOnPGReadingsListener(null)
                        println("BluetoothPlugin: PPG listener cleared after timeout")
                    } catch (e: Exception) {
                        println("BluetoothPlugin: Error stopping PPG readings: ${e.message}")
                    }
                    
                    pendingSpO2Result?.error("TIMEOUT", "SpO2 data collection timeout - insufficient dual-LED data", null)
                    pendingSpO2Result = null
                    isMeasuringSpO2 = false
                }
            }
        }
        
        // Start the first check after 1 second
        mainHandler.postDelayed(dataCheckRunnable, 1000)
    }

    private fun startEnhancedSpO2Measurement(healthApi: HealthApi) {
        println("BluetoothPlugin: Starting enhanced PPG API with dual-LED for SpO2 (SR23+)")
        
        // For SR23+ devices, we need to use the legacy takePPGReadings(false) API
        // but with enhanced PPG params enabled to get dual-LED raw data
        // The onOutputRawData(ir: Int, red: Int) callback only works with legacy API
        
        // First, enable raw data output for the device
        val settingsApi = NexRingManager.get().settingsApi()
        settingsApi.setPPGParams(true, 2) { result -> // Enable raw data, 100sps sampling rate
            println("BluetoothPlugin: PPG params set result: $result")
            
            if (result == 0) {
                // Now use legacy API but with enhanced params - this will trigger onOutputRawData
                println("BluetoothPlugin: Enhanced PPG params enabled, using legacy API for dual-LED raw data")
                startLegacySpO2Measurement(healthApi)
            } else {
                println("BluetoothPlugin: Failed to set PPG params, using legacy API without enhanced params")
                startLegacySpO2Measurement(healthApi)
            }
        }
    }

    // Enhanced PPG data processing for SR23+ devices
    private val enhancedSpO2BufferRed = mutableListOf<Int>()
    private val enhancedSpO2BufferInfrared = mutableListOf<Int>()
    private var enhancedSpO2Phase = 0 // 0 = RED, 1 = INFRARED
    private var enhancedSpO2StartTime: Long = 0

    private fun startEnhancedRedPhase(healthApi: HealthApi) {
        println("BluetoothPlugin: Starting RED LED phase for enhanced SpO2 measurement")
        
        // Set up the listener for raw data callbacks
        healthApi.setOnPGReadingsListener(this)
        Thread.sleep(100)
        
        try {
            healthApi.startReceivePPGData(
                PPG_LED_RED,           // Start with RED LED
                true,                  // Auto adjust brightness
                PPG_SPS_100,           // 100Hz sampling rate for better accuracy
                { result -> 
                    println("BluetoothPlugin: Enhanced PPG RED start result: $result")
                    if (result != 0) {
                        println("BluetoothPlugin: Enhanced PPG RED failed, falling back to legacy API")
                        startLegacySpO2Measurement(healthApi)
                    }
                },
                { sensorValues ->
                    // Process RED LED data
                    processEnhancedSpO2Data(sensorValues, true)
                },
                { status ->
                    val (isWorn, isBrightnessAdjusting) = status
                    println("BluetoothPlugin: RED PPG status - Worn: $isWorn, Brightness adjusting: $isBrightnessAdjusting")
                }
            )
            println("BluetoothPlugin: Enhanced PPG RED started successfully")
        } catch (e: Exception) {
            println("BluetoothPlugin: Error starting enhanced PPG RED: ${e.message}")
            // Fallback to legacy API
            startLegacySpO2Measurement(healthApi)
        }
    }

    private fun processEnhancedSpO2Data(sensorValues: Array<Int>, isRedPhase: Boolean) {
        try {
            if (sensorValues.isEmpty() || !isMeasuringSpO2) return
            
            val currentTime = System.currentTimeMillis()
            
            if (isRedPhase && enhancedSpO2Phase == 0) {
                // Collecting RED LED data
                enhancedSpO2BufferRed.addAll(sensorValues.toList())
                if (enhancedSpO2StartTime == 0L) enhancedSpO2StartTime = currentTime
                
                val elapsedTime = currentTime - enhancedSpO2StartTime
                println("BluetoothPlugin: RED LED buffer size: ${enhancedSpO2BufferRed.size}, elapsed: ${elapsedTime}ms")
                
                // Collect RED data for 6 seconds (at 100Hz, expect ~600 samples)
                if (elapsedTime >= 6000 && enhancedSpO2BufferRed.size >= 500) {
                    println("BluetoothPlugin: RED LED data collection complete, switching to INFRARED")
                    
                    // Stop RED LED and switch to INFRARED LED
                    NexRingManager.get().healthApi().endReceivePPGData { endResult ->
                        println("BluetoothPlugin: RED LED PPG ended: $endResult")
                        
                        // Start INFRARED LED collection after brief pause
                        mainHandler.postDelayed({
                            startEnhancedInfraredPhase()
                        }, 500)
                    }
                }
            } else if (!isRedPhase && enhancedSpO2Phase == 1) {
                // Collecting INFRARED LED data
                enhancedSpO2BufferInfrared.addAll(sensorValues.toList())
                val elapsedTime = currentTime - enhancedSpO2StartTime
                
                println("BluetoothPlugin: INFRARED LED buffer size: ${enhancedSpO2BufferInfrared.size}, elapsed since RED start: ${elapsedTime}ms")
                
                // Collect INFRARED data for 6 seconds (at 100Hz, expect ~600 samples)
                if (elapsedTime >= 12000 && enhancedSpO2BufferInfrared.size >= 500) {
                    println("BluetoothPlugin: INFRARED LED data collection complete, calculating SpO2")
                    
                    // Calculate SpO2 from dual-LED data
                    val calculatedSpO2 = calculateSpO2FromEnhancedData(enhancedSpO2BufferRed, enhancedSpO2BufferInfrared)
                    
                    if (calculatedSpO2 > 0) {
                        println("BluetoothPlugin: Enhanced dual-LED SpO2 calculated: $calculatedSpO2%")
                        
                        // Complete the SpO2 measurement
                        mainHandler.post {
                            if (isMeasuringSpO2 && pendingSpO2Result != null) {
                                pendingSpO2Result?.success(calculatedSpO2)
                                pendingSpO2Result = null
                                isMeasuringSpO2 = false
                                
                                // Reset measurement state
                                enhancedSpO2BufferRed.clear()
                                enhancedSpO2BufferInfrared.clear()
                                enhancedSpO2Phase = 0
                                enhancedSpO2StartTime = 0
                                
                                // Stop enhanced PPG readings
                                try {
                                    NexRingManager.get().healthApi().endReceivePPGData { endResult ->
                                        println("BluetoothPlugin: Enhanced PPG readings ended after SpO2: $endResult")
                                    }
                                } catch (e: Exception) {
                                    println("BluetoothPlugin: Error ending enhanced PPG readings: ${e.message}")
                                }
                                
                                // Cancel timeout
                                spo2TimeoutRunnable?.let { runnable ->
                                    mainHandler.removeCallbacks(runnable)
                                    spo2TimeoutRunnable = null
                                }
                            }
                        }
                    } else {
                        println("BluetoothPlugin: Enhanced SpO2 calculation failed")
                        pendingSpO2Result?.error("SPO2_ERROR", "Enhanced SpO2 calculation failed", null)
                        pendingSpO2Result = null
                        isMeasuringSpO2 = false
                    }
                }
            }
        } catch (e: Exception) {
            println("BluetoothPlugin: Error processing enhanced SpO2 data: ${e.message}")
        }
    }

    private fun startEnhancedInfraredPhase() {
        try {
            enhancedSpO2Phase = 1
            println("BluetoothPlugin: Starting INFRARED LED data collection for SpO2")
            
            NexRingManager.get().healthApi().startReceivePPGData(
                PPG_LED_INFRARED,      // INFRARED LED for SpO2
                true,                  // Auto adjust brightness
                PPG_SPS_100,           // 100Hz sampling rate for SpO2
                { result -> 
                    println("BluetoothPlugin: Enhanced PPG INFRARED start result: $result")
                },
                { sensorValues ->
                    processEnhancedSpO2Data(sensorValues, false)
                },
                { status ->
                    val (isWorn, isBrightnessAdjusting) = status
                    println("BluetoothPlugin: INFRARED PPG status - Worn: $isWorn, Brightness adjusting: $isBrightnessAdjusting")
                }
            )
        } catch (e: Exception) {
            println("BluetoothPlugin: Error starting INFRARED PPG collection: ${e.message}")
        }
    }

    private fun calculateSpO2FromEnhancedData(redData: List<Int>, infraredData: List<Int>): Int {
        try {
            // Require at least 100 samples for reliable SpO2 calculation
            if (redData.size < 100 || infraredData.size < 100) {
                println("BluetoothPlugin: Insufficient data for SpO2 calculation - need 100, have RED: ${redData.size}, IR: ${infraredData.size}")
                return 0
            }
            
            // Calculate AC and DC components for both wavelengths
            val redAC = calculateACComponent(redData)
            val redDC = redData.map { kotlin.math.abs(it) }.average()  // Use absolute values for DC
            val infraredAC = calculateACComponent(infraredData)
            val infraredDC = infraredData.map { kotlin.math.abs(it) }.average()  // Use absolute values for DC
            
            if (redDC == 0.0 || infraredDC == 0.0 || redAC == 0.0 || infraredAC == 0.0) {
                println("BluetoothPlugin: Invalid signal components for SpO2")
                return 0
            }
            
            // Calculate R ratio (Red AC/DC) / (Infrared AC/DC)
            val redRatio = redAC / redDC
            val infraredRatio = infraredAC / infraredDC
            val R = redRatio / infraredRatio
            
            println("BluetoothPlugin: SpO2 calculation - R ratio: $R, Red AC/DC: $redRatio, IR AC/DC: $infraredRatio")
            
            // Validate signal quality - R-ratio should be in reasonable range
            // Relaxed range to handle different signal characteristics
            if (R < -1.0 || R > 3.0) {
                println("BluetoothPlugin: R-ratio out of expected range (-1.0 to 3.0): $R - signal quality may be poor")
                return 0
            }
            
            // Convert R ratio to SpO2 using empirical formula
            // Adjusted formula for better accuracy: SpO2 = 110 - 25 * R
            // This provides more realistic values in the 70-100% range
            var spo2 = 110.0 - 25.0 * R
            
            // Validate SpO2 is in reasonable range and clamp if needed
            if (spo2 < 70.0) spo2 = 70.0
            if (spo2 > 100.0) spo2 = 100.0
            
            val finalSpo2 = spo2.toInt()
            println("BluetoothPlugin: Calculated SpO2: ${finalSpo2}%")
            
            // Additional validation: check if the result makes sense
            if (finalSpo2 < 70 || finalSpo2 > 100) {
                println("BluetoothPlugin: SpO2 result out of valid range (70-100%): $finalSpo2%")
                return 0
            }
            
            return finalSpo2
            
        } catch (e: Exception) {
            println("BluetoothPlugin: Error in SpO2 calculation: ${e.message}")
            return 0
        }
    }

    private fun calculateACComponent(data: List<Int>): Double {
        // Handle negative values and DC offset by using absolute values
        val absoluteData = data.map { kotlin.math.abs(it) }
        val mean = absoluteData.average()
        val variance = absoluteData.map { (it - mean) * (it - mean) }.average()
        return kotlin.math.sqrt(variance)
    }

    private fun measureHeartRate(result: Result) {
        println("BluetoothPlugin: ===== HEART RATE MEASUREMENT START =====")
        
        // Prevent multiple simultaneous calls
        if (isMeasuringHeartRate) {
            println("BluetoothPlugin: Heart rate measurement already in progress")
            result.error("ALREADY_MEASURING", "Heart rate measurement already in progress", null)
            return
        }

        try {
            if (connectedDevice == null) {
                result.error("NO_DEVICE", "No device connected", null)
                return
            }

            val healthApi = NexRingManager.get().healthApi()
            
            // Check if PPG readings are already running and stop them first (like demo app)
            if (healthApi.isTakingPPGReadings()) {
                println("BluetoothPlugin: PPG readings already running, stopping first...")
                healthApi.cancelTakePPGReadings()
                healthApi.setOnPGReadingsListener(null)
                
                // Wait longer for the readings to actually stop
                var attempts = 0
                while (healthApi.isTakingPPGReadings() && attempts < 10) {
                    Thread.sleep(200)
                    attempts++
                    println("BluetoothPlugin: Waiting for PPG readings to stop... attempt $attempts")
                }
                
                if (healthApi.isTakingPPGReadings()) {
                    println("BluetoothPlugin: WARNING: PPG readings still active after stop attempts")
                } else {
                    println("BluetoothPlugin: PPG readings successfully stopped")
                }
            }

            isMeasuringHeartRate = true
            pendingHeartRateResult = result

            // Set a timeout to reset the flag if the measurement takes too long
            heartRateTimeoutRunnable = Runnable {
                println("BluetoothPlugin: Heart rate timeout runnable triggered - checking state...")
                if (isMeasuringHeartRate && pendingHeartRateResult != null) {
                    println("BluetoothPlugin: Heart rate measurement timed out after 20 seconds, resetting flag")
                    
                    // Provide more informative timeout message
                    pendingHeartRateResult?.error("TIMEOUT", "Heart rate measurement timed out after 20 seconds. Please ensure the device is properly positioned and try again.", null)
                    pendingHeartRateResult = null
                    isMeasuringHeartRate = false
                    heartRateTimeoutRunnable = null
                    
                    // Clear PPG buffer on timeout
                    heartRatePPGBuffer.clear()
                    heartRateDataStartTime = 0L
                    
                    // Stop PPG readings based on device generation
                    try {
                        val healthApi = NexRingManager.get().healthApi()
                        if (isThirdGenerationDevice()) {
                            // Stop enhanced PPG for third generation devices
                            println("BluetoothPlugin: Heart rate timeout - stopping enhanced PPG for third generation")
                            healthApi.endReceivePPGData { endResult ->
                                println("BluetoothPlugin: Enhanced PPG ended on timeout: $endResult")
                            }
                        } else {
                            // Stop legacy PPG for older devices
                            repeat(3) { attempt ->
                                if (healthApi.isTakingPPGReadings()) {
                                    healthApi.cancelTakePPGReadings()
                                    println("BluetoothPlugin: Heart rate timeout - PPG cancel attempt ${attempt + 1}")
                                    Thread.sleep(100)
                                }
                            }
                            healthApi.setOnPGReadingsListener(null)
                        }
                        println("BluetoothPlugin: PPG readings stopped and listener cleared on heart rate timeout")
                    } catch (e: Exception) {
                        println("BluetoothPlugin: Error stopping PPG readings on timeout: ${e.message}")
                    }
                } else {
                    println("BluetoothPlugin: Heart rate timeout runnable called but measurement not active")
                }
            }
            mainHandler.postDelayed(heartRateTimeoutRunnable!!, 20000) // 20 second timeout

            // Ensure we have a clean state before starting
            println("BluetoothPlugin: Setting up PPG listener for heart rate measurement...")
            healthApi.setOnPGReadingsListener(this)
            
            // Add a small delay to ensure listener is registered
            Thread.sleep(100)
            
            // Verify the device is ready for PPG readings
            println("BluetoothPlugin: Checking if device is ready for PPG readings...")
            
            // Use device-specific PPG API based on generation/model
            println("BluetoothPlugin: Starting PPG readings for heart rate measurement...")
            println("BluetoothPlugin: Device is third generation: ${isThirdGenerationDevice()}")
            
            try {
                if (isThirdGenerationDevice()) {
                    // Use enhanced PPG API for SR23+ devices (third generation)
                    println("BluetoothPlugin: Using enhanced PPG API for third generation device")
                    healthApi.startReceivePPGData(
                        PPG_LED_GREEN,           // Green LED for heart rate
                        true,                    // Auto adjust brightness
                        PPG_SPS_25,             // 25Hz sampling rate for heart rate
                        { result -> 
                            println("BluetoothPlugin: Enhanced PPG start result: $result")
                        },
                        { sensorValues ->
                            println("BluetoothPlugin: Enhanced PPG sensor values received: ${sensorValues.size} values: ${sensorValues.contentToString()}")
                            // Process the enhanced PPG data for heart rate calculation
                            processEnhancedPPGDataForHeartRate(sensorValues)
                        },
                        { status ->
                            val (isWorn, isBrightnessAdjusting) = status
                            println("BluetoothPlugin: Enhanced PPG status - Worn: $isWorn, Brightness adjusting: $isBrightnessAdjusting")
                        }
                    )
                    println("BluetoothPlugin: startReceivePPGData() called successfully for third generation heart rate")
                } else {
                    // Use legacy API for older devices
                    println("BluetoothPlugin: Using legacy PPG API for older generation device")
                    healthApi.takePPGReadings(true)
                    println("BluetoothPlugin: takePPGReadings(true) called successfully for heart rate")
                }
            } catch (e: Exception) {
                println("BluetoothPlugin: Error calling PPG readings: ${e.message}")
                
                // Clean up any PPG readings that might have started despite the error
                try {
                    println("BluetoothPlugin: Cleaning up PPG readings after error...")
                    if (isThirdGenerationDevice()) {
                        // Clean up enhanced PPG for third generation devices
                        healthApi.endReceivePPGData { endResult ->
                            println("BluetoothPlugin: Enhanced PPG ended after error: $endResult")
                        }
                    } else {
                        // Clean up legacy PPG for older devices
                        repeat(3) { attempt ->
                            if (healthApi.isTakingPPGReadings()) {
                                healthApi.cancelTakePPGReadings()
                                println("BluetoothPlugin: PPG cleanup attempt ${attempt + 1}")
                                Thread.sleep(100)
                            }
                        }
                        healthApi.setOnPGReadingsListener(null)
                    }
                    println("BluetoothPlugin: PPG listener cleared after error")
                } catch (cleanupError: Exception) {
                    println("BluetoothPlugin: Error during PPG cleanup: ${cleanupError.message}")
                }
                
                // Cancel timeout
                heartRateTimeoutRunnable?.let { runnable ->
                    mainHandler.removeCallbacks(runnable)
                    heartRateTimeoutRunnable = null
                }
                
                result.error("HEART_RATE_ERROR", "Failed to start PPG readings: ${e.message}", null)
                isMeasuringHeartRate = false
                pendingHeartRateResult = null
                return
            }
            
            println("BluetoothPlugin: Heart rate measurement initiated, waiting for real callback...")
            
        } catch (e: Exception) {
            println("BluetoothPlugin: Error measuring heart rate: ${e.message}")
            
            // Clean up any PPG readings that might be running
            try {
                val healthApi = NexRingManager.get().healthApi()
                if (isThirdGenerationDevice()) {
                    // Clean up enhanced PPG for third generation devices
                    healthApi.endReceivePPGData { endResult ->
                        println("BluetoothPlugin: Enhanced PPG ended after heart rate error: $endResult")
                    }
                } else {
                    // Clean up legacy PPG for older devices
                    repeat(3) { attempt ->
                        if (healthApi.isTakingPPGReadings()) {
                            healthApi.cancelTakePPGReadings()
                            println("BluetoothPlugin: Heart rate error cleanup - PPG cancel attempt ${attempt + 1}")
                            Thread.sleep(100)
                        }
                    }
                    healthApi.setOnPGReadingsListener(null)
                }
                println("BluetoothPlugin: PPG listener cleared after heart rate error")
            } catch (cleanupError: Exception) {
                println("BluetoothPlugin: Error during heart rate error cleanup: ${cleanupError.message}")
            }
            
            // Cancel timeout
            heartRateTimeoutRunnable?.let { runnable ->
                mainHandler.removeCallbacks(runnable)
                heartRateTimeoutRunnable = null
            }
            
            result.error("HEART_RATE_ERROR", "Failed to measure heart rate", e.message)
            isMeasuringHeartRate = false
            pendingHeartRateResult = null
            println("BluetoothPlugin: ===== HEART RATE MEASUREMENT END (ERROR) =====")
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
                updateDeviceInfo(deviceInfo)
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

    private fun isThirdGenerationDevice(): Boolean {
        return cachedDeviceGeneration?.let { it >= 3 } ?: 
               cachedProductModel?.let { it.toInt() >= 51 } ?: false
    }
    
    private fun updateDeviceInfo(deviceInfo: DeviceInfo?) {
        if (deviceInfo != null) {
            cachedDeviceGeneration = deviceInfo.generation
            cachedProductModel = deviceInfo.productModel
            println("BluetoothPlugin: Cached device info - Generation: ${deviceInfo.generation}, ProductModel: ${deviceInfo.productModel}")
        }
    }
    
    private fun processEnhancedPPGDataForHeartRate(sensorValues: Array<Int>) {
        try {
            if (sensorValues.isNotEmpty() && isMeasuringHeartRate) {
                // Initialize start time if this is the first data
                if (heartRateDataStartTime == 0L) {
                    heartRateDataStartTime = System.currentTimeMillis()
                    heartRatePPGBuffer.clear()
                    println("BluetoothPlugin: Starting heart rate data accumulation")
                }
                
                // Add new values to buffer
                heartRatePPGBuffer.addAll(sensorValues.toList())
                val elapsedTime = System.currentTimeMillis() - heartRateDataStartTime
                
                println("BluetoothPlugin: HR PPG buffer size: ${heartRatePPGBuffer.size}, elapsed: ${elapsedTime}ms")
                
                // Process data after collecting for 15 seconds (at actual ~4Hz data rate, expect ~60+ samples)
                // Note: Despite PPG_SPS_25 setting, actual data comes at ~4Hz (4 samples per second)
                if (elapsedTime >= 15000 && heartRatePPGBuffer.size >= 50) {
                    println("BluetoothPlugin: Starting heart rate calculation with ${heartRatePPGBuffer.size} samples over ${elapsedTime}ms")
                    val calculatedHeartRate = calculateHeartRateFromPPG(heartRatePPGBuffer)
                    
                    println("BluetoothPlugin: Heart rate calculation result: $calculatedHeartRate BPM")
                    if (calculatedHeartRate > 0) {
                        println("BluetoothPlugin: Enhanced PPG calculated heart rate: $calculatedHeartRate BPM")
                        
                        // Complete the heart rate measurement
                        mainHandler.post {
                            if (isMeasuringHeartRate && pendingHeartRateResult != null) {
                                pendingHeartRateResult?.success(calculatedHeartRate)
                                pendingHeartRateResult = null
                                isMeasuringHeartRate = false
                                
                                // Reset buffer and timing
                                heartRatePPGBuffer.clear()
                                heartRateDataStartTime = 0L
                                
                                // Stop enhanced PPG readings
                                try {
                                    NexRingManager.get().healthApi().endReceivePPGData { endResult ->
                                        println("BluetoothPlugin: Enhanced PPG readings ended: $endResult")
                                    }
                                } catch (e: Exception) {
                                    println("BluetoothPlugin: Error ending enhanced PPG readings: ${e.message}")
                                }
                                
                                // Cancel timeout
                                heartRateTimeoutRunnable?.let { runnable ->
                                    mainHandler.removeCallbacks(runnable)
                                    heartRateTimeoutRunnable = null
                                }
                            }
                        }
                    } else {
                        println("BluetoothPlugin: Heart rate calculation failed, continuing data collection...")
                    }
                }
            }
        } catch (e: Exception) {
            println("BluetoothPlugin: Error processing enhanced PPG data for heart rate: ${e.message}")
        }
    }
    
    private fun calculateHeartRateFromPPG(ppgData: List<Int>): Int {
        try {
            if (ppgData.size < 30) {
                println("BluetoothPlugin: Insufficient PPG data: ${ppgData.size} samples (need at least 30)")
                return 0
            }
            
            println("BluetoothPlugin: Calculating heart rate from ${ppgData.size} PPG samples")
            println("BluetoothPlugin: PPG data range: ${ppgData.minOrNull()} to ${ppgData.maxOrNull()}")
            
            // Enhanced PPG signal processing
            val filteredData = applyBandpassFilter(ppgData)
            val normalizedData = normalizeSignal(filteredData)
            val peaks = detectPeaksAdvanced(normalizedData)
            
            println("BluetoothPlugin: Detected ${peaks.size} peaks in PPG data")
            
            if (peaks.size < 3) {
                println("BluetoothPlugin: Not enough valid peaks detected: ${peaks.size} (need at least 3)")
                return 0
            }
            
            // Calculate heart rate from peak intervals
            // Actual effective sampling rate is ~4Hz (4 samples per second)
            val effectiveSampleRate = 4.0
            val intervals = mutableListOf<Double>()
            
            for (i in 1 until peaks.size) {
                val interval = (peaks[i] - peaks[i-1]).toDouble()
                // Filter out unrealistic intervals (30-200 BPM range)
                val bpm = effectiveSampleRate * 60.0 / interval
                println("BluetoothPlugin: Peak interval: $interval samples, BPM: $bpm")
                if (bpm in 30.0..200.0) {
                    intervals.add(interval)
                }
            }
            
            if (intervals.isEmpty()) {
                println("BluetoothPlugin: No valid intervals found after filtering")
                return 0
            }
            
            // Use median interval for robustness against outliers
            val sortedIntervals = intervals.sorted()
            val medianInterval = if (sortedIntervals.size % 2 == 0) {
                (sortedIntervals[sortedIntervals.size/2 - 1] + sortedIntervals[sortedIntervals.size/2]) / 2.0
            } else {
                sortedIntervals[sortedIntervals.size/2]
            }
            
            val heartRate = (effectiveSampleRate * 60.0 / medianInterval).toInt()
            
            println("BluetoothPlugin: Advanced PPG - Peaks: ${peaks.size}, Valid intervals: ${intervals.size}, Median interval: $medianInterval, HR: $heartRate")
            
            return if (heartRate in 50..180) heartRate else 0
            
        } catch (e: Exception) {
            println("BluetoothPlugin: Error in advanced heart rate calculation: ${e.message}")
            return 0
        }
    }
    
    private fun applyBandpassFilter(data: List<Int>): List<Double> {
        // Simple bandpass filter for heart rate frequencies (0.5-4 Hz)
        val result = mutableListOf<Double>()
        val windowSize = 5
        
        for (i in data.indices) {
            val start = maxOf(0, i - windowSize/2)
            val end = minOf(data.size, i + windowSize/2 + 1)
            val average = data.subList(start, end).average()
            result.add(data[i] - average) // High-pass component
        }
        
        // Apply low-pass smoothing
        val smoothed = mutableListOf<Double>()
        for (i in result.indices) {
            val start = maxOf(0, i - 2)
            val end = minOf(result.size, i + 3)
            smoothed.add(result.subList(start, end).average())
        }
        
        return smoothed
    }
    
    private fun normalizeSignal(data: List<Double>): List<Double> {
        val mean = data.average()
        val variance = data.map { (it - mean) * (it - mean) }.average()
        val stdDev = kotlin.math.sqrt(variance)
        
        return if (stdDev > 0) {
            data.map { (it - mean) / stdDev }
        } else {
            data
        }
    }
    
    private fun detectPeaksAdvanced(data: List<Double>): List<Int> {
        val peaks = mutableListOf<Int>()
        val minPeakDistance = 2 // Minimum 0.5 seconds between peaks at 4Hz effective rate
        val threshold = 0.2 // Lower threshold for normalized data
        
        println("BluetoothPlugin: Peak detection on ${data.size} samples")
        println("BluetoothPlugin: Data range: ${data.minOrNull()} to ${data.maxOrNull()}")
        
        for (i in 1 until data.size - 1) {
            if (data[i] > data[i-1] && data[i] > data[i+1] && data[i] > threshold) {
                // Check minimum distance from last peak
                if (peaks.isEmpty() || i - peaks.last() >= minPeakDistance) {
                    // Additional validation: check if it's a significant peak
                    val localMax = data.subList(maxOf(0, i-3), minOf(data.size, i+4)).maxOrNull() ?: 0.0
                    if (data[i] >= localMax * 0.7) { // Must be at least 70% of local maximum
                        peaks.add(i)
                        println("BluetoothPlugin: Peak found at index $i, value: ${data[i]}")
                    }
                }
            }
        }
        
        println("BluetoothPlugin: Peak detection - Found ${peaks.size} peaks: $peaks")
        return peaks
    }
    
    
    
    

    private fun resetMeasurementFlags(result: Result) {
        try {
            println("BluetoothPlugin: Resetting measurement flags")
            
            // First, force stop any ongoing PPG readings
            try {
                val healthApi = NexRingManager.get().healthApi()
                if (healthApi.isTakingPPGReadings()) {
                    println("BluetoothPlugin: Force stopping PPG readings during reset...")
                    repeat(5) { attempt ->
                        healthApi.cancelTakePPGReadings()
                        println("BluetoothPlugin: Reset - PPG cancel attempt ${attempt + 1}")
                        Thread.sleep(100)
                    }
                    healthApi.setOnPGReadingsListener(null)
                    println("BluetoothPlugin: PPG readings force stopped and listener cleared")
                }
            } catch (e: Exception) {
                println("BluetoothPlugin: Error force stopping PPG readings: ${e.message}")
            }
            
            // Cancel any pending timeouts
            spo2TimeoutRunnable?.let { runnable ->
                mainHandler.removeCallbacks(runnable)
                spo2TimeoutRunnable = null
                println("BluetoothPlugin: SpO2 timeout cancelled during reset")
            }
            
            heartRateTimeoutRunnable?.let { runnable ->
                mainHandler.removeCallbacks(runnable)
                heartRateTimeoutRunnable = null
                println("BluetoothPlugin: Heart rate timeout cancelled during reset")
            }
            
            // Clear all flags and results
            isGettingTemperature = false
            isMeasuringSpO2 = false
            isMeasuringHeartRate = false
            pendingSpO2Result = null
            pendingHeartRateResult = null
            
            println("BluetoothPlugin: All measurement flags, results, and PPG readings cleared")
            result.success(true)
        } catch (e: Exception) {
            println("BluetoothPlugin: Error resetting measurement flags: ${e.message}")
            result.error("RESET_ERROR", "Failed to reset measurement flags", e.message)
        }
    }
    
    // OnPPGReadingsListener implementation for real measurement callbacks
    override fun onTakePPGReadingsStarted() {
        println("BluetoothPlugin: PPG readings started")
    }
    
    override fun onTakePPGReadingsCanceled() {
        println("BluetoothPlugin: PPG readings canceled")
        
        mainHandler.post {
            // Handle cancellation for both SpO2 and heart rate
            if (isMeasuringSpO2 && pendingSpO2Result != null) {
                pendingSpO2Result?.error("CANCELLED", "SpO2 measurement was cancelled", null)
                pendingSpO2Result = null
                isMeasuringSpO2 = false
            }
            
            if (isMeasuringHeartRate && pendingHeartRateResult != null) {
                pendingHeartRateResult?.error("CANCELLED", "Heart rate measurement was cancelled", null)
                pendingHeartRateResult = null
                isMeasuringHeartRate = false
            }
        }
    }
    
    override fun onCallbackPPGReadings(state: Int, spo2: Int?, heartRate: Int, hrv: Int) {
        println("BluetoothPlugin: Legacy PPG reading callback - State: $state, SpO2: $spo2, HR: $heartRate, HRV: $hrv")
        
        // For SpO2 measurement, we use legacy API even on third generation devices
        // For heart rate measurement, we use enhanced API on third generation devices
        if (isThirdGenerationDevice() && !isMeasuringSpO2) {
            println("BluetoothPlugin: Ignoring legacy PPG callback for third generation device (heart rate uses enhanced API)")
            return
        }
        
        mainHandler.post {
            // Check if we have valid readings (state indicates valid data)
            if (state == STATE_TAKING_READINGS_VALID) {
                // Handle one-time measurements only (no interval-based handling)
                if (isMeasuringSpO2 || isMeasuringHeartRate) {
                    println("BluetoothPlugin: Valid PPG readings received - STOPPING AGGRESSIVELY")
                    
                    // AGGRESSIVELY stop PPG readings to prevent more callbacks
                    val healthApi = NexRingManager.get().healthApi()
                    try {
                        // Try to stop multiple times to ensure it works
                        repeat(3) { attempt ->
                            if (healthApi.isTakingPPGReadings()) {
                                healthApi.cancelTakePPGReadings()
                                println("BluetoothPlugin: PPG readings cancel attempt ${attempt + 1}")
                                Thread.sleep(100) // Small delay between attempts
                            }
                        }
                        
                        // Clear the listener to completely stop callbacks
                        healthApi.setOnPGReadingsListener(null)
                        println("BluetoothPlugin: PPG listener cleared aggressively")
                        
                        // Final check
                        if (healthApi.isTakingPPGReadings()) {
                            println("BluetoothPlugin: WARNING: PPG readings still active after aggressive stop")
                        } else {
                            println("BluetoothPlugin: PPG readings successfully stopped after valid result")
                        }
                    } catch (e: Exception) {
                        println("BluetoothPlugin: Error stopping PPG readings aggressively: ${e.message}")
                    }
                    
                    // Handle SpO2 result if we have a pending callback
                    if (isMeasuringSpO2 && pendingSpO2Result != null) {
                        println("BluetoothPlugin: Processing SpO2 measurement result...")
                        
                        // Cancel the timeout since we got a result
                        spo2TimeoutRunnable?.let { 
                            mainHandler.removeCallbacks(it)
                            spo2TimeoutRunnable = null
                            println("BluetoothPlugin: SpO2 timeout cancelled - got result")
                        }
                        
                        if (spo2 != null) {
                            println("BluetoothPlugin: Returning real SpO2 measurement: $spo2%")
                            pendingSpO2Result?.success(spo2)
                        } else {
                            println("BluetoothPlugin: SpO2 measurement returned null - this shouldn't happen with takePPGReadings(false)")
                            pendingSpO2Result?.error("SPO2_ERROR", "SpO2 measurement returned null value", null)
                        }
                        
                        // Clear the pending result and flag
                        pendingSpO2Result = null
                        isMeasuringSpO2 = false
                        println("BluetoothPlugin: SpO2 measurement complete, flags cleared")
                        return@post // Exit early to prevent processing heart rate logic
                    }
                    
                    // Handle heart rate result if we have a pending callback
                    if (isMeasuringHeartRate && pendingHeartRateResult != null) {
                        println("BluetoothPlugin: Processing heart rate measurement result...")
                        
                        // Cancel the timeout since we got a result
                        heartRateTimeoutRunnable?.let { 
                            mainHandler.removeCallbacks(it)
                            heartRateTimeoutRunnable = null
                            println("BluetoothPlugin: Heart rate timeout cancelled - got result")
                        }
                        
                        println("BluetoothPlugin: Returning real heart rate measurement: $heartRate BPM")
                        println("BluetoothPlugin: Note: SpO2 is null as expected for heart-rate-only measurement: $spo2")
                        pendingHeartRateResult?.success(heartRate)
                        
                        // Clear the pending result and flag
                        pendingHeartRateResult = null
                        isMeasuringHeartRate = false
                        println("BluetoothPlugin: Heart rate measurement complete, flags cleared")
                        return@post // Exit early
                    }
                } else {
                    // No interval-based measurements - device handles this automatically
                    println("BluetoothPlugin: PPG reading received but no pending measurement - ignoring")
                }
            } else {
                println("BluetoothPlugin: PPG readings state not valid yet: $state")
            }
        }
    }
    
    override fun onOutputRawData(raw: Int) {
        // Not used for our implementation
    }
    
    override fun onOutputRawData(ir: Int, red: Int) {
        // This callback provides dual-LED raw data for SpO2 measurement
        // It's called when using takePPGReadings(false) with enhanced PPG params enabled
        // The legacy API provides BOTH RED and INFRARED data simultaneously in each callback
        if (isMeasuringSpO2) {
            println("BluetoothPlugin: Dual-LED raw data received - IR: $ir, RED: $red")
            
            // Add BOTH RED and INFRARED data to their respective buffers
            // The legacy API provides dual-LED data in parallel, not sequentially
            enhancedSpO2BufferRed.add(red)
            enhancedSpO2BufferInfrared.add(ir)
            
            println("BluetoothPlugin: Added dual-LED data - RED buffer: ${enhancedSpO2BufferRed.size}, IR buffer: ${enhancedSpO2BufferInfrared.size}")
        }
    }
    
    override fun onTakePPGReadingsError(errorCode: Int) {
        println("BluetoothPlugin: PPG readings error: $errorCode")
        
        mainHandler.post {
            val errorMessage = when (errorCode) {
                1 -> "Command executed failed"
                2 -> "OEM certification failed"
                3 -> "Ring is actively measuring"
                4 -> "Ring is in workout mode"
                5 -> "Ring is performing APP-initiated measurement"
                6 -> "Parameter error"
                else -> "Unknown error code: $errorCode"
            }
            
            // Handle SpO2 error
            if (isMeasuringSpO2 && pendingSpO2Result != null) {
                pendingSpO2Result?.error("SPO2_ERROR", "PPG reading failed: $errorMessage", null)
                pendingSpO2Result = null
                isMeasuringSpO2 = false
            }
            
            // Handle heart rate error
            if (isMeasuringHeartRate && pendingHeartRateResult != null) {
                pendingHeartRateResult?.error("HEART_RATE_ERROR", "PPG reading failed: $errorMessage", null)
                pendingHeartRateResult = null
                isMeasuringHeartRate = false
            }
        }
    }

    // ==================== WORKOUT MODE IMPLEMENTATION ====================
    
    private fun startWorkoutMode(call: MethodCall, result: Result) {
        var resultSubmitted = false
        
        try {
            println("BluetoothPlugin: Starting workout mode...")
            
            // Check if device is connected
            if (bluetoothGatt == null) {
                println("BluetoothPlugin: No device connected for workout mode")
                if (!resultSubmitted) {
                    result.error("WORKOUT_ERROR", "No device connected", null)
                    resultSubmitted = true
                }
                return
            }
            
            // Check if SDK is available
            if (NexRingManager.get() == null) {
                println("BluetoothPlugin: NexRingManager not available")
                if (!resultSubmitted) {
                    result.error("WORKOUT_ERROR", "SDK not available", null)
                    resultSubmitted = true
                }
                return
            }
            
            // Get parameters from Flutter
            val interval = call.argument<Int>("interval") ?: 30
            val duration = call.argument<Int>("duration") ?: 60
            val isRunning = call.argument<Boolean>("isRunning") ?: false
            
            println("BluetoothPlugin: Workout mode parameters - interval: ${interval}s, duration: ${duration}min, isRunning: $isRunning")
            println("BluetoothPlugin: Parameter validation:")
            println("BluetoothPlugin: - interval valid (10-180): ${interval in 10..180}")
            println("BluetoothPlugin: - duration valid (5-180): ${duration in 5..180}")
            println("BluetoothPlugin: - isRunning type: ${isRunning::class.simpleName}")
            
            // Validate parameters
            if (interval < 10 || interval > 180) {
                if (!resultSubmitted) {
                    result.error("WORKOUT_ERROR", "Invalid interval: must be between 10-180 seconds", null)
                    resultSubmitted = true
                }
                return
            }
            
            if (duration < 5 || duration > 180) {
                if (!resultSubmitted) {
                    result.error("WORKOUT_ERROR", "Invalid duration: must be between 5-180 minutes", null)
                    resultSubmitted = true
                }
                return
            }
            
            // Ensure SDK is properly set up
            if (!NexRingManager.get().isRingServiceRegistered()) {
                println("BluetoothPlugin: Ring service not registered, attempting to register...")
                NexRingManager.get().registerRingService()
            }
            
            // Check device info before starting workout
            NexRingManager.get().deviceApi().getDeviceInfo { deviceInfo ->
                updateDeviceInfo(deviceInfo)
                println("BluetoothPlugin: Device Info before workout start:")
                println("BluetoothPlugin: - MAC: ${deviceInfo.bluetoothAddress}")
                println("BluetoothPlugin: - Firmware: ${deviceInfo.firmwareVersion}")
                println("BluetoothPlugin: - Support Workout Mode: ${deviceInfo.supportWorkoutMode}")
                println("BluetoothPlugin: - Product Model: ${deviceInfo.productModel}")
                println("BluetoothPlugin: - Generation: ${deviceInfo.generation}")
            }
            
            // Check if health API is available
            val healthApi = NexRingManager.get().healthApi()
            if (healthApi == null) {
                println("BluetoothPlugin: Health API not available")
                if (!resultSubmitted) {
                    result.error("WORKOUT_ERROR", "Health API not available", null)
                    resultSubmitted = true
                }
                return
            }
            
            // Check if device is taking readings before starting workout mode
            val isTakingReadingsBefore = healthApi.isTakingPPGReadings()
            println("BluetoothPlugin: Device taking PPG readings before workout mode: $isTakingReadingsBefore")
            
            // Cancel any ongoing PPG measurements before starting workout mode
            if (isTakingReadingsBefore) {
                println("BluetoothPlugin: Canceling ongoing PPG readings before workout mode")
                healthApi.cancelTakePPGReadings()
            }
            
            // Ensure device is ready for workout mode
            println("BluetoothPlugin: Ensuring device is ready for workout mode...")
            
            // Wait a moment for any ongoing operations to complete
            try {
                Thread.sleep(1000) // Wait 1 second
                println("BluetoothPlugin: Device ready check completed")
            } catch (e: InterruptedException) {
                println("BluetoothPlugin: Interrupted while waiting for device readiness")
            }
            
            // Start workout mode using SDK
            println("BluetoothPlugin: Calling SDK startWorkoutMode with interval=$interval, duration=$duration, isRunning=$isRunning")
            println("BluetoothPlugin: Device connected: ${bluetoothGatt != null}")
            println("BluetoothPlugin: Ring service registered: ${NexRingManager.get().isRingServiceRegistered()}")
            println("BluetoothPlugin: Health API available: ${healthApi != null}")
            
            // Set a timeout for the workout start operation
            val workoutStartTimeout = Timer()
            workoutStartTimeout.schedule(object : TimerTask() {
                override fun run() {
                    mainHandler.post {
                        if (!resultSubmitted) {
                            println("BluetoothPlugin: Workout start timeout - SDK call did not respond")
                            result.error("WORKOUT_ERROR", "Workout start timeout - SDK call did not respond", null)
                            resultSubmitted = true
                        }
                    }
                }
            }, 10000) // 10 second timeout
            
            println("BluetoothPlugin: About to call SDK startWorkoutMode...")
            healthApi.startWorkoutMode(
                interval,
                duration,
                isRunning
            ) { resultCode ->
                println("BluetoothPlugin: SDK startWorkoutMode callback received with resultCode: $resultCode")
                mainHandler.post {
                    // Cancel the timeout since we got a response
                    workoutStartTimeout.cancel()
                    
                    if (!resultSubmitted) {
                        when (resultCode) {
                            0 -> {
                                println("BluetoothPlugin: Workout mode started successfully")
                                println("BluetoothPlugin: Workout mode active - device will now record data at ${interval}s intervals for ${duration} minutes")
                                println("BluetoothPlugin: Workout type: ${if (isRunning) "Running" else "Walking"}")
                                
                                // Verify workout mode is actually active
                                println("BluetoothPlugin: Verifying workout mode is active...")
                                val isTakingReadings = healthApi.isTakingPPGReadings()
                                println("BluetoothPlugin: Device taking PPG readings after workout start: $isTakingReadings")
                                
                                // Set up workout data listener to capture real-time data
                                setupWorkoutDataListener()
                                
                                result.success(true)
                            }
                            1 -> {
                                println("BluetoothPlugin: Workout mode failed - command failed")
                                result.error("WORKOUT_ERROR", "Command failed", "Error code: 1")
                            }
                            2 -> {
                                println("BluetoothPlugin: Workout mode failed - OEM auth failed")
                                result.error("WORKOUT_ERROR", "OEM authentication failed", "Error code: 2")
                            }
                            3 -> {
                                println("BluetoothPlugin: Workout mode failed - ring is measuring")
                                result.error("WORKOUT_ERROR", "Ring is actively measuring", "Error code: 3")
                            }
                            4 -> {
                                println("BluetoothPlugin: Workout mode failed - already in workout mode")
                                result.error("WORKOUT_ERROR", "Ring is already in workout mode", "Error code: 4")
                            }
                            5 -> {
                                println("BluetoothPlugin: Workout mode failed - app-initiated measurement")
                                result.error("WORKOUT_ERROR", "Ring is performing app-initiated measurement", "Error code: 5")
                            }
                            6 -> {
                                println("BluetoothPlugin: Workout mode failed - parameter error")
                                result.error("WORKOUT_ERROR", "Parameter error", "Error code: 6")
                            }
                            else -> {
                                println("BluetoothPlugin: Workout mode failed - unknown error: $resultCode")
                                result.error("WORKOUT_ERROR", "Unknown error", "Error code: $resultCode")
                            }
                        }
                        resultSubmitted = true
                    }
                }
            }
            
        } catch (e: Exception) {
            println("BluetoothPlugin: Error starting workout mode: ${e.message}")
            if (!resultSubmitted) {
                result.error("WORKOUT_ERROR", "Failed to start workout mode", e.message)
                resultSubmitted = true
            }
        }
    }
    
    private fun setupWorkoutDataListener() {
        try {
            println("BluetoothPlugin: Setting up workout data listener...")
            
            // Track workout start time for later data retrieval
            val workoutStartTime = System.currentTimeMillis()
            println("BluetoothPlugin: Workout started at: ${java.text.SimpleDateFormat("HH:mm:ss", java.util.Locale.getDefault()).format(java.util.Date(workoutStartTime))}")
            
            // Store workout start time for later use in endWorkoutMode
            workoutStartTimestamp = workoutStartTime
            
            // Set up device activity monitoring only (no data polling during workout)
            setupDeviceActivityMonitoring()
            
            println("BluetoothPlugin: Workout data listener set up - will monitor device activity during workout")
            println("BluetoothPlugin: Workout data will be retrieved after workout ends and sync completes")
            
        } catch (e: Exception) {
            println("BluetoothPlugin: Error setting up workout data listener: ${e.message}")
        }
    }
    
    private fun setupDeviceActivityMonitoring() {
        try {
            println("BluetoothPlugin: Setting up device activity monitoring...")
            
            // Monitor device activity every 10 seconds
            val deviceActivityTimer = Timer()
            deviceActivityTimer.scheduleAtFixedRate(object : TimerTask() {
                override fun run() {
                    try {
                        // Check if device is connected and active
                        if (bluetoothGatt != null) {
                            println("BluetoothPlugin: Device Status - Connected: true, GATT: ${bluetoothGatt != null}")
                            
                            // Check if device is taking readings
                            val isTakingReadings = NexRingManager.get().healthApi().isTakingPPGReadings()
                            println("BluetoothPlugin: Device Activity - Taking PPG readings: $isTakingReadings")
                            
                            // Get device info to verify it's the correct device
                            NexRingManager.get().deviceApi().getDeviceInfo { deviceInfo ->
                                updateDeviceInfo(deviceInfo)
                                println("BluetoothPlugin: Device Info - MAC: ${deviceInfo.bluetoothAddress}, Firmware: ${deviceInfo.firmwareVersion}")
                                println("BluetoothPlugin: Device Info - Support Workout Mode: ${deviceInfo.supportWorkoutMode}")
                            }
                            
                        } else {
                            println("BluetoothPlugin: Device Status - Connected: false")
                        }
                        
                    } catch (e: Exception) {
                        println("BluetoothPlugin: Error in device activity monitoring: ${e.message}")
                    }
                }
            }, 10000, 10000) // Check every 10 seconds
            
            println("BluetoothPlugin: Device activity monitoring set up")
            
        } catch (e: Exception) {
            println("BluetoothPlugin: Error setting up device activity monitoring: ${e.message}")
        }
    }
    
    private fun endWorkoutMode(result: Result) {
        var resultSubmitted = false
        
        try {
            println("BluetoothPlugin: Ending workout mode...")
            
            // Check if SDK is available
            if (NexRingManager.get() == null) {
                println("BluetoothPlugin: NexRingManager not available")
                if (!resultSubmitted) {
                    result.error("WORKOUT_ERROR", "SDK not available", null)
                    resultSubmitted = true
                }
                return
            }
            
            // Check if health API is available
            val healthApi = NexRingManager.get().healthApi()
            if (healthApi == null) {
                println("BluetoothPlugin: Health API not available")
                if (!resultSubmitted) {
                    result.error("WORKOUT_ERROR", "Health API not available", null)
                    resultSubmitted = true
                }
                return
            }
            
            // Set up workout stop listener BEFORE calling endWorkoutMode
            println("BluetoothPlugin: Setting up workout stop listener...")
            var workoutStopCallbackReceived = false
            
            // Use sleep API for workout stop (as per SDK documentation)
            NexRingManager.get().sleepApi().setOnSleepDataLoadListener(object : OnSleepDataLoadListener {
                override fun onOutputNewSleepData(sleepData: ArrayList<SleepData>?) {
                    println("BluetoothPlugin: New sleep data received during workout stop")
                }
                
                override fun onSyncDataFromDevice(state: Int, progress: Int) {
                    println("BluetoothPlugin: Workout stop sync state: $state, progress: $progress")
                    
                    when (state) {
                        LOAD_DATA_STATE_START -> {
                            println("BluetoothPlugin: Workout stop sync started")
                        }
                        LOAD_DATA_STATE_PROGRESSING -> {
                            println("BluetoothPlugin: Workout stop sync progress: $progress%")
                        }
                        LOAD_DATA_STATE_COMPLETED -> {
                            println("BluetoothPlugin: Workout stop sync completed successfully")
                            workoutStopCallbackReceived = true
                            
                            // Now retrieve the workout data
                            val workoutEndTime = System.currentTimeMillis()
                            val workoutStartTs = workoutStartTimestamp ?: (workoutEndTime - (5 * 60 * 1000))
                            val workoutDuration = (workoutEndTime - workoutStartTs) / 1000
                            println("BluetoothPlugin: Workout duration: ${workoutDuration}s")
                            println("BluetoothPlugin: Workout time range: ${workoutStartTs} to ${workoutEndTime}")
                            
                            // Retrieve and send workout data to Flutter
                            fetchWorkoutDataAndSendToFlutter(workoutStartTs, workoutEndTime) { success ->
                                mainHandler.post {
                                    if (!resultSubmitted) {
                                        if (success) {
                                            println("BluetoothPlugin: Workout data retrieved and sent to Flutter")
                                            result.success(true)
                                        } else {
                                            println("BluetoothPlugin: Failed to retrieve workout data")
                                            result.success(true) // Still allow new workouts
                                        }
                                        resultSubmitted = true
                                    }
                                }
                            }
                        }
                    }
                }
                
                override fun onSyncDataError(errorCode: Int) {
                    println("BluetoothPlugin: Workout stop sync error: $errorCode")
                    workoutStopCallbackReceived = true
                    mainHandler.post {
                        if (!resultSubmitted) {
                            println("BluetoothPlugin: Workout stop sync failed, but allowing new workouts")
                            result.success(true) // Still allow new workouts
                            resultSubmitted = true
                        }
                    }
                }
            })
            
            // End workout mode using health API (correct API)
            println("BluetoothPlugin: Calling SDK endWorkoutMode via health API")
            healthApi.endWorkoutMode { resultCode ->
                mainHandler.post {
                    println("BluetoothPlugin: SDK endWorkoutMode callback received with resultCode: $resultCode")
                    
                    if (!resultSubmitted) {
                        when (resultCode) {
                            0 -> {
                                println("BluetoothPlugin: Workout mode ended successfully")
                                println("BluetoothPlugin: Workout session completed - data has been recorded on device")
                                
                                // Start the sync process to retrieve workout data
                                println("BluetoothPlugin: Starting sync to retrieve workout data...")
                                NexRingManager.get().sleepApi().syncDataFromDev()
                                
                                // Set a timeout for the sync process
                                mainHandler.postDelayed({
                                    if (!workoutStopCallbackReceived && !resultSubmitted) {
                                        println("BluetoothPlugin: Workout stop sync timeout, assuming success")
                                        workoutStopCallbackReceived = true
                                        
                                        val workoutEndTime = System.currentTimeMillis()
                                        val workoutStartTs = workoutStartTimestamp ?: (workoutEndTime - (5 * 60 * 1000))
                                        fetchWorkoutDataAndSendToFlutter(workoutStartTs, workoutEndTime) { success ->
                                            mainHandler.post {
                                                if (!resultSubmitted) {
                                                    if (success) {
                                                        println("BluetoothPlugin: Workout data retrieved after timeout")
                                                        result.success(true)
                                                    } else {
                                                        println("BluetoothPlugin: Failed to retrieve workout data after timeout")
                                                        result.success(true) // Still allow new workouts
                                                    }
                                                    resultSubmitted = true
                                                }
                                            }
                                        }
                                    }
                                }, 15000) // 15 second timeout for sync
                            }
                            1 -> {
                                println("BluetoothPlugin: End workout mode failed - command failed")
                                result.error("WORKOUT_ERROR", "Command failed", "Error code: 1")
                                resultSubmitted = true
                            }
                            2 -> {
                                println("BluetoothPlugin: End workout mode failed - OEM auth failed")
                                result.error("WORKOUT_ERROR", "OEM authentication failed", "Error code: 2")
                                resultSubmitted = true
                            }
                            3 -> {
                                println("BluetoothPlugin: End workout mode failed - ring is measuring")
                                result.error("WORKOUT_ERROR", "Ring is actively measuring", "Error code: 3")
                                resultSubmitted = true
                            }
                            4 -> {
                                println("BluetoothPlugin: End workout mode failed - already in workout mode")
                                result.error("WORKOUT_ERROR", "Ring is already in workout mode", "Error code: 4")
                                resultSubmitted = true
                            }
                            5 -> {
                                println("BluetoothPlugin: End workout mode failed - app-initiated measurement")
                                result.error("WORKOUT_ERROR", "Ring is performing app-initiated measurement", "Error code: 5")
                                resultSubmitted = true
                            }
                            6 -> {
                                println("BluetoothPlugin: End workout mode failed - parameter error")
                                result.error("WORKOUT_ERROR", "Parameter error", "Error code: 6")
                                resultSubmitted = true
                            }
                            else -> {
                                println("BluetoothPlugin: End workout mode failed - unknown error: $resultCode")
                                result.error("WORKOUT_ERROR", "Unknown error", "Error code: $resultCode")
                                resultSubmitted = true
                            }
                        }
                    }
                }
            }
            
        } catch (e: Exception) {
            println("BluetoothPlugin: Error ending workout mode: ${e.message}")
            if (!resultSubmitted) {
                result.error("WORKOUT_ERROR", "Failed to end workout mode", e.message)
                resultSubmitted = true
            }
        }
    }
    
    private fun implementWorkoutDataRetrieval(startTs: Long, endTs: Long, callback: (Boolean) -> Unit) {
        try {
            println("BluetoothPlugin: Implementing proper workout data retrieval chain...")
            println("BluetoothPlugin: Time range: $startTs to $endTs")
            
            // Check if device is connected for sync
            if (bluetoothGatt == null) {
                println("BluetoothPlugin: No device connected for sync, but workout ended successfully")
                callback(true)
                return
            }
            
            // Set up sync listener to track completion
            var syncCompleted = false
            var syncError = false
            
            // Use sleep API for sync (workout data is synced through the same mechanism)
            NexRingManager.get().sleepApi().setOnSleepDataLoadListener(object : OnSleepDataLoadListener {
                override fun onOutputNewSleepData(sleepData: ArrayList<SleepData>?) {
                    println("BluetoothPlugin: New sleep data received during sync")
                }
                
                override fun onSyncDataFromDevice(state: Int, progress: Int) {
                    println("BluetoothPlugin: Sync state: $state, progress: $progress")
                    
                    when (state) {
                        LOAD_DATA_STATE_START -> {
                            println("BluetoothPlugin: Sync started - retrieving workout data from device")
                        }
                        LOAD_DATA_STATE_PROGRESSING -> {
                            println("BluetoothPlugin: Sync in progress: $progress% - downloading workout data")
                        }
                        LOAD_DATA_STATE_COMPLETED -> {
                            println("BluetoothPlugin: Sync completed successfully")
                            println("BluetoothPlugin: All workout data has been downloaded from device")
                            println("BluetoothPlugin: Data is now available for retrieval via getWorkoutData()")
                            syncCompleted = true
                            mainHandler.post {
                                // After sync completes, retrieve workout data and send to Flutter
                                fetchWorkoutDataAndSendToFlutter(startTs, endTs, callback)
                            }
                        }
                    }
                }
                
                override fun onSyncDataError(errorCode: Int) {
                    println("BluetoothPlugin: Sync error: $errorCode")
                    syncError = true
                    mainHandler.post {
                        // Even if sync fails, we should allow new workouts to start
                        println("BluetoothPlugin: Sync failed but allowing new workouts to start")
                        callback(true)
                    }
                }
            })
            
            // Start sync (workout data is synced through the same mechanism as sleep data)
            println("BluetoothPlugin: Starting syncDataFromDev() to retrieve workout data from device")
            NexRingManager.get().sleepApi().syncDataFromDev()
            
            // Set a timeout in case sync doesn't complete
            mainHandler.postDelayed({
                if (!syncCompleted && !syncError) {
                    println("BluetoothPlugin: Workout sync timeout, allowing new workouts to start")
                    callback(true)
                }
            }, 10000) // 10 second timeout
            
        } catch (e: Exception) {
            println("BluetoothPlugin: Error implementing workout data retrieval: ${e.message}")
            // Even if sync fails, allow new workouts to start
            callback(true)
        }
    }
    
    private fun fetchWorkoutDataAndSendToFlutter(startTs: Long, endTs: Long, callback: (Boolean) -> Unit) {
        try {
            println("BluetoothPlugin: Fetching workout data and sending to Flutter...")
            println("BluetoothPlugin: Querying workout data from $startTs to $endTs")
            println("BluetoothPlugin: Device MAC: ${connectedDevice ?: "null"}")
            
            // Use sleep API to get workout data with correct callback signature
            NexRingManager.get().sleepApi().getWorkoutData(connectedDevice ?: "", startTs, endTs) { workoutPair ->
                workoutPair?.let { (statistics, workoutList) ->
                    println("BluetoothPlugin: SUCCESS! Retrieved ${workoutList.size} workout data points")
                    println("BluetoothPlugin: Statistics - Avg HR: ${statistics.avg}, Max HR: ${statistics.max}, Min HR: ${statistics.min}")
                    
                    // Log each workout data point
                    workoutList.forEachIndexed { i, entry ->
                        val time = java.text.SimpleDateFormat("HH:mm:ss", java.util.Locale.getDefault())
                            .format(java.util.Date(entry.ts))
                        println("BluetoothPlugin: Point $i - $time, HR=${entry.hr}, steps=${entry.steps}")
                    }
                    
                    // Build Flutter-compatible payload
                    val payload = mutableMapOf<String, Any>()
                    
                    // Add statistics
                    payload["statistics"] = mapOf(
                        "avg" to statistics.avg,
                        "max" to statistics.max,
                        "min" to statistics.min
                    )
                    
                    // Add workout data entries
                    val entries = workoutList.map { entry ->
                        mapOf(
                            "ts" to entry.ts,
                            "hr" to entry.hr,
                            "steps" to entry.steps
                        )
                    }
                    payload["entries"] = entries
                    
                    // Send to Flutter via method channel
                    mainHandler.post {
                        println("BluetoothPlugin: Sending workout data to Flutter: ${entries.size} entries")
                        methodChannel.invokeMethod("onWorkoutData", payload)
                    }
                    
                    callback(true)
                } ?: run {
                    println("BluetoothPlugin: No workout data found after sync")
                    println("BluetoothPlugin: This could mean:")
                    println("BluetoothPlugin: 1. Device didn't record any workout data")
                    println("BluetoothPlugin: 2. Workout mode wasn't started properly")
                    println("BluetoothPlugin: 3. Device needs more time to process data")
                    
                    // Send null to Flutter to indicate no data
                    mainHandler.post {
                        methodChannel.invokeMethod("onWorkoutData", null)
                    }
                    
                    callback(true) // Still allow new workouts
                }
            }
            
        } catch (e: Exception) {
            println("BluetoothPlugin: Error fetching workout data: ${e.message}")
            callback(false)
        }
    }
    
    private fun getWorkoutData(call: MethodCall, result: Result) {
        var resultSubmitted = false
        
        try {
            println("BluetoothPlugin: Getting workout data...")
            
            // Check if SDK is available
            if (NexRingManager.get() == null) {
                println("BluetoothPlugin: NexRingManager not available")
                if (!resultSubmitted) {
                    result.error("WORKOUT_ERROR", "SDK not available", null)
                    resultSubmitted = true
                }
                return
            }
            
            // Get parameters
            val btMac = call.argument<String>("btMac")
            val startTs = call.argument<Long>("startTs")
            val endTs = call.argument<Long>("endTs")
            
            if (startTs == null || endTs == null) {
                println("BluetoothPlugin: Missing required parameters for getWorkoutData")
                if (!resultSubmitted) {
                    result.error("WORKOUT_ERROR", "Missing required parameters", null)
                    resultSubmitted = true
                }
                return
            }
            
            println("BluetoothPlugin: Getting workout data for device: $btMac, from $startTs to $endTs")
            
            // Get workout data using SDK (device connection not required per SDK docs)
            NexRingManager.get().sleepApi().getWorkoutData(btMac ?: "", startTs, endTs) { workoutData ->
                mainHandler.post {
                    if (!resultSubmitted) {
                        if (workoutData != null) {
                            println("BluetoothPlugin: Workout data retrieved successfully")
                            
                            // Convert to Flutter-compatible format
                            val statistics = workoutData.first
                            val workoutDataList = workoutData.second
                            
                            val resultMap = mutableMapOf<String, Any>()
                            
                            // Add statistics
                            resultMap["statistics"] = mapOf(
                                "average" to statistics.avg,
                                "max" to statistics.max,
                                "min" to statistics.min
                            )
                            
                            // Add workout data
                            val workoutDataArray = workoutDataList.map { data ->
                                mapOf(
                                    "ts" to data.ts,
                                    "heartRate" to data.hr,
                                    "steps" to data.steps
                                )
                            }
                            resultMap["workoutData"] = workoutDataArray
                            
                            result.success(resultMap)
                        } else {
                            println("BluetoothPlugin: No workout data found")
                            result.success(null)
                        }
                        resultSubmitted = true
                    }
                }
            }
            
        } catch (e: Exception) {
            println("BluetoothPlugin: Error getting workout data: ${e.message}")
            if (!resultSubmitted) {
                result.error("WORKOUT_ERROR", "Failed to get workout data", e.message)
                resultSubmitted = true
            }
        }
    }
    
    private fun syncWorkoutData(result: Result) {
        var resultSubmitted = false
        
        try {
            println("BluetoothPlugin: Syncing workout data from device...")
            
            // Check if device is connected
            if (bluetoothGatt == null) {
                println("BluetoothPlugin: No device connected for syncing workout data")
                if (!resultSubmitted) {
                    result.error("WORKOUT_ERROR", "No device connected", null)
                    resultSubmitted = true
                }
                return
            }
            
            // Set up sync listener to track completion
            var syncCompleted = false
            var syncError = false
            
            NexRingManager.get().sleepApi().setOnSleepDataLoadListener(object : OnSleepDataLoadListener {
                override fun onOutputNewSleepData(sleepData: ArrayList<SleepData>?) {
                    println("BluetoothPlugin: New sleep data received during sync")
                }
                
                override fun onSyncDataFromDevice(state: Int, progress: Int) {
                    println("BluetoothPlugin: Sync state: $state, progress: $progress")
                    
                    when (state) {
                        LOAD_DATA_STATE_START -> {
                            println("BluetoothPlugin: Sync started - retrieving workout data from device")
                        }
                        LOAD_DATA_STATE_PROGRESSING -> {
                            println("BluetoothPlugin: Sync in progress: $progress% - downloading workout data")
                        }
                        LOAD_DATA_STATE_COMPLETED -> {
                            println("BluetoothPlugin: Sync completed successfully")
                            println("BluetoothPlugin: All workout data has been downloaded from device")
                            println("BluetoothPlugin: Data is now available for retrieval via getWorkoutData()")
                            syncCompleted = true
                            
                            // Now try to get workout data using the exact workout time range
                            try {
                                val deviceMac = connectedDevice ?: "EC:EA:05:14:C6:9B"
                                
                                // Use the workout start and end timestamps that were stored when workout started
                                val workoutStartTs = workoutStartTimestamp ?: (System.currentTimeMillis() - (5 * 60 * 1000))
                                val workoutEndTs = workoutStartTs + (5 * 60 * 1000) // 5 minutes duration
                                
                                println("BluetoothPlugin: Getting workout data after sync completion from $workoutStartTs to $workoutEndTs")
                                
                                NexRingManager.get().sleepApi().getWorkoutData(deviceMac, workoutStartTs, workoutEndTs) { workoutData ->
                                    mainHandler.post {
                                        if (!resultSubmitted) {
                                            if (workoutData != null) {
                                                println("BluetoothPlugin: Workout data retrieved after sync completion")
                                                
                                                // Convert to Flutter-compatible format
                                                val statistics = workoutData.first
                                                val workoutDataList = workoutData.second
                                                
                                                val resultMap = mutableMapOf<String, Any>()
                                                
                                                // Add statistics
                                                resultMap["statistics"] = mapOf(
                                                    "average" to statistics.avg,
                                                    "max" to statistics.max,
                                                    "min" to statistics.min
                                                )
                                                
                                                // Add workout data
                                                val workoutDataArray = workoutDataList.map { data ->
                                                    mapOf(
                                                        "ts" to data.ts,
                                                        "heartRate" to data.hr,
                                                        "steps" to data.steps
                                                    )
                                                }
                                                resultMap["workoutData"] = workoutDataArray
                                                
                                                // Send workout data to Flutter
                                                methodChannel.invokeMethod("onWorkoutData", resultMap)
                                                result.success(true)
                                            } else {
                                                println("BluetoothPlugin: No workout data found after sync completion")
                                                result.success(true)
                                            }
                                            resultSubmitted = true
                                        }
                                    }
                                }
                            } catch (e: Exception) {
                                println("BluetoothPlugin: Error getting workout data after sync: ${e.message}")
                                mainHandler.post {
                                    if (!resultSubmitted) {
                                        result.success(true)
                                        resultSubmitted = true
                                    }
                                }
                            }
                        }
                    }
                }
                
                override fun onSyncDataError(errorCode: Int) {
                    println("BluetoothPlugin: Sync error: $errorCode")
                    syncError = true
                    mainHandler.post {
                        if (!resultSubmitted) {
                            result.error("WORKOUT_ERROR", "Sync failed with error code: $errorCode", null)
                            resultSubmitted = true
                        }
                    }
                }
            })
            
            // First, end workout mode if it's still active
            println("BluetoothPlugin: Checking if workout mode is still active...")
            NexRingManager.get().healthApi().endWorkoutMode { endResult ->
                println("BluetoothPlugin: End workout mode result: $endResult")
                
                // Start sync after ending workout mode
                println("BluetoothPlugin: Starting sync after ending workout mode...")
                NexRingManager.get().sleepApi().syncDataFromDev()
            }
            
            // Set a timeout in case sync doesn't complete
            mainHandler.postDelayed({
                if (!syncCompleted && !syncError) {
                    println("BluetoothPlugin: Sync timeout, assuming completion")
                    if (!resultSubmitted) {
                        result.success(true)
                        resultSubmitted = true
                    }
                }
            }, 10000) // 10 second timeout
            
        } catch (e: Exception) {
            println("BluetoothPlugin: Error syncing workout data: ${e.message}")
            if (!resultSubmitted) {
                result.error("WORKOUT_ERROR", "Failed to sync workout data", e.message)
                resultSubmitted = true
            }
        }
    }

    private fun forceEndWorkoutMode(result: Result) {
        var resultSubmitted = false
        
        try {
            println("BluetoothPlugin: Force ending workout mode (no sync)...")
            
            // Check if SDK is available
            if (NexRingManager.get() == null) {
                println("BluetoothPlugin: NexRingManager not available")
                if (!resultSubmitted) {
                    result.success(false) // Return false but don't error
                    resultSubmitted = true
                }
                return
            }
            
            // Check if health API is available
            val healthApi = NexRingManager.get().healthApi()
            if (healthApi == null) {
                println("BluetoothPlugin: Health API not available")
                if (!resultSubmitted) {
                    result.success(false) // Return false but don't error
                    resultSubmitted = true
                }
                return
            }
            
            // End workout mode using SDK (without sync, device connection not required per SDK docs)
            println("BluetoothPlugin: Calling SDK endWorkoutMode (force end)")
            healthApi.endWorkoutMode { resultCode ->
                mainHandler.post {
                    if (!resultSubmitted) {
                        when (resultCode) {
                            0 -> {
                                println("BluetoothPlugin: Workout mode force ended successfully (no sync)")
                                result.success(true)
                            }
                            else -> {
                                println("BluetoothPlugin: Force end workout mode failed - error code: $resultCode")
                                result.success(false) // Return false but don't error
                            }
                        }
                        resultSubmitted = true
                    }
                }
            }
            
        } catch (e: Exception) {
            println("BluetoothPlugin: Error force ending workout mode: ${e.message}")
            if (!resultSubmitted) {
                result.success(false) // Return false but don't error
                resultSubmitted = true
            }
        }
    }

    private fun syncAllDataFromDevice(result: Result) {
        try {
            // Check if sync operation is already in progress
            if (isSyncOperationInProgress) {
                println("BluetoothPlugin: Sync operation already in progress, ignoring new request")
                result.error("SYNC_ERROR", "Sync operation already in progress", null)
                return
            }
            
            // Set sync operation lock
            isSyncOperationInProgress = true
            currentSyncResult = result
            
            // Reset the reply flag at the start of each sync operation
            hasRepliedToSync = false
            
            println("BluetoothPlugin: Starting comprehensive data sync from device...")
            println("BluetoothPlugin: Connected device: $connectedDevice")
            println("BluetoothPlugin: NexRing SDK available: ${NexRingManager.get() != null}")
            
            if (connectedDevice == null) {
                println("BluetoothPlugin: No device connected for sync")
                isSyncOperationInProgress = false
                currentSyncResult = null
                result.error("SYNC_ERROR", "No device connected", null)
                return
            }
            
            if (retrieveDataInProgress) {
                println("BluetoothPlugin: Data retrieval already in progress")
                isSyncOperationInProgress = false
                currentSyncResult = null
                if (!hasRepliedToSync) {
                    hasRepliedToSync = true
                    result.error("SYNC_ERROR", "Data retrieval already in progress", null)
                }
                return
            }
            
            // Set up sync listener to track completion
            var syncCompleted = false
            var syncError = false
            
            NexRingManager.get().sleepApi().setOnSleepDataLoadListener(object : OnSleepDataLoadListener {
                override fun onOutputNewSleepData(sleepData: ArrayList<SleepData>?) {
                    println("BluetoothPlugin: New sleep data received during sync - ${sleepData?.size ?: 0} records")
                    
                    // Send sleep data to Flutter
                    sleepData?.let { data ->
                        val sleepDataList = data.map { sleep ->
                            mapOf(
                                "startTs" to sleep.startTs,
                                "endTs" to sleep.endTs,
                                "duration" to sleep.duration,
                                "efficiency" to sleep.efficiency,
                                "hr" to sleep.hr,
                                "hrv" to sleep.hrv,
                                "rr" to sleep.rr,
                                "spo2" to sleep.spo2,
                                "hrDip" to sleep.hrDip,
                                "isNap" to sleep.isNap,
                                "sleepStages" to sleep.sleepStages.map { stage ->
                                    mapOf(
                                        "startT" to stage.startT,
                                        "endT" to stage.endT,
                                        "state" to stage.state
                                    )
                                },
                                "sleepStates" to sleep.sleepStates.map { state ->
                                    mapOf(
                                        "duration" to state.duration,
                                        "percent" to state.percent
                                    )
                                }
                            )
                        }
                        
                        // Send to Flutter via method channel
                        mainHandler.post {
                            methodChannel.invokeMethod("onSleepDataReceived", mapOf(
                                "sleepData" to sleepDataList
                            ))
                        }
                    }
                }
                
                override fun onSyncDataFromDevice(state: Int, progress: Int) {
                    println("BluetoothPlugin: Sync state: $state, progress: $progress")
                    
                    when (state) {
                        LOAD_DATA_STATE_START -> {
                            println("BluetoothPlugin: Sync started - downloading all data from device")
                            syncCompleted = false
                            syncError = false
                        }
                        LOAD_DATA_STATE_PROGRESSING -> {
                            println("BluetoothPlugin: Sync in progress: $progress% - downloading data")
                        }
                        LOAD_DATA_STATE_COMPLETED -> {
                            println("BluetoothPlugin: Sync completed successfully")
                            println("BluetoothPlugin: All data has been downloaded from device")
                            syncCompleted = true
                            
                            mainHandler.post {
                                // After sync completes, retrieve additional data and send to Flutter
                                if (!retrieveDataInProgress && !hasRepliedToSync) {
                                    retrieveAndSendAllDataToFlutter(result)
                                }
                            }
                        }
                    }
                }
                
                override fun onSyncDataError(errorCode: Int) {
                    println("BluetoothPlugin: Sync error: $errorCode")
                    syncError = true
                    mainHandler.post {
                        result.error("SYNC_ERROR", "Sync failed with error code: $errorCode", null)
                    }
                }
            })
            
            // Start sync
            println("BluetoothPlugin: Starting syncDataFromDev() to retrieve all data from device")
            NexRingManager.get().sleepApi().syncDataFromDev()
            
            // Set a timeout in case sync doesn't complete
            mainHandler.postDelayed({
                if (!syncCompleted && !syncError && !retrieveDataInProgress && !hasRepliedToSync) {
                    println("BluetoothPlugin: Sync timeout, assuming completion")
                    mainHandler.post {
                        retrieveAndSendAllDataToFlutter(result)
                    }
                } else {
                    println("BluetoothPlugin: Sync timeout handler skipped - syncCompleted: $syncCompleted, syncError: $syncError, retrieveDataInProgress: $retrieveDataInProgress, hasRepliedToSync: $hasRepliedToSync")
                }
            }, 30000) // 30 second timeout for comprehensive sync
            
        } catch (e: Exception) {
            println("BluetoothPlugin: Error syncing data: ${e.message}")
            result.error("SYNC_ERROR", "Failed to sync data", e.message)
        }
    }
    
    private fun retrieveAndSendAllDataToFlutter(result: Result) {
        // Use the current sync result if available, otherwise use the passed result
        val syncResult = currentSyncResult ?: result
        
        // Use atomic boolean to prevent multiple replies across threads
        if (retrieveDataInProgress) {
            println("BluetoothPlugin: Data retrieval already in progress, skipping")
            if (!hasRepliedToSync) {
                hasRepliedToSync = true
                syncResult.success(false)
            }
            // Release sync operation lock
            isSyncOperationInProgress = false
            currentSyncResult = null
            return
        }
        
        // Check if we've already replied to this sync operation
        if (hasRepliedToSync) {
            println("BluetoothPlugin: Already replied to sync operation, skipping")
            return
        }
        
        // Add timeout mechanism to prevent hanging
        val timeoutHandler = Handler(Looper.getMainLooper())
        val timeoutRunnable = Runnable {
            if (!hasRepliedToSync) {
                hasRepliedToSync = true
                println("BluetoothPlugin: Data retrieval timed out")
                syncResult.error("SYNC_TIMEOUT", "Data retrieval timed out", null)
                retrieveDataInProgress = false
                // Release sync operation lock
                isSyncOperationInProgress = false
                currentSyncResult = null
            }
        }
        
        // Set 30-second timeout
        timeoutHandler.postDelayed(timeoutRunnable, 30000)
        
        retrieveDataInProgress = true
        hasRepliedToSync = false // Reset for new operation
        
        try {
            println("BluetoothPlugin: Retrieving all data after sync completion...")
            
            val deviceMac = connectedDevice ?: ""
            val today = Calendar.getInstance()
            // Get data from the last 7 days to ensure we capture all readings
            val weekStart = Calendar.getInstance().apply {
                add(Calendar.DAY_OF_YEAR, -7)
                set(Calendar.HOUR_OF_DAY, 0)
                set(Calendar.MINUTE, 0)
                set(Calendar.SECOND, 0)
                set(Calendar.MILLISECOND, 0)
            }.timeInMillis
            val todayEnd = Calendar.getInstance().apply {
                set(Calendar.HOUR_OF_DAY, 23)
                set(Calendar.MINUTE, 59)
                set(Calendar.SECOND, 59)
                set(Calendar.MILLISECOND, 999)
            }.timeInMillis
            
            // Get day count
            NexRingManager.get().sleepApi().getDayCount(deviceMac) { dayCount ->
                println("BluetoothPlugin: Day count: $dayCount")
                
                // Get resting heart rate
                NexRingManager.get().sleepApi().getRhr(deviceMac, today) { rhr ->
                    println("BluetoothPlugin: Resting heart rate: $rhr")
                    
                    // Get total steps
                    NexRingManager.get().sleepApi().getTotalSteps(deviceMac, today) { steps ->
                        println("BluetoothPlugin: Total steps: $steps")
                        
                        // Get sleep data for today
                        NexRingManager.get().sleepApi().getSleepDataByDate(deviceMac, today) { sleepData ->
                            println("BluetoothPlugin: Sleep data count: ${sleepData?.size ?: 0}")
                            
                            // Get heart rate data for the last 7 days
                            NexRingManager.get().sleepApi().getHrList(deviceMac, weekStart, todayEnd) { hrData ->
                                println("BluetoothPlugin: Heart rate data count: ${hrData?.second?.size ?: 0}")
                                
                                // Get HRV data for the last 7 days
                                NexRingManager.get().sleepApi().getHrvList(deviceMac, weekStart, todayEnd) { hrvData ->
                                    println("BluetoothPlugin: HRV data count: ${hrvData?.second?.size ?: 0}")
                                    
                                    // Get SpO2 data for the last 7 days
                                    NexRingManager.get().sleepApi().getSpo2List(deviceMac, weekStart, todayEnd) { spo2Data ->
                                        println("BluetoothPlugin: SpO2 data count: ${spo2Data?.size ?: 0}")
                                        
                                        // Get respiratory rate data for the last 7 days
                                        NexRingManager.get().sleepApi().getRRList(deviceMac, weekStart, todayEnd) { rrData ->
                                            println("BluetoothPlugin: Respiratory rate data count: ${rrData?.size ?: 0}")
                                            
                                            // Get finger temperature data for the last 7 days
                                            NexRingManager.get().sleepApi().getFingerTemperatureList(deviceMac, weekStart, todayEnd) { tempData ->
                                                println("BluetoothPlugin: Temperature data count: ${tempData?.second?.size ?: 0}")
                                                
                                                // Build comprehensive data payload
                                                val payload = mutableMapOf<String, Any>()
                                                
                                                // Add basic metrics
                                                payload["dayCount"] = dayCount ?: 0
                                                payload["restingHeartRate"] = rhr ?: 0
                                                payload["totalSteps"] = steps?.value ?: 0
                                                
                                                // Add sleep data
                                                payload["sleepData"] = sleepData?.map { sleep ->
                                                    mapOf(
                                                        "startTs" to sleep.startTs,
                                                        "endTs" to sleep.endTs,
                                                        "duration" to sleep.duration,
                                                        "efficiency" to sleep.efficiency,
                                                        "hr" to sleep.hr,
                                                        "hrv" to sleep.hrv,
                                                        "rr" to sleep.rr,
                                                        "spo2" to sleep.spo2,
                                                        "hrDip" to sleep.hrDip,
                                                        "isNap" to sleep.isNap,
                                                        "sleepStages" to sleep.sleepStages.map { stage ->
                                                            mapOf(
                                                                "startT" to stage.startT,
                                                                "endT" to stage.endT,
                                                                "state" to stage.state
                                                            )
                                                        },
                                                        "sleepStates" to sleep.sleepStates.map { state ->
                                                            mapOf(
                                                                "duration" to state.duration,
                                                                "percent" to state.percent
                                                            )
                                                        }
                                                    )
                                                } ?: emptyList<Map<String, Any>>()
                                                
                                                // Add heart rate data
                                                payload["heartRateData"] = hrData?.second?.map { hr ->
                                                    println("BluetoothPlugin: Raw HR data from device - Value: ${hr.value}, Timestamp: ${hr.ts} (${Date(hr.ts)})")
                                                    mapOf(
                                                        "hr" to hr.value,
                                                        "timeStamp" to hr.ts
                                                    )
                                                } ?: emptyList<Map<String, Any>>()
                                                
                                                // Add HRV data
                                                payload["hrvData"] = hrvData?.second?.map { hrv ->
                                                    println("BluetoothPlugin: Raw HRV data from device - Value: ${hrv.value}, Timestamp: ${hrv.ts} (${Date(hrv.ts)})")
                                                    mapOf(
                                                        "hrv" to hrv.value,
                                                        "timeStamp" to hrv.ts
                                                    )
                                                } ?: emptyList<Map<String, Any>>()
                                                
                                                // Add SpO2 data
                                                payload["spo2Data"] = spo2Data?.map { spo2 ->
                                                    println("BluetoothPlugin: Raw SpO2 data from device - Value: ${spo2.value}, Timestamp: ${spo2.ts} (${Date(spo2.ts)})")
                                                    mapOf(
                                                        "spo2" to spo2.value,
                                                        "timeStamp" to spo2.ts
                                                    )
                                                } ?: emptyList<Map<String, Any>>()
                                                
                                                // Add respiratory rate data
                                                payload["respiratoryRateData"] = rrData?.map { rr ->
                                                    println("BluetoothPlugin: Raw RR data from device - Value: ${rr.value}, Timestamp: ${rr.ts} (${Date(rr.ts)})")
                                                    mapOf(
                                                        "rr" to rr.value,
                                                        "timeStamp" to rr.ts
                                                    )
                                                } ?: emptyList<Map<String, Any>>()
                                                
                                                // Add temperature data
                                                payload["temperatureData"] = tempData?.second?.map { temp ->
                                                    println("BluetoothPlugin: Raw Temp data from device - Value: ${temp.value}, Timestamp: ${temp.ts} (${Date(temp.ts)})")
                                                    mapOf(
                                                        "temperature" to temp.value,
                                                        "timeStamp" to temp.ts
                                                    )
                                                } ?: emptyList<Map<String, Any>>()
                                                
                                                // Add statistics if available
                                                hrData?.first?.let { hrStats ->
                                                    payload["heartRateStats"] = mapOf(
                                                        "avg" to (hrStats.avg ?: 0),
                                                        "max" to (hrStats.max ?: 0),
                                                        "min" to (hrStats.min ?: 0)
                                                    )
                                                }
                                                
                                                hrvData?.first?.let { hrvStats ->
                                                    payload["hrvStats"] = mapOf(
                                                        "avg" to (hrvStats.avg ?: 0),
                                                        "max" to (hrvStats.max ?: 0),
                                                        "min" to (hrvStats.min ?: 0)
                                                    )
                                                }
                                                
                                                tempData?.first?.let { tempStats ->
                                                    payload["temperatureStats"] = mapOf(
                                                        "avg" to (tempStats.avg ?: 0.0),
                                                        "max" to (tempStats.max ?: 0.0),
                                                        "min" to (tempStats.min ?: 0.0)
                                                    )
                                                }
                                                
                                                // Send comprehensive data to Flutter
                                                mainHandler.post {
                                                    methodChannel.invokeMethod("onComprehensiveDataReceived", payload)
                                                    if (!hasRepliedToSync) {
                                                        hasRepliedToSync = true
                                                        timeoutHandler.removeCallbacks(timeoutRunnable)
                                                        syncResult.success(true)
                                                        println("BluetoothPlugin: Sync operation completed successfully")
                                                    } else {
                                                        println("BluetoothPlugin: Already replied to sync operation, skipping duplicate reply")
                                                    }
                                                    retrieveDataInProgress = false
                                                    // Release sync operation lock
                                                    isSyncOperationInProgress = false
                                                    currentSyncResult = null
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            
        } catch (e: Exception) {
            println("BluetoothPlugin: Error retrieving data after sync: ${e.message}")
            if (!hasRepliedToSync) {
                hasRepliedToSync = true
                timeoutHandler.removeCallbacks(timeoutRunnable)
                syncResult.error("SYNC_ERROR", "Failed to retrieve data after sync", e.message)
                println("BluetoothPlugin: Sync operation failed with error")
            } else {
                println("BluetoothPlugin: Already replied to sync operation, skipping error reply")
            }
            retrieveDataInProgress = false
            // Release sync operation lock
            isSyncOperationInProgress = false
            currentSyncResult = null
        }
    }
    
    // MARK: - Auto-Reconnection Methods
    
    private fun startAutoReconnection() {
        if (isAutoReconnecting) {
            println("BluetoothPlugin: Auto-reconnection already in progress")
            return
        }
        
        val deviceToReconnect = lastConnectedDevice ?: connectedDevice
        if (deviceToReconnect == null) {
            println("BluetoothPlugin: No device to reconnect to")
            return
        }
        
        println("BluetoothPlugin: Starting auto-reconnection to device: $deviceToReconnect")
        isAutoReconnecting = true
        autoReconnectAttempts = 0
        reconnectDelay = 2000L // Reset delay
        
        reconnectHandler = Handler(Looper.getMainLooper())
        reconnectRunnable = object : Runnable {
            override fun run() {
                attemptReconnection(deviceToReconnect)
            }
        }
        
        // Start first reconnection attempt
        reconnectHandler?.postDelayed(reconnectRunnable!!, reconnectDelay)
    }
    
    private fun attemptReconnection(deviceAddress: String) {
        if (!isAutoReconnecting) {
            println("BluetoothPlugin: Auto-reconnection stopped")
            return
        }
        
        autoReconnectAttempts++
        println("BluetoothPlugin: Reconnection attempt $autoReconnectAttempts/$maxReconnectAttempts")
        
        // Check if we've exceeded max attempts
        if (autoReconnectAttempts > maxReconnectAttempts) {
            println("BluetoothPlugin: Max reconnection attempts reached, stopping auto-reconnection")
            stopAutoReconnection()
            sendConnectionState("reconnection_failed")
            return
        }
        
        // Attempt to connect
        connectToDevice(deviceAddress) { success ->
            if (success) {
                println("BluetoothPlugin: Reconnection successful!")
                stopAutoReconnection()
                sendConnectionState("reconnected")
            } else {
                println("BluetoothPlugin: Reconnection attempt failed")
                // Schedule next attempt with exponential backoff
                reconnectDelay = (reconnectDelay * 1.5).toLong().coerceAtMost(30000L) // Max 30 seconds
                reconnectHandler?.postDelayed(reconnectRunnable!!, reconnectDelay)
            }
        }
    }
    
    private fun stopAutoReconnection() {
        println("BluetoothPlugin: Stopping auto-reconnection")
        isAutoReconnecting = false
        autoReconnectAttempts = 0
        reconnectHandler?.removeCallbacks(reconnectRunnable!!)
        reconnectHandler = null
        reconnectRunnable = null
    }
    
    private fun connectToDevice(deviceAddress: String, callback: (Boolean) -> Unit) {
        println("BluetoothPlugin: Attempting to connect to device: $deviceAddress")
        
        // Get the Bluetooth device
        val device = bluetoothAdapter?.getRemoteDevice(deviceAddress)
        if (device == null) {
            println("BluetoothPlugin: Could not get remote device for address: $deviceAddress")
            callback(false)
            return
        }
        
        // Connect to the device
        bluetoothGatt = device.connectGatt(context, false, object : BluetoothGattCallback() {
            override fun onConnectionStateChange(gatt: BluetoothGatt, status: Int, newState: Int) {
                println("BluetoothPlugin: Reconnection state change - status: $status, newState: $newState")
                
                when (newState) {
                    BluetoothProfile.STATE_CONNECTED -> {
                        println("BluetoothPlugin: Reconnection successful")
                        connectedDevice = deviceAddress
                        callback(true)
                    }
                    BluetoothProfile.STATE_DISCONNECTED -> {
                        println("BluetoothPlugin: Reconnection failed")
                        callback(false)
                    }
                }
            }
        })
    }
    
    private fun setAutoReconnection(call: MethodCall, result: Result) {
        try {
            val args = call.arguments as? Map<String, Any>
            val enabled = args?.get("enabled") as? Boolean ?: false
            
            println("BluetoothPlugin: Setting auto-reconnection to: $enabled")
            
            if (enabled) {
                // Auto-reconnection is enabled by default, just confirm
                result.success(true)
            } else {
                // Stop any ongoing auto-reconnection
                stopAutoReconnection()
                result.success(true)
            }
        } catch (e: Exception) {
            println("BluetoothPlugin: Error setting auto-reconnection: ${e.message}")
            result.error("AUTO_RECONNECTION_ERROR", "Failed to set auto-reconnection", e.message)
        }
    }
    
    private fun timestampSync(result: Result) {
        try {
            println("BluetoothPlugin: Starting timestamp sync with improved error handling...")
            
            if (connectedDevice == null) {
                println("BluetoothPlugin: No device connected for timestamp sync")
                result.error("TIMESTAMP_SYNC_ERROR", "No device connected", null)
                return
            }
            
            // Add safety flag to prevent duplicate result calls
            var resultSent = false
            
            // Try direct timestamp sync first (sometimes works without authentication)
            println("BluetoothPlugin: Attempting direct timestamp sync...")
            tryDirectTimestampSync { directSyncSuccess ->
                if (directSyncSuccess && !resultSent) {
                    resultSent = true
                    println("BluetoothPlugin: Direct timestamp sync successful")
                    result.success(true)
                } else if (!resultSent) {
                    println("BluetoothPlugin: Direct sync failed, trying with OEM authentication...")
                    // Don't pass the result here to avoid duplicate calls
                    performTimestampSyncWithAuth()
                }
            }
            
        } catch (e: Exception) {
            println("BluetoothPlugin: Error in timestamp sync: ${e.message}")
            result.error("TIMESTAMP_SYNC_ERROR", "Failed to sync timestamp", e.message)
        }
    }
    
    private fun tryDirectTimestampSync(callback: (Boolean) -> Unit) {
        try {
            val currentTimestamp = System.currentTimeMillis()
            println("BluetoothPlugin: Trying direct timestamp sync with: $currentTimestamp")
            
            val settingsApi = NexRingManager.get().settingsApi()
            if (settingsApi != null) {
                var callbackReceived = false
                
                settingsApi.timestampSync(currentTimestamp) { syncResult ->
                    callbackReceived = true
                    println("BluetoothPlugin: Direct timestamp sync result: $syncResult")
                    callback(syncResult == 0)
                }
                
                // Set timeout for direct sync attempt
                Handler(Looper.getMainLooper()).postDelayed({
                    if (!callbackReceived) {
                        println("BluetoothPlugin: Direct timestamp sync timeout")
                        callback(false)
                    }
                }, 5000) // 5 second timeout for direct attempt
            } else {
                println("BluetoothPlugin: SettingsApi not available for direct sync")
                callback(false)
            }
        } catch (e: Exception) {
            println("BluetoothPlugin: Exception in direct timestamp sync: ${e.message}")
            callback(false)
        }
    }
    
    private fun performTimestampSyncWithAuth() {
        try {
            // Set up timeout handler for the entire auth process
            val authTimeoutHandler = Handler(Looper.getMainLooper())
            var authCompleted = false
            
            val authTimeoutRunnable = Runnable {
                if (!authCompleted) {
                    authCompleted = true
                    println("BluetoothPlugin: OEM authentication process timed out, proceeding without auth...")
                    // Still try timestamp sync even if auth fails
                    performTimestampSyncFallback()
                }
            }
            
            // Set 20 second timeout for the entire auth process
            authTimeoutHandler.postDelayed(authTimeoutRunnable, 20000)
            
            println("BluetoothPlugin: Checking OEM authentication status...")
            NexRingManager.get().securityApi().checkOemAuthenticationStatus { isAuthenticated ->
                if (authCompleted) return@checkOemAuthenticationStatus
                
                println("BluetoothPlugin: OEM authentication status: $isAuthenticated")
                
                if (isAuthenticated) {
                    authCompleted = true
                    authTimeoutHandler.removeCallbacks(authTimeoutRunnable)
                    println("BluetoothPlugin: Device already authenticated, proceeding with timestamp sync...")
                    performTimestampSync()
                } else {
                    println("BluetoothPlugin: Device not authenticated, attempting authentication...")
                    NexRingManager.get().securityApi().authenticateOem { authResult ->
                        if (authCompleted) return@authenticateOem
                        
                        authCompleted = true
                        authTimeoutHandler.removeCallbacks(authTimeoutRunnable)
                        println("BluetoothPlugin: OEM authentication result: $authResult")
                        
                        when (authResult) {
                            0 -> {  // OEM_AUTHENTICATION_SUCCESS
                                println("BluetoothPlugin: OEM authentication successful")
                                performTimestampSync()
                            }
                            1 -> {  // Common error code 1 - retry with fallback
                                println("BluetoothPlugin: OEM authentication error 1 - trying fallback")
                                performTimestampSyncFallback()
                            }
                            2 -> {  // OEM_AUTHENTICATION_FAILED_FOR_CHECK_R2
                                println("BluetoothPlugin: OEM authentication failed - CHECK_R2")
                                performTimestampSyncFallback()
                            }
                            3 -> {  // OEM_AUTHENTICATION_FAILED_FOR_DECRYPT
                                println("BluetoothPlugin: OEM authentication failed - DECRYPT")
                                performTimestampSyncFallback()
                            }
                            4 -> {  // OEM_AUTHENTICATION_FAILED_FOR_SN_NULL
                                println("BluetoothPlugin: OEM authentication failed - SN_NULL")
                                performTimestampSyncFallback()
                            }
                            else -> {
                                println("BluetoothPlugin: OEM authentication unknown error: $authResult")
                                performTimestampSyncFallback()
                            }
                        }
                    }
                }
            }
            
        } catch (e: Exception) {
            println("BluetoothPlugin: Exception in auth timestamp sync: ${e.message}")
            performTimestampSyncFallback()
        }
    }
    
    private fun performTimestampSyncFallback() {
        println("BluetoothPlugin: Using fallback timestamp sync (without strict auth requirement)")
        try {
            val currentTimestamp = System.currentTimeMillis()
            val settingsApi = NexRingManager.get().settingsApi()
            
            if (settingsApi != null) {
                var callbackReceived = false
                
                settingsApi.timestampSync(currentTimestamp) { syncResult ->
                    callbackReceived = true
                    println("BluetoothPlugin: Fallback timestamp sync result: $syncResult")
                    
                    if (syncResult == 0) {
                        println("BluetoothPlugin: Fallback timestamp sync successful")
                    } else {
                        println("BluetoothPlugin: Fallback timestamp sync failed, but continuing...")
                    }
                }
                
                // Set timeout for fallback sync
                Handler(Looper.getMainLooper()).postDelayed({
                    if (!callbackReceived) {
                        println("BluetoothPlugin: Fallback timestamp sync timeout")
                    }
                }, 10000) // 10 second timeout for fallback
            } else {
                println("BluetoothPlugin: SettingsApi not available for fallback sync")
            }
        } catch (e: Exception) {
            println("BluetoothPlugin: Exception in fallback timestamp sync: ${e.message}")
        }
    }
    
    private fun performTimestampSync() {
        try {
            // Get current timestamp
            val currentTimestamp = System.currentTimeMillis()
            println("BluetoothPlugin: Current timestamp: $currentTimestamp")
            
            // Call the SDK's timestamp sync method
            println("BluetoothPlugin: About to call timestampSync with timestamp: $currentTimestamp")
            try {
                // Check if SDK is available
                val settingsApi = NexRingManager.get().settingsApi()
                println("BluetoothPlugin: SettingsApi obtained: ${settingsApi != null}")
                
                // Try to call timestamp sync (following demo app pattern)
                println("BluetoothPlugin: About to call SDK timestampSync method...")
                var callbackReceived = false
                
                println("BluetoothPlugin: About to call SDK timestampSync method with timestamp: $currentTimestamp")
                settingsApi.timestampSync(currentTimestamp) { syncResult ->
                    callbackReceived = true
                    println("BluetoothPlugin: Timestamp sync callback triggered with result: $syncResult")
                    
                    // Log the result like the demo app does
                    println("BluetoothPlugin: OEM_STEP_TIMESTAMP_SYNC result $syncResult")
                    
                    if (syncResult == 0) {
                        println("BluetoothPlugin: Timestamp sync successful")
                    } else {
                        println("BluetoothPlugin: Timestamp sync failed with code: $syncResult")
                        // Don't fail the entire operation, just log the error
                        println("BluetoothPlugin: Timestamp sync failed but continuing...")
                    }
                }
                println("BluetoothPlugin: SDK timestampSync method called successfully, waiting for callback...")
                
                // Set a timeout to check if callback was received
                Handler(Looper.getMainLooper()).postDelayed({
                    if (!callbackReceived) {
                        println("BluetoothPlugin: Timestamp sync callback timeout - no response from SDK")
                        println("BluetoothPlugin: This might indicate the device doesn't support timestamp sync")
                    }
                }, 3000) // 3 second timeout (shorter than demo)
            } catch (e: Exception) {
                println("BluetoothPlugin: Exception during timestamp sync: ${e.message}")
                e.printStackTrace()
            }
            
        } catch (e: Exception) {
            println("BluetoothPlugin: Error in performTimestampSync: ${e.message}")
        }
    }
    
    private fun performAutomaticTimestampSync() {
        try {
            // Get current timestamp
            val currentTimestamp = System.currentTimeMillis()
            println("BluetoothPlugin: Automatic sync - Current timestamp: $currentTimestamp")
            
            // Call the SDK's timestamp sync method
            println("BluetoothPlugin: Automatic sync - About to call timestampSync with timestamp: $currentTimestamp")
            try {
                // Check if SDK is available
                val settingsApi = NexRingManager.get().settingsApi()
                println("BluetoothPlugin: Automatic sync - SettingsApi obtained: ${settingsApi != null}")
                
                if (settingsApi != null) {
                    settingsApi.timestampSync(currentTimestamp) { syncResult ->
                        println("BluetoothPlugin: Automatic sync - Timestamp sync callback triggered with result: $syncResult")
                        println("BluetoothPlugin: Automatic sync - OEM_STEP_TIMESTAMP_SYNC result $syncResult")
                        
                        if (syncResult == 0) {
                            println("BluetoothPlugin: Automatic sync - Timestamp sync successful")
                        } else {
                            println("BluetoothPlugin: Automatic sync - Timestamp sync failed with code: $syncResult")
                            println("BluetoothPlugin: Automatic sync - This might indicate the device doesn't support timestamp sync")
                        }
                    }
                    println("BluetoothPlugin: Automatic sync - SDK timestampSync method called successfully")
                } else {
                    println("BluetoothPlugin: Automatic sync - SettingsApi is null, skipping timestamp sync")
                }
            } catch (e: Exception) {
                println("BluetoothPlugin: Automatic sync - Exception during timestamp sync: ${e.message}")
                e.printStackTrace()
            }
            
        } catch (e: Exception) {
            println("BluetoothPlugin: Automatic sync - Error in performAutomaticTimestampSync: ${e.message}")
        }
    }
    
    private fun setupAutomaticDataSync(result: Result) {
        setupAutomaticDataSyncWithRetry(result, 1, 3)
    }
    
    private fun setupAutomaticDataSyncWithRetry(result: Result, attempt: Int, maxAttempts: Int) {
        try {
            println("BluetoothPlugin: Setting up automatic data sync (attempt $attempt/$maxAttempts)...")
            
            if (connectedDevice == null) {
                println("BluetoothPlugin: No device connected for automatic data sync setup")
                if (attempt < maxAttempts) {
                    println("BluetoothPlugin: Retrying automatic data sync setup in 2 seconds...")
                    Handler(Looper.getMainLooper()).postDelayed({
                        setupAutomaticDataSyncWithRetry(result, attempt + 1, maxAttempts)
                    }, 2000)
                    return
                } else {
                    result.error("SETUP_AUTO_SYNC_ERROR", "No device connected after $maxAttempts attempts", null)
                    return
                }
            }
            
            // Set up OnSleepDataLoadListener for automatic sync (following SDK documentation pattern)
            println("BluetoothPlugin: Setting up OnSleepDataLoadListener for automatic sync...")
            try {
                val sleepApi = NexRingManager.get().sleepApi()
                if (sleepApi == null) {
                    println("BluetoothPlugin: SleepApi not available, retrying...")
                    if (attempt < maxAttempts) {
                        Handler(Looper.getMainLooper()).postDelayed({
                            setupAutomaticDataSyncWithRetry(result, attempt + 1, maxAttempts)
                        }, 1000)
                        return
                    } else {
                        result.error("SETUP_AUTO_SYNC_ERROR", "SleepApi not available after $maxAttempts attempts", null)
                        return
                    }
                }
                
                sleepApi.setOnSleepDataLoadListener(object : OnSleepDataLoadListener {
                    override fun onOutputNewSleepData(sleepData: ArrayList<SleepData>?) {
                        println("BluetoothPlugin: AUTOMATIC SYNC TRIGGERED - New sleep data received: ${sleepData?.size ?: 0} records")
                        
                        // Send sleep data to Flutter if available
                        sleepData?.let { data ->
                            if (data.isNotEmpty()) {
                                println("BluetoothPlugin: Automatic sync - Processing ${data.size} sleep records")
                                
                                // Map sleep data and send to Flutter
                                val sleepDataList = data.map { sleep ->
                                    mapOf(
                                        "startTs" to sleep.startTs,
                                        "endTs" to sleep.endTs,
                                        "duration" to sleep.duration,
                                        "efficiency" to sleep.efficiency,
                                        "hr" to sleep.hr,
                                        "hrv" to sleep.hrv,
                                        "rr" to sleep.rr,
                                        "isNap" to sleep.isNap
                                    )
                                }
                                
                                // Send to Flutter via method channel
                                mainHandler.post {
                                    println("BluetoothPlugin: Sending ${sleepDataList.size} sleep records to Flutter")
                                    methodChannel.invokeMethod("onSleepDataReceived", sleepDataList)
                                }
                            } else {
                                println("BluetoothPlugin: Automatic sync - Empty sleep data received")
                            }
                        } ?: run {
                            println("BluetoothPlugin: Automatic sync - Null sleep data received")
                        }
                    }
                    
                    override fun onSyncDataFromDevice(state: Int, progress: Int) {
                        println("BluetoothPlugin: AUTOMATIC SYNC PROGRESS - state: $state, progress: $progress")
                        
                        when (state) {
                            LOAD_DATA_STATE_START -> {
                                println("BluetoothPlugin: Automatic sync - Data sync STARTED")
                                mainHandler.post {
                                    methodChannel.invokeMethod("onSyncProgress", mapOf(
                                        "state" to "started",
                                        "progress" to progress,
                                        "message" to "Automatic sync started"
                                    ))
                                }
                            }
                            LOAD_DATA_STATE_PROGRESSING -> {
                                println("BluetoothPlugin: Automatic sync - Progress: $progress%")
                                mainHandler.post {
                                    methodChannel.invokeMethod("onSyncProgress", mapOf(
                                        "state" to "progressing",
                                        "progress" to progress,
                                        "message" to "Syncing data: $progress%"
                                    ))
                                }
                            }
                            LOAD_DATA_STATE_COMPLETED -> {
                                println("BluetoothPlugin: Automatic sync - COMPLETED SUCCESSFULLY")
                                mainHandler.post {
                                    methodChannel.invokeMethod("onSyncProgress", mapOf(
                                        "state" to "completed",
                                        "progress" to 100,
                                        "message" to "Automatic sync completed"
                                    ))
                                }
                            }
                            else -> {
                                println("BluetoothPlugin: Automatic sync - Unknown sync state: $state")
                            }
                        }
                    }
                    
                    override fun onSyncDataError(errorCode: Int) {
                        println("BluetoothPlugin: Automatic sync - Sync error: $errorCode")
                        mainHandler.post {
                            methodChannel.invokeMethod("onSyncProgress", mapOf(
                                "state" to "error",
                                "progress" to 0,
                                "message" to "Automatic sync error: $errorCode",
                                "errorCode" to errorCode
                            ))
                        }
                    }
                })
                
                println("BluetoothPlugin: OnSleepDataLoadListener setup completed successfully (attempt $attempt)")
                
                // Trigger an immediate sync check to test the setup
                println("BluetoothPlugin: Testing automatic sync setup by triggering sync...")
                try {
                    sleepApi.syncDataFromDev()
                    println("BluetoothPlugin: Test sync trigger initiated successfully")
                } catch (e: Exception) {
                    println("BluetoothPlugin: Test sync trigger failed: ${e.message}")
                }
                
                result.success(true)
                
            } catch (e: Exception) {
                println("BluetoothPlugin: Error setting up OnSleepDataLoadListener: ${e.message}")
                e.printStackTrace()
                
                if (attempt < maxAttempts) {
                    println("BluetoothPlugin: Retrying automatic data sync setup in 2 seconds...")
                    Handler(Looper.getMainLooper()).postDelayed({
                        setupAutomaticDataSyncWithRetry(result, attempt + 1, maxAttempts)
                    }, 2000)
                } else {
                    result.error("SETUP_AUTO_SYNC_ERROR", "Failed to setup automatic data sync after $maxAttempts attempts", e.message)
                }
            }
            
        } catch (e: Exception) {
            println("BluetoothPlugin: Error in setupAutomaticDataSync: ${e.message}")
            
            if (attempt < maxAttempts) {
                println("BluetoothPlugin: Retrying automatic data sync setup in 2 seconds...")
                Handler(Looper.getMainLooper()).postDelayed({
                    setupAutomaticDataSyncWithRetry(result, attempt + 1, maxAttempts)
                }, 2000)
            } else {
                result.error("SETUP_AUTO_SYNC_ERROR", "Failed to setup automatic data sync after $maxAttempts attempts", e.message)
            }
        }
    }
    
    private fun triggerAppLaunchWorkflow() {
        try {
            println("BluetoothPlugin: Triggering app launch workflow...")
            
            // Step 1: Try timestamp sync with OEM authentication (but don't block on it)
            println("BluetoothPlugin: Step 1 - Attempting timestamp sync with OEM authentication...")
            
            // Try timestamp sync with OEM authentication but don't wait for it
            try {
                // Check OEM authentication status first
                println("BluetoothPlugin: Checking OEM authentication status for automatic sync...")
                NexRingManager.get().securityApi().checkOemAuthenticationStatus { isAuthenticated ->
                    println("BluetoothPlugin: Automatic sync - OEM authentication status: $isAuthenticated")
                    
                    if (isAuthenticated) {
                        // Device already authenticated, proceed with timestamp sync
                        println("BluetoothPlugin: Automatic sync - Device already authenticated, proceeding with timestamp sync...")
                        performAutomaticTimestampSync()
                    } else {
                        // Device not authenticated, authenticate first
                        println("BluetoothPlugin: Automatic sync - Device not authenticated, authenticating OEM...")
                        NexRingManager.get().securityApi().authenticateOem { authResult ->
                            println("BluetoothPlugin: Automatic sync - OEM authentication result: $authResult")
                            
                            when (authResult) {
                                OEM_AUTHENTICATION_SUCCESS -> {
                                    println("BluetoothPlugin: Automatic sync - OEM authentication successful, proceeding with timestamp sync...")
                                    performAutomaticTimestampSync()
                                }
                                else -> {
                                    println("BluetoothPlugin: Automatic sync - OEM authentication failed: $authResult")
                                }
                            }
                        }
                    }
                }
            } catch (e: Exception) {
                println("BluetoothPlugin: Exception during automatic timestamp sync: ${e.message}")
                e.printStackTrace()
            }
            
            // Step 2: Always proceed with data sync regardless of timestamp sync result
            println("BluetoothPlugin: Step 2 - Starting data sync from device...")
            startDataSync()
            
        } catch (e: Exception) {
            println("BluetoothPlugin: Error in app launch workflow: ${e.message}")
        }
    }
    
    private fun startDataSync() {
        try {
            println("BluetoothPlugin: Starting data sync from device...")
            
            // Set up sleep data listener (following demo app pattern)
            NexRingManager.get().sleepApi().setOnSleepDataLoadListener(object : OnSleepDataLoadListener {
                override fun onSyncDataFromDevice(state: Int, progress: Int) {
                    println("BluetoothPlugin: Sync progress - state: $state, progress: $progress")
                    
                    when (state) {
                        LOAD_DATA_STATE_START -> {
                            println("BluetoothPlugin: Data sync started")
                        }
                        LOAD_DATA_STATE_PROCESSING -> {
                            println("BluetoothPlugin: Data sync processing - $progress%")
                        }
                        LOAD_DATA_STATE_COMPLETED -> {
                            println("BluetoothPlugin: Data sync completed")
                            // Retrieve and send all data to Flutter after automatic sync
                            retrieveAndSendAllDataToFlutterAfterSync()
                            println("BluetoothPlugin: Data sync workflow completed successfully")
                        }
                        LOAD_DATA_EMPTY -> {
                            println("BluetoothPlugin: No data to sync")
                        }
                    }
                }
                
                override fun onSyncDataError(errorCode: Int) {
                    println("BluetoothPlugin: Data sync error - code: $errorCode")
                }
                
                override fun onOutputNewSleepData(sleepData: ArrayList<SleepData>?) {
                    println("BluetoothPlugin: New sleep data received - count: ${sleepData?.size ?: 0}")
                    // Send sleep data to Flutter
                    val sleepDataList = sleepData?.map { data ->
                        mapOf(
                            "startTs" to data.startTs,
                            "endTs" to data.endTs,
                            "duration" to data.duration,
                            "efficiency" to data.efficiency,
                            "isNap" to data.isNap
                        )
                    } ?: emptyList()
                    
                    methodChannel.invokeMethod("onSleepDataReceived", sleepDataList)
                }
            })
            
            // Start the sync (following demo app pattern)
            NexRingManager.get().sleepApi().syncDataFromDev()
            
        } catch (e: Exception) {
            println("BluetoothPlugin: Error in app launch workflow: ${e.message}")
        }
    }
    
    // MARK: - Automatic Sync Data Processing
    
    private fun retrieveAndSendAllDataToFlutterAfterSync() {
        try {
            println("BluetoothPlugin: Retrieving all data after automatic sync completion...")
            
            val deviceMac = connectedDevice ?: ""
            val today = Calendar.getInstance()
            // Get data from the last 7 days to ensure we capture all readings
            val weekStart = Calendar.getInstance().apply {
                add(Calendar.DAY_OF_YEAR, -7)
                set(Calendar.HOUR_OF_DAY, 0)
                set(Calendar.MINUTE, 0)
                set(Calendar.SECOND, 0)
                set(Calendar.MILLISECOND, 0)
            }.timeInMillis
            val todayEnd = Calendar.getInstance().apply {
                set(Calendar.HOUR_OF_DAY, 23)
                set(Calendar.MINUTE, 59)
                set(Calendar.SECOND, 59)
                set(Calendar.MILLISECOND, 999)
            }.timeInMillis
            
            // Get day count
            NexRingManager.get().sleepApi().getDayCount(deviceMac) { dayCount ->
                println("BluetoothPlugin: Day count: $dayCount")
                
                // Get resting heart rate
                NexRingManager.get().sleepApi().getRhr(deviceMac, today) { rhr ->
                    println("BluetoothPlugin: Resting heart rate: $rhr")
                    
                    // Get total steps
                    NexRingManager.get().sleepApi().getTotalSteps(deviceMac, today) { steps ->
                        println("BluetoothPlugin: Total steps: $steps")
                        
                        // Get sleep data for today
                        NexRingManager.get().sleepApi().getSleepDataByDate(deviceMac, today) { sleepData ->
                            println("BluetoothPlugin: Sleep data count: ${sleepData?.size ?: 0}")
                            
                            // Get heart rate data for the last 7 days (comprehensive sync)
                            NexRingManager.get().sleepApi().getHrList(deviceMac, weekStart, todayEnd) { hrData ->
                                println("BluetoothPlugin: Heart rate data count: ${hrData?.second?.size ?: 0}")
                                
                                // Get HRV data for the last 7 days
                                NexRingManager.get().sleepApi().getHrvList(deviceMac, weekStart, todayEnd) { hrvData ->
                                    println("BluetoothPlugin: HRV data count: ${hrvData?.second?.size ?: 0}")
                                    
                                    // Get SpO2 data for the last 7 days
                                    NexRingManager.get().sleepApi().getSpo2List(deviceMac, weekStart, todayEnd) { spo2Data ->
                                        println("BluetoothPlugin: SpO2 data count: ${spo2Data?.size ?: 0}")
                                        
                                        // Get respiratory rate data for the last 7 days
                                        NexRingManager.get().sleepApi().getRRList(deviceMac, weekStart, todayEnd) { rrData ->
                                            println("BluetoothPlugin: Respiratory rate data count: ${rrData?.size ?: 0}")
                                            
                                            // Get finger temperature data for the last 7 days
                                            NexRingManager.get().sleepApi().getFingerTemperatureList(deviceMac, weekStart, todayEnd) { tempData ->
                                                println("BluetoothPlugin: Temperature data count: ${tempData?.second?.size ?: 0}")
                                                
                                                // Build comprehensive data payload
                                                val payload = mutableMapOf<String, Any>()
                                                
                                                // Add basic metrics
                                                payload["dayCount"] = dayCount ?: 0
                                                payload["restingHeartRate"] = rhr ?: 0
                                                payload["totalSteps"] = steps?.value ?: 0
                                                
                                                // Add sleep data
                                                payload["sleepData"] = sleepData?.map { sleep ->
                                                    mapOf(
                                                        "startTs" to sleep.startTs,
                                                        "endTs" to sleep.endTs,
                                                        "duration" to sleep.duration,
                                                        "efficiency" to sleep.efficiency,
                                                        "hr" to sleep.hr,
                                                        "hrv" to sleep.hrv,
                                                        "rr" to sleep.rr,
                                                        "spo2" to sleep.spo2,
                                                        "hrDip" to sleep.hrDip,
                                                        "isNap" to sleep.isNap,
                                                        "sleepStages" to sleep.sleepStages.map { stage ->
                                                            mapOf(
                                                                "startT" to stage.startT,
                                                                "endT" to stage.endT,
                                                                "state" to stage.state
                                                            )
                                                        },
                                                        "sleepStates" to sleep.sleepStates.map { state ->
                                                            mapOf(
                                                                "duration" to state.duration,
                                                                "percent" to state.percent
                                                            )
                                                        }
                                                    )
                                                } ?: emptyList<Map<String, Any>>()
                                                
                                                // Add heart rate data
                                                payload["heartRateData"] = hrData?.second?.map { hr ->
                                                    println("BluetoothPlugin: Raw HR data from device (auto sync) - Value: ${hr.value}, Timestamp: ${hr.ts} (${Date(hr.ts)})")
                                                    mapOf(
                                                        "hr" to hr.value,
                                                        "timeStamp" to hr.ts
                                                    )
                                                } ?: emptyList<Map<String, Any>>()
                                                
                                                // Add HRV data
                                                payload["hrvData"] = hrvData?.second?.map { hrv ->
                                                    println("BluetoothPlugin: Raw HRV data from device (auto sync) - Value: ${hrv.value}, Timestamp: ${hrv.ts} (${Date(hrv.ts)})")
                                                    mapOf(
                                                        "hrv" to hrv.value,
                                                        "timeStamp" to hrv.ts
                                                    )
                                                } ?: emptyList<Map<String, Any>>()
                                                
                                                // Add SpO2 data
                                                payload["spo2Data"] = spo2Data?.map { spo2 ->
                                                    println("BluetoothPlugin: Raw SpO2 data from device (auto sync) - Value: ${spo2.value}, Timestamp: ${spo2.ts} (${Date(spo2.ts)})")
                                                    mapOf(
                                                        "spo2" to spo2.value,
                                                        "timeStamp" to spo2.ts
                                                    )
                                                } ?: emptyList<Map<String, Any>>()
                                                
                                                // Add respiratory rate data
                                                payload["respiratoryRateData"] = rrData?.map { rr ->
                                                    println("BluetoothPlugin: Raw RR data from device (auto sync) - Value: ${rr.value}, Timestamp: ${rr.ts} (${Date(rr.ts)})")
                                                    mapOf(
                                                        "rr" to rr.value,
                                                        "timeStamp" to rr.ts
                                                    )
                                                } ?: emptyList<Map<String, Any>>()
                                                
                                                // Add temperature data
                                                payload["temperatureData"] = tempData?.second?.map { temp ->
                                                    println("BluetoothPlugin: Raw Temp data from device (auto sync) - Value: ${temp.value}, Timestamp: ${temp.ts} (${Date(temp.ts)})")
                                                    mapOf(
                                                        "temperature" to temp.value,
                                                        "timeStamp" to temp.ts
                                                    )
                                                } ?: emptyList<Map<String, Any>>()
                                                
                                                // Add statistics if available
                                                hrData?.first?.let { hrStats ->
                                                    payload["heartRateStats"] = mapOf(
                                                        "avg" to (hrStats.avg ?: 0),
                                                        "max" to (hrStats.max ?: 0),
                                                        "min" to (hrStats.min ?: 0)
                                                    )
                                                }
                                                
                                                hrvData?.first?.let { hrvStats ->
                                                    payload["hrvStats"] = mapOf(
                                                        "avg" to (hrvStats.avg ?: 0),
                                                        "max" to (hrvStats.max ?: 0),
                                                        "min" to (hrvStats.min ?: 0)
                                                    )
                                                }
                                                
                                                tempData?.first?.let { tempStats ->
                                                    payload["temperatureStats"] = mapOf(
                                                        "avg" to (tempStats.avg ?: 0.0),
                                                        "max" to (tempStats.max ?: 0.0),
                                                        "min" to (tempStats.min ?: 0.0)
                                                    )
                                                }
                                                
                                                // Send comprehensive data to Flutter
                                                mainHandler.post {
                                                    methodChannel.invokeMethod("onComprehensiveDataReceived", payload)
                                                    println("BluetoothPlugin: Comprehensive data sent to Flutter after automatic sync")
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            
        } catch (e: Exception) {
            println("BluetoothPlugin: Error retrieving data after automatic sync: ${e.message}")
        }
    }
    
    // MARK: - Health Measurement Duration Methods
    
    private fun getHealthMeasurementDuration(result: Result) {
        try {
            println("BluetoothPlugin: Getting health measurement duration...")
            
            if (connectedDevice == null) {
                println("BluetoothPlugin: No device connected for getting measurement duration")
                result.error("MEASUREMENT_DURATION_ERROR", "No device connected", null)
                return
            }
            
            // Ensure ring service is registered
            if (!NexRingManager.get().isRingServiceRegistered()) {
                println("BluetoothPlugin: Ring service not registered")
                result.error("MEASUREMENT_DURATION_ERROR", "Ring service not registered", null)
                return
            }
            
            // Use a flag to prevent multiple replies
            var hasReplied = false
            
            NexRingManager.get().settingsApi().getHealthMeasurementDuration { duration ->
                if (!hasReplied) {
                    hasReplied = true
                    println("BluetoothPlugin: Current measurement duration: $duration seconds")
                    
                    // Send event to Flutter via nexring_events channel
                    sendNexRingEvent(mapOf(
                        "type" to "measurement_duration_get",
                        "duration" to duration
                    ))
                    
                    result.success(duration)
                }
            }
            
        } catch (e: Exception) {
            println("BluetoothPlugin: Error getting health measurement duration: ${e.message}")
            result.error("MEASUREMENT_DURATION_ERROR", "Failed to get measurement duration", e.message)
        }
    }
    
    private fun setHealthMeasurementDuration(duration: Int?, result: Result) {
        try {
            println("BluetoothPlugin: Setting health measurement duration to $duration seconds...")
            
            if (connectedDevice == null) {
                println("BluetoothPlugin: No device connected for setting measurement duration")
                result.error("MEASUREMENT_DURATION_ERROR", "No device connected", null)
                return
            }
            
            // Ensure ring service is registered
            if (!NexRingManager.get().isRingServiceRegistered()) {
                println("BluetoothPlugin: Ring service not registered")
                result.error("MEASUREMENT_DURATION_ERROR", "Ring service not registered", null)
                return
            }
            
            // Validate duration range (10-180 seconds as per SDK guide)
            if (duration == null || duration < 10 || duration > 180) {
                println("BluetoothPlugin: Invalid duration value: $duration (must be 10-180 seconds)")
                result.error("MEASUREMENT_DURATION_ERROR", "Invalid duration value (must be 10-180 seconds)", null)
                return
            }
            
            // Use a flag to prevent multiple replies
            var hasReplied = false
            
            // The SDK expects Int, not Long
            println("BluetoothPlugin: Calling SDK with duration: $duration (Int)")
            
            NexRingManager.get().settingsApi().setHealthMeasurementDuration(duration) { resultCode ->
                if (!hasReplied) {
                    hasReplied = true
                    println("BluetoothPlugin: Set measurement duration result: $resultCode")
                    if (resultCode == 0) {
                        currentMeasurementInterval = duration.toLong()
                        println("BluetoothPlugin: Measurement duration set successfully to $duration seconds")
                        println("BluetoothPlugin: Device will now automatically take heart rate and temperature measurements every $duration seconds")
                        println("BluetoothPlugin: Data will be stored on device and can be retrieved when connected")
                        
                        // Send event to Flutter via nexring_events channel
                        sendNexRingEvent(mapOf(
                            "type" to "measurement_duration_set",
                            "duration" to duration,
                            "success" to true
                        ))
                        
                        // Follow demo app pattern: verify after 300ms delay
                        mainHandler.postDelayed({
                            try {
                                println("BluetoothPlugin: Verifying measurement duration after delay (demo app pattern)...")
                                NexRingManager.get().settingsApi().getHealthMeasurementDuration { actualDuration ->
                                    println("BluetoothPlugin: Verified measurement duration: $actualDuration seconds")
                                    if (actualDuration == duration) {
                                        println("BluetoothPlugin: Measurement duration verification successful")
                                    } else {
                                        println("BluetoothPlugin: Measurement duration verification failed - expected: $duration, got: $actualDuration")
                                    }
                                }
                            } catch (e: Exception) {
                                println("BluetoothPlugin: Error verifying measurement duration: ${e.message}")
                            }
                        }, 300)
                        
                        result.success(true)
                    } else {
                        println("BluetoothPlugin: Failed to set measurement duration, error code: $resultCode")
                        result.error("MEASUREMENT_DURATION_ERROR", "Failed to set measurement duration", "Error code: $resultCode")
                    }
                }
            }
            
        } catch (e: Exception) {
            println("BluetoothPlugin: Error setting health measurement duration: ${e.message}")
            result.error("MEASUREMENT_DURATION_ERROR", "Failed to set measurement duration", e.message)
        }
    }
    
    private fun getSpoMeasurementParam(result: Result) {
        try {
            println("BluetoothPlugin: Getting SpO2 measurement parameters...")
            
            if (connectedDevice == null) {
                println("BluetoothPlugin: No device connected for getting SpO2 parameters")
                result.error("SPO2_PARAM_ERROR", "No device connected", null)
                return
            }
            
            // Ensure ring service is registered
            if (!NexRingManager.get().isRingServiceRegistered()) {
                println("BluetoothPlugin: Ring service not registered")
                result.error("SPO2_PARAM_ERROR", "Ring service not registered", null)
                return
            }
            
            // Use a flag to prevent multiple replies
            var hasReplied = false
            
            // Call the actual SDK method to get SpO2 measurement parameters
            NexRingManager.get().settingsApi().getSpoMeasurementParam { pair ->
                if (!hasReplied) {
                    hasReplied = true
                    
                    val enabled = pair.first
                    val interval = pair.second
                    
                    println("BluetoothPlugin: Device SpO2 settings - enabled: $enabled, interval: $interval minutes")
                    
                    // Trust the device's response - don't automatically convert interval 0 to 60
                    // Only use fallback if there's no saved data and the device returns invalid values
                    val validInterval = if (enabled && interval == 0) {
                        // Check if we have saved data to use as fallback
                        val sharedPrefs = context.getSharedPreferences("SpO2Settings", Context.MODE_PRIVATE)
                        val savedInterval = sharedPrefs.getInt("interval", 0)
                        if (savedInterval > 0) {
                            println("BluetoothPlugin: Device returned interval 0 but enabled, using saved interval: $savedInterval")
                            savedInterval
                        } else {
                            println("BluetoothPlugin: Device returned interval 0 but enabled, using default 60 minutes")
                            60
                        }
                    } else {
                        // Use the device's response as-is
                        interval
                    }
                    
                    // Store the retrieved values locally for persistence
                    val sharedPrefs = context.getSharedPreferences("SpO2Settings", Context.MODE_PRIVATE)
                    sharedPrefs.edit().apply {
                        putBoolean("enabled", enabled)
                        putInt("interval", validInterval)
                        putBoolean("autoMeasure", enabled)
                        apply()
                    }
                    
                    val deviceParams = mapOf<String, Any>(
                        "enabled" to enabled,
                        "interval" to validInterval,
                        "autoMeasure" to enabled
                    )
                    
                    println("BluetoothPlugin: SpO2 measurement parameters: $deviceParams")
                    
                    // Send event to Flutter via nexring_events channel
                    sendNexRingEvent(mapOf(
                        "type" to "spo2_interval_get",
                        "enabled" to enabled,
                        "interval" to validInterval,
                        "autoMeasure" to enabled
                    ))
                    
                    result.success(deviceParams)
                }
            }
            
        } catch (e: Exception) {
            println("BluetoothPlugin: Error getting SpO2 measurement parameters: ${e.message}")
            result.error("SPO2_PARAM_ERROR", "Failed to get SpO2 measurement parameters", e.message)
        }
    }
    
    private fun setSpoMeasurementParam(call: MethodCall, result: Result) {
        try {
            @Suppress("UNCHECKED_CAST")
            val args = call.arguments as? Map<String, Any> ?: emptyMap()
            val parameters = args["parameters"] as? Map<String, Any> ?: emptyMap()
            
            println("BluetoothPlugin: Setting SpO2 measurement parameters: $parameters")
            
            if (connectedDevice == null) {
                println("BluetoothPlugin: No device connected for setting SpO2 parameters")
                result.error("SPO2_PARAM_ERROR", "No device connected", null)
                return
            }
            
            // Ensure ring service is registered
            if (!NexRingManager.get().isRingServiceRegistered()) {
                println("BluetoothPlugin: Ring service not registered")
                result.error("SPO2_PARAM_ERROR", "Ring service not registered", null)
                return
            }
            
            // Extract parameters
            val enabled = parameters["enabled"] as? Boolean ?: true
            val interval = parameters["interval"] as? Int ?: 60
            val autoMeasure = parameters["autoMeasure"] as? Boolean ?: false
            
            println("BluetoothPlugin: Raw parameters from Flutter - enabled: $enabled, interval: $interval, autoMeasure: $autoMeasure")
            
            // Validate interval range (5-360 minutes as per SDK guide)
            // If disabled, allow interval to be 0, otherwise validate range
            val validInterval = if (!enabled) {
                0 // When disabled, interval should be 0
            } else if (interval < 5 || interval > 360) {
                println("BluetoothPlugin: Invalid SpO2 interval value: $interval (must be 5-360 minutes when enabled)")
                result.error("SPO2_PARAM_ERROR", "Invalid interval value (must be 5-360 minutes when enabled)", null)
                return
            } else {
                interval
            }
            
            println("BluetoothPlugin: Final SpO2 parameters - enabled: $enabled, interval: $validInterval, autoMeasure: $autoMeasure")
            
            // Store parameters locally for persistence
            val sharedPrefs = context.getSharedPreferences("SpO2Settings", Context.MODE_PRIVATE)
            sharedPrefs.edit().apply {
                putBoolean("enabled", enabled)
                putInt("interval", validInterval)
                putBoolean("autoMeasure", autoMeasure)
                apply()
            }
            
            println("BluetoothPlugin: SpO2 parameters stored locally - enabled: $enabled, interval: $validInterval, autoMeasure: $autoMeasure")
            
            // Use a flag to prevent multiple replies
            var hasReplied = false
            
            // Call the actual SDK method to set SpO2 parameters on device
            println("BluetoothPlugin: Calling SDK setSpoMeasurementParam with enabled=$enabled, interval=$validInterval")
            NexRingManager.get().settingsApi().setSpoMeasurementParam(enabled, validInterval) { resultCode ->
                if (!hasReplied) {
                    hasReplied = true
                    println("BluetoothPlugin: Set SpO2 measurement parameters result: $resultCode")
                    
                    if (resultCode == 0) {
                        println("BluetoothPlugin: SpO2 measurement parameters set successfully on device")
                        if (enabled) {
                            println("BluetoothPlugin: Device will now automatically measure SpO2 every $validInterval minutes")
                        } else {
                            println("BluetoothPlugin: SpO2 measurement has been disabled on device")
                        }
                        
                        // Verify the settings were actually saved by reading them back after a short delay
                        mainHandler.postDelayed({
                            try {
                                println("BluetoothPlugin: Verifying SpO2 settings after save...")
                                NexRingManager.get().settingsApi().getSpoMeasurementParam { verificationPair ->
                                    val verifiedEnabled = verificationPair.first
                                    val verifiedInterval = verificationPair.second
                                    println("BluetoothPlugin: Verification - enabled: $verifiedEnabled, interval: $verifiedInterval")
                                    
                                    if (verifiedEnabled == enabled && verifiedInterval == validInterval) {
                                        println("BluetoothPlugin: SpO2 settings verification successful")
                                    } else {
                                        println("BluetoothPlugin: WARNING - SpO2 settings verification failed!")
                                        println("BluetoothPlugin: Expected - enabled: $enabled, interval: $validInterval")
                                        println("BluetoothPlugin: Got - enabled: $verifiedEnabled, interval: $verifiedInterval")
                                    }
                                }
                            } catch (e: Exception) {
                                println("BluetoothPlugin: Error verifying SpO2 settings: ${e.message}")
                            }
                        }, 1000) // Increased delay to 1 second for better verification
                        
                        // Send event to Flutter via nexring_events channel
                        sendNexRingEvent(mapOf(
                            "type" to "spo2_interval_set",
                            "enabled" to enabled,
                            "interval" to validInterval,
                            "autoMeasure" to autoMeasure,
                            "success" to true
                        ))
                        
                        result.success(true)
                    } else {
                        println("BluetoothPlugin: Failed to set SpO2 measurement parameters on device")
                        result.error("SPO2_PARAM_ERROR", "Failed to set SpO2 parameters on device", null)
                    }
                }
            }
            
        } catch (e: Exception) {
            println("BluetoothPlugin: Error setting SpO2 measurement parameters: ${e.message}")
            result.error("SPO2_PARAM_ERROR", "Failed to set SpO2 measurement parameters", e.message)
        }
    }
    
    private fun getHeartRateHistory(call: MethodCall, result: Result) {
        try {
            println("BluetoothPlugin: Getting heart rate history...")
            
            if (connectedDevice == null) {
                println("BluetoothPlugin: No device connected for getting heart rate history")
                result.error("HEART_RATE_HISTORY_ERROR", "No device connected", null)
                return
            }
            
            // Ensure ring service is registered
            if (!NexRingManager.get().isRingServiceRegistered()) {
                println("BluetoothPlugin: Ring service not registered")
                result.error("HEART_RATE_HISTORY_ERROR", "Ring service not registered", null)
                return
            }
            
            @Suppress("UNCHECKED_CAST")
            val args = call.arguments as? Map<String, Any> ?: emptyMap()
            val deviceMac = args["deviceMac"] as? String ?: ""
            val startTime = args["startTime"] as? Long ?: 0L
            val endTime = args["endTime"] as? Long ?: 0L
            
            println("BluetoothPlugin: Getting heart rate history from $startTime to $endTime")
            
            NexRingManager.get().sleepApi().getHrList(deviceMac, startTime, endTime) { hrPair ->
                if (hrPair != null) {
                    val hrList = hrPair.second // Get the List<IntData> from the Pair
                    val heartRateData = hrList.map { hrData ->
                        println("BluetoothPlugin: Manual HR history - Raw from device: Value: ${hrData.value}, Timestamp: ${hrData.ts} (${Date(hrData.ts)})")
                        mapOf(
                            "hr" to hrData.value,
                            "timeStamp" to hrData.ts
                        )
                    }
                    println("BluetoothPlugin: Retrieved ${heartRateData.size} heart rate readings")
                    result.success(heartRateData)
                } else {
                    println("BluetoothPlugin: No heart rate history data available")
                    result.success(emptyList<Map<String, Any>>())
                }
            }
            
        } catch (e: Exception) {
            println("BluetoothPlugin: Error getting heart rate history: ${e.message}")
            result.error("HEART_RATE_HISTORY_ERROR", "Failed to get heart rate history", e.message)
        }
    }
    
    private fun getTemperatureHistory(call: MethodCall, result: Result) {
        try {
            println("BluetoothPlugin: Getting temperature history...")
            
            if (connectedDevice == null) {
                println("BluetoothPlugin: No device connected for getting temperature history")
                result.error("TEMPERATURE_HISTORY_ERROR", "No device connected", null)
                return
            }
            
            // Ensure ring service is registered
            if (!NexRingManager.get().isRingServiceRegistered()) {
                println("BluetoothPlugin: Ring service not registered")
                result.error("TEMPERATURE_HISTORY_ERROR", "Ring service not registered", null)
                return
            }
            
            @Suppress("UNCHECKED_CAST")
            val args = call.arguments as? Map<String, Any> ?: emptyMap()
            val deviceMac = args["deviceMac"] as? String ?: ""
            val startTime = args["startTime"] as? Long ?: 0L
            val endTime = args["endTime"] as? Long ?: 0L
            
            println("BluetoothPlugin: Getting temperature history from $startTime to $endTime")
            
            NexRingManager.get().sleepApi().getFingerTemperatureList(deviceMac, startTime, endTime) { tempPair ->
                if (tempPair != null) {
                    val tempList = tempPair.second // Get the List<DoubleData> from the Pair
                    val temperatureData = tempList.map { tempData ->
                        println("BluetoothPlugin: Manual Temp history - Raw from device: Value: ${tempData.value}, Timestamp: ${tempData.ts} (${Date(tempData.ts)})")
                        mapOf(
                            "temperature" to tempData.value,
                            "timeStamp" to tempData.ts
                        )
                    }
                    println("BluetoothPlugin: Retrieved ${temperatureData.size} temperature readings")
                    result.success(temperatureData)
                } else {
                    println("BluetoothPlugin: No temperature history data available")
                    result.success(emptyList<Map<String, Any>>())
                }
            }
            
        } catch (e: Exception) {
            println("BluetoothPlugin: Error getting temperature history: ${e.message}")
            result.error("TEMPERATURE_HISTORY_ERROR", "Failed to get temperature history", e.message)
        }
    }

    private fun sendNexRingEvent(eventData: Map<String, Any>) {
        // Ensure UI thread for EventChannel
        mainHandler.post {
            try {
                nexringEventsEventSink?.success(eventData)
            } catch (e: Exception) {
                println("BluetoothPlugin: Error sending event to Flutter: ${e.message}")
            }
        }
    }
    
}    // Note: Old enhanced PPG functions removed - now using proper SDK approach
    // For newer generation devices: startReceivePPGData() with dual-LED
    // For legacy devices: takePPGReadings(false)
