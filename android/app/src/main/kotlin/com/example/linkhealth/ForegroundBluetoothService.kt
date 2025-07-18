package com.example.linkhealth

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothGatt
import android.bluetooth.BluetoothGattCallback
import android.bluetooth.BluetoothGattCharacteristic
import android.bluetooth.BluetoothGattDescriptor
import android.bluetooth.BluetoothGattService
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.preference.PreferenceManager
import android.util.Log
import androidx.core.app.NotificationCompat
import lib.linktop.nexring.*
import lib.linktop.nexring.api.*
import java.util.*

class ForegroundBluetoothService : Service() {
    companion object {
        const val CHANNEL_ID = "ring_bluetooth_channel"
        const val NOTIFICATION_ID = 1001
        const val ACTION_STOP = "com.example.linkhealth.action.STOP_FOREGROUND_SERVICE"
        const val ACTION_CONNECT = "com.example.linkhealth.action.CONNECT"
        const val ACTION_DISCONNECT = "com.example.linkhealth.action.DISCONNECT"
        
        // Shared preferences keys
        const val PREF_LAST_CONNECTED_DEVICE = "last_connected_device"
        const val PREF_AUTO_RECONNECT_ENABLED = "auto_reconnect_enabled"
        const val PREF_CONNECTION_STATE = "connection_state"
        const val PREF_SERVICE_RUNNING = "service_running"
        
        // Notification update intervals
        const val NOTIFICATION_UPDATE_INTERVAL = 30000L // 30 seconds
    }

    // Bluetooth components
    private var bluetoothAdapter: BluetoothAdapter? = null
    private var connectedDevice: String? = null
    private var bluetoothGatt: BluetoothGatt? = null
    private val mainHandler = Handler(Looper.getMainLooper())
    
    // Service state
    private var isServiceRunning = false
    private var isAutoReconnecting = false
    private var autoReconnectAttempts = 0
    private val maxAutoReconnectAttempts = 5
    private val autoReconnectDelayMs = 3000L // 3 seconds
    private var autoReconnectRunnable: Runnable? = null
    
    // Data persistence
    private lateinit var sharedPreferences: SharedPreferences
    
    // Notification update handler
    private val notificationUpdateHandler = Handler(Looper.getMainLooper())
    private val notificationUpdateRunnable = object : Runnable {
        override fun run() {
            updateNotification()
            notificationUpdateHandler.postDelayed(this, NOTIFICATION_UPDATE_INTERVAL)
        }
    }

    // NexRing service UUIDs
    private val NEXRING_SERVICE_UUID = UUID.fromString("0000fef5-0000-1000-8000-00805f9b34fb")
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

    override fun onCreate() {
        super.onCreate()
        Log.d("ForegroundService", "Service onCreate")
        
        sharedPreferences = PreferenceManager.getDefaultSharedPreferences(this)
        createNotificationChannel()
        initializeBluetooth()
        
        // Mark service as running
        sharedPreferences.edit().putBoolean(PREF_SERVICE_RUNNING, true).apply()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        Log.d("ForegroundService", "Service onStartCommand: ${intent?.action}")
        
        when (intent?.action) {
            ACTION_STOP -> {
                Log.d("ForegroundService", "Stopping service by user request")
                stopSelf()
                return START_NOT_STICKY
            }
            ACTION_CONNECT -> {
                val deviceId = intent.getStringExtra("deviceId")
                if (deviceId != null) {
                    Log.d("ForegroundService", "Connecting to device: $deviceId")
                    connectToDevice(deviceId)
                }
            }
            ACTION_DISCONNECT -> {
                Log.d("ForegroundService", "Disconnecting from device")
                disconnectFromDevice()
            }
        }
        
        if (!isServiceRunning) {
            isServiceRunning = true
            val notification = buildNotification()
            startForeground(NOTIFICATION_ID, notification)
            
            // Start notification updates
            notificationUpdateHandler.post(notificationUpdateRunnable)
            
            // Check for auto-reconnect
            checkForAutoReconnect()
        }
        
        return START_STICKY
    }

    override fun onBind(intent: Intent?): IBinder? {
        return null
    }

    override fun onDestroy() {
        Log.d("ForegroundService", "Service onDestroy")
        
        // Stop notification updates
        notificationUpdateHandler.removeCallbacks(notificationUpdateRunnable)
        
        // Stop auto-reconnection
        stopAutoReconnect()
        
        // Disconnect from device
        disconnectFromDevice()
        
        // Mark service as stopped
        sharedPreferences.edit().putBoolean(PREF_SERVICE_RUNNING, false).apply()
        
        super.onDestroy()
    }

    private fun initializeBluetooth() {
        try {
            val bluetoothManager = getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager
            bluetoothAdapter = bluetoothManager.adapter
            
            // Initialize NexRing SDK
            try {
                NexRingManager.init(applicationContext)
                Log.d("ForegroundService", "NexRing SDK initialized successfully")
            } catch (e: Exception) {
                Log.e("ForegroundService", "Error initializing NexRing SDK: ${e.message}")
            }
        } catch (e: Exception) {
            Log.e("ForegroundService", "Error initializing Bluetooth: ${e.message}")
        }
    }

    private fun checkForAutoReconnect() {
        val autoReconnectEnabled = sharedPreferences.getBoolean(PREF_AUTO_RECONNECT_ENABLED, true)
        val lastConnectedDevice = sharedPreferences.getString(PREF_LAST_CONNECTED_DEVICE, null)
        
        if (autoReconnectEnabled && lastConnectedDevice != null && bluetoothAdapter?.isEnabled == true) {
            Log.d("ForegroundService", "Auto-reconnect enabled, attempting to reconnect to: $lastConnectedDevice")
            connectToDevice(lastConnectedDevice)
        }
    }

    private fun connectToDevice(deviceId: String) {
        if (bluetoothAdapter == null || !bluetoothAdapter!!.isEnabled) {
            Log.e("ForegroundService", "Bluetooth not available or disabled")
            return
        }

        try {
            Log.d("ForegroundService", "Connecting to device: $deviceId")
            
            // Get the Bluetooth device
            val device = bluetoothAdapter?.getRemoteDevice(deviceId)
            if (device == null) {
                Log.e("ForegroundService", "Device not found: $deviceId")
                return
            }

            // Connect to the device with autoConnect = true for better stability
            bluetoothGatt = device.connectGatt(this, true, gattCallback)
            connectedDevice = deviceId
            
            // Save connected device
            sharedPreferences.edit()
                .putString(PREF_LAST_CONNECTED_DEVICE, deviceId)
                .putString(PREF_CONNECTION_STATE, "connecting")
                .apply()
                
        } catch (e: Exception) {
            Log.e("ForegroundService", "Error connecting to device: ${e.message}")
        }
    }

    private fun disconnectFromDevice() {
        try {
            Log.d("ForegroundService", "Disconnecting from device")
            
            // Stop any auto-reconnection attempts
            stopAutoReconnect()
            
            // Clean up SDK
            try {
                if (NexRingManager.get().isRingServiceRegistered()) {
                    NexRingManager.get().unregisterRingService()
                }
                NexRingManager.get().setBleGatt(null)
            } catch (e: Exception) {
                Log.e("ForegroundService", "Error during SDK cleanup: ${e.message}")
            }
            
            // Disconnect GATT
            bluetoothGatt?.let {
                it.disconnect()
                it.close()
            }
            bluetoothGatt = null
            connectedDevice = null
            
            // Update preferences
            sharedPreferences.edit()
                .putString(PREF_CONNECTION_STATE, "disconnected")
                .apply()
                
        } catch (e: Exception) {
            Log.e("ForegroundService", "Error disconnecting from device: ${e.message}")
        }
    }

    // Custom GATT callback that extends the SDK's base class
    private val gattCallback by lazy {
        object : NexRingBluetoothGattCallback(NexRingManager.get()) {
            override fun onConnectionStateChange(gatt: BluetoothGatt, status: Int, newState: Int) {
                Log.d("ForegroundService", "Connection state changed - status: $status, newState: $newState")
                
                mainHandler.post {
                    when (newState) {
                        BluetoothProfile.STATE_CONNECTED -> {
                            Log.d("ForegroundService", "Connected to GATT server")
                            sharedPreferences.edit()
                                .putString(PREF_CONNECTION_STATE, "connected")
                                .apply()
                            
                            // Request MTU negotiation before service discovery
                            Log.d("ForegroundService", "Requesting MTU negotiation...")
                            gatt.requestMtu(512)
                        }
                        BluetoothProfile.STATE_DISCONNECTED -> {
                            Log.d("ForegroundService", "Disconnected from GATT server")
                            sharedPreferences.edit()
                                .putString(PREF_CONNECTION_STATE, "disconnected")
                                .apply()
                            
                            val lastDevice = connectedDevice
                            connectedDevice = null
                            disconnectFromDevice()
                            
                            // Check if we should attempt auto-reconnection
                            if (lastDevice != null && !isAutoReconnecting) {
                                val autoReconnectEnabled = sharedPreferences.getBoolean(PREF_AUTO_RECONNECT_ENABLED, true)
                                if (autoReconnectEnabled) {
                                    Log.d("ForegroundService", "Auto-reconnect enabled, attempting to reconnect to: $lastDevice")
                                    startAutoReconnect(lastDevice)
                                }
                            }
                        }
                        BluetoothProfile.STATE_CONNECTING -> {
                            sharedPreferences.edit()
                                .putString(PREF_CONNECTION_STATE, "connecting")
                                .apply()
                        }
                        BluetoothProfile.STATE_DISCONNECTING -> {
                            sharedPreferences.edit()
                                .putString(PREF_CONNECTION_STATE, "disconnecting")
                                .apply()
                        }
                    }
                }
                
                // Call parent implementation
                super.onConnectionStateChange(gatt, status, newState)
            }

            override fun onMtuChanged(gatt: BluetoothGatt, mtu: Int, status: Int) {
                Log.d("ForegroundService", "MTU changed - mtu: $mtu, status: $status")
                
                if (status == BluetoothGatt.GATT_SUCCESS) {
                    Log.d("ForegroundService", "MTU negotiation successful, MTU size: $mtu")
                    
                    // Now discover services
                    Log.d("ForegroundService", "Starting service discovery...")
                    gatt.discoverServices()
                } else {
                    Log.d("ForegroundService", "MTU negotiation failed with status: $status")
                    // Still try to discover services even if MTU negotiation failed
                    gatt.discoverServices()
                }
                
                // Call parent implementation
                super.onMtuChanged(gatt, mtu, status)
            }

            override fun onServicesDiscovered(gatt: BluetoothGatt, status: Int) {
                Log.d("ForegroundService", "Services discovered - status: $status")
                
                if (status == BluetoothGatt.GATT_SUCCESS) {
                    // Check if we have the expected NexRing service and characteristic
                    val hasNexRingService = gatt.services.any { it.uuid == NEXRING_SERVICE_UUID }
                    val nexRingService = gatt.services.find { it.uuid == NEXRING_SERVICE_UUID }
                    
                    Log.d("ForegroundService", "Has NexRing service: $hasNexRingService")
                    
                    if (hasNexRingService && nexRingService != null) {
                        Log.d("ForegroundService", "Found NexRing service: ${nexRingService.uuid}")
                        
                        // Check which characteristics we have
                        val foundCharacteristics = nexRingService.characteristics.filter { it.uuid in NEXRING_CHARACTERISTIC_UUIDS }
                        Log.d("ForegroundService", "Found ${foundCharacteristics.size} matching characteristics")
                        
                        if (foundCharacteristics.isNotEmpty()) {
                            Log.d("ForegroundService", "NexRing service and characteristics found, proceeding with SDK setup")
                            
                            // Try to enable notifications on characteristics that support them
                            foundCharacteristics.forEach { characteristic ->
                                if (characteristic.properties and BluetoothGattCharacteristic.PROPERTY_NOTIFY != 0) {
                                    Log.d("ForegroundService", "Enabling notifications for characteristic: ${characteristic.uuid}")
                                    try {
                                        gatt.setCharacteristicNotification(characteristic, true)
                                        // Find the descriptor and write to it
                                        val descriptor = characteristic.getDescriptor(UUID.fromString("00002902-0000-1000-8000-00805f9b34fb"))
                                        if (descriptor != null) {
                                            descriptor.value = BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE
                                            gatt.writeDescriptor(descriptor)
                                            Log.d("ForegroundService", "Notification descriptor written for: ${characteristic.uuid}")
                                        } else {
                                            Log.d("ForegroundService", "No notification descriptor found for: ${characteristic.uuid}")
                                        }
                                    } catch (e: Exception) {
                                        Log.e("ForegroundService", "Error enabling notifications for ${characteristic.uuid}: ${e.message}")
                                    }
                                }
                            }
                            
                            // Set up the SDK
                            try {
                                Log.d("ForegroundService", "Setting up SDK...")
                                NexRingManager.get().setBleGatt(gatt)
                                Log.d("ForegroundService", "setBleGatt called successfully")
                                
                                // Register the ring service
                                NexRingManager.get().registerRingService()
                                Log.d("ForegroundService", "registerRingService called successfully")
                                
                                // Set up data listeners for background data collection
                                setupDataListeners()
                                
                            } catch (e: Exception) {
                                Log.e("ForegroundService", "Error in SDK setup: ${e.message}")
                                e.printStackTrace()
                            }
                        } else {
                            Log.w("ForegroundService", "Warning - NexRing service found but no matching characteristics")
                        }
                    } else {
                        Log.w("ForegroundService", "Warning - Expected NexRing service not found")
                    }
                } else {
                    Log.e("ForegroundService", "Service discovery failed with status: $status")
                }
                
                // Call parent implementation
                super.onServicesDiscovered(gatt, status)
            }
        }
    }

    private fun setupDataListeners() {
        try {
            Log.d("ForegroundService", "Setting up data listeners...")
            
            // For now, just log that we're setting up listeners
            // The actual listener setup will be implemented when the SDK is properly configured
            Log.d("ForegroundService", "Data listeners setup completed")
            
        } catch (e: Exception) {
            Log.e("ForegroundService", "Error setting up data listeners: ${e.message}")
        }
    }

    private fun storeHealthData(heartRate: Int, spo2: Int?, hrv: Int) {
        // Store health data in SharedPreferences for later retrieval
        val timestamp = System.currentTimeMillis()
        sharedPreferences.edit()
            .putLong("last_heart_rate_timestamp", timestamp)
            .putInt("last_heart_rate", heartRate)
            .putInt("last_hrv", hrv)
            .apply()
        
        if (spo2 != null) {
            sharedPreferences.edit().putInt("last_spo2", spo2).apply()
        }
        
        Log.d("ForegroundService", "Stored health data: HR=$heartRate, SpO2=$spo2, HRV=$hrv")
    }

    private fun storeSleepData(sleepData: ArrayList<SleepData>?) {
        // Store sleep data summary in SharedPreferences
        if (sleepData != null && sleepData.isNotEmpty()) {
            val latestSleep = sleepData.last()
            sharedPreferences.edit()
                .putLong("last_sleep_start", latestSleep.startTs)
                .putLong("last_sleep_end", latestSleep.endTs)
                .putLong("last_sleep_duration", latestSleep.duration)
                .putFloat("last_sleep_efficiency", latestSleep.efficiency.toFloat())
                .putFloat("last_sleep_hr", latestSleep.hr.toFloat())
                .putFloat("last_sleep_hrv", latestSleep.hrv.toFloat())
                .apply()
            
            Log.d("ForegroundService", "Stored sleep data: duration=${latestSleep.duration}, efficiency=${latestSleep.efficiency}")
        }
    }

    private fun startAutoReconnect(deviceId: String) {
        if (isAutoReconnecting) {
            Log.d("ForegroundService", "Auto-reconnect already in progress")
            return
        }
        
        isAutoReconnecting = true
        autoReconnectAttempts = 0
        
        autoReconnectRunnable = object : Runnable {
            override fun run() {
                if (autoReconnectAttempts >= maxAutoReconnectAttempts) {
                    Log.d("ForegroundService", "Auto-reconnect failed after $maxAutoReconnectAttempts attempts")
                    stopAutoReconnect()
                    return
                }
                
                autoReconnectAttempts++
                Log.d("ForegroundService", "Auto-reconnect attempt $autoReconnectAttempts/$maxAutoReconnectAttempts")
                
                // Try to connect
                try {
                    connectToDevice(deviceId)
                } catch (e: Exception) {
                    Log.e("ForegroundService", "Error in auto-reconnect attempt: ${e.message}")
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

    private fun buildNotification(): Notification {
        val stopIntent = Intent(this, ForegroundBluetoothService::class.java).apply {
            action = ACTION_STOP
        }
        val stopPendingIntent = PendingIntent.getService(
            this, 0, stopIntent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        
        val connectionState = sharedPreferences.getString(PREF_CONNECTION_STATE, "disconnected")
        val deviceName = connectedDevice ?: "No device"
        
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle("Ring Bluetooth Service")
            .setContentText("Status: $connectionState | Device: $deviceName")
            .setSmallIcon(android.R.drawable.stat_sys_data_bluetooth)
            .addAction(android.R.drawable.ic_menu_close_clear_cancel, "Stop", stopPendingIntent)
            .setOngoing(true)
            .build()
    }

    private fun updateNotification() {
        val notificationManager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val notification = buildNotification()
        notificationManager.notify(NOTIFICATION_ID, notification)
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "Ring Bluetooth Connection",
                NotificationManager.IMPORTANCE_LOW
            )
            channel.description = "Keeps the ring connected in the background."
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.createNotificationChannel(channel)
        }
    }
} 